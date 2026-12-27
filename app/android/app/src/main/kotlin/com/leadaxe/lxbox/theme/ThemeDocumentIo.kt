package com.leadaxe.lxbox.theme

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.MethodChannel

/** Dedicated local theme document boundary. No unbounded file_picker cache,
 * persistable URI grant, user-controlled path, or raw provider error in Dart.
 * Method calls, activity results and completion ownership run on main; all
 * reading/writing uses one bounded background worker per active window. */
internal class ThemeDocumentIo(
    private val activity: Activity,
    private val actionFor: (String) -> String?,
) {
    companion object {
        const val REQUEST_CODE = 7036
        private const val READ_TIMEOUT_MS = 30_000L
        private val filenamePattern = Regex("monetbox-theme-[0-9a-f]{12}\\.monettheme")
        private val returnedNamePattern = Regex("monetbox-theme-[0-9a-f]{12}( \\([0-9]{1,6}\\))?\\.monettheme")
    }

    private val main = Handler(Looper.getMainLooper())
    private val resolver = activity.applicationContext.contentResolver
    private var pending: Pending? = null
    private var worker: Thread? = null
    private var signal: CancellationSignal? = null
    private var timeout: Runnable? = null
    private var closed = false
    val busy: Boolean get() = pending != null || worker != null

    private class Pending(val result: MethodChannel.Result, val limit: Int)

    private fun status(value: String): Map<String, Any> = mapOf("status" to value)
    private fun deliver(result: MethodChannel.Result, payload: Map<String, Any>) {
        // A detached messenger must not crash the UI or deliver twice.
        runCatching { result.success(payload) }
    }

    /** Native code, not the caller or provider, chooses the exact byte limit. */
    fun pick(kind: String?, result: MethodChannel.Result) {
        if (closed) return deliver(result, status("unavailable"))
        if (busy) return deliver(result, status("busy"))
        val (mime, limit) = when (kind) {
            "profile" -> "*/*" to ThemeBoundedInput.MAX_THEME_BYTES
            "background" -> "image/*" to ThemeBoundedInput.MAX_BACKGROUND_BYTES
            "sound" -> "audio/*" to ThemeBoundedInput.MAX_SOUND_BYTES
            else -> return deliver(result, status("failed"))
        }
        val preferred = runCatching { actionFor(mime) }.getOrNull()
        val action = preferred ?: runCatching { actionFor("*/*") }.getOrNull()
            ?: return deliver(result, status("unavailable"))
        val intent = Intent(action)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(if (preferred != null) mime else "*/*")
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, false)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (preferred != null) {
            when (kind) {
                "background" -> intent.putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/png", "image/jpeg", "image/webp"))
                // Friendly system filter only; the strict local PCM parser
                // checks the actual bytes regardless of provider MIME/name.
                "sound" -> intent.putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("audio/wav", "audio/x-wav", "audio/wave", "audio/vnd.wave"))
            }
        }
        // No FLAG_GRANT_PERSISTABLE_URI_PERMISSION and no takePersistable... .
        val request = Pending(result, limit)
        pending = request
        try {
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (_: Exception) {
            finish(request, status("unavailable"))
        }
    }

    fun onActivityResult(resultCode: Int, data: Intent?) {
        val request = pending ?: return
        if (worker != null) return // stale/duplicate callback, not a new read
        if (resultCode != Activity.RESULT_OK) return finish(request, status("cancelled"))
        if (data == null) return finish(request, status("failed"))
        val uri = try {
            val clip = data.clipData
            if (clip != null && clip.itemCount != 1) return finish(request, status("failed"))
            val clipUri = clip?.getItemAt(0)?.uri
            val directUri = data.data
            if (clip != null && clipUri == null) return finish(request, status("failed"))
            if (clipUri != null && directUri != null && clipUri != directUri) {
                return finish(request, status("failed"))
            }
            clipUri ?: directUri ?: return finish(request, status("failed"))
        } catch (_: Exception) {
            return finish(request, status("failed"))
        }
        // Accept only a temporary content-provider document grant. No HTTP,
        // file:// or arbitrary path fallback, even on old devices.
        if (uri.scheme != "content" || uri.authority.isNullOrEmpty()) {
            return finish(request, status("failed"))
        }
        val cancellation = CancellationSignal()
        signal = cancellation
        startWorker(request, read = true) {
            readUri(uri, request.limit, cancellation)
        }
    }

    private fun readUri(uri: Uri, limit: Int, cancellation: CancellationSignal): Map<String, Any> {
        return try {
            val descriptor = resolver.openAssetFileDescriptor(uri, "r", cancellation)
                ?: return status("failed")
            try {
                // The declared size can identify an oversized document early;
                // it never authorizes an unbounded allocation or read.
                if (descriptor.length > limit.toLong()) return status("tooLarge")
                if (cancellation.isCanceled) return status("cancelled")
                val result = ThemeBoundedInput.read(descriptor.createInputStream(), limit)
                if (cancellation.isCanceled) return status("cancelled")
                when (result.status) {
                    ThemeBoundedInput.Status.PICKED -> {
                        val bytes = result.bytes ?: return status("failed")
                        mapOf("status" to "picked", "bytes" to bytes)
                    }
                    ThemeBoundedInput.Status.TOO_LARGE -> status("tooLarge")
                    ThemeBoundedInput.Status.CANCELLED -> status("cancelled")
                    ThemeBoundedInput.Status.FAILED -> status("failed")
                }
            } finally {
                // createInputStream also owns the descriptor on Android; close
                // safely here for early returns/failures before stream creation.
                runCatching { descriptor.close() }
            }
        } catch (_: Exception) {
            status(if (cancellation.isCanceled) "cancelled" else "failed")
        }
    }

    /** User-selected Downloads only: atomic pending publication, no arbitrary
     * filename/path, bounded bytes and cleanup of a failed new MediaStore row.
     * Legacy backup-export code is intentionally unchanged. */
    fun saveDownloads(name: String?, bytes: ByteArray?, result: MethodChannel.Result) {
        if (closed || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return deliver(result, status("unavailable"))
        }
        if (busy) return deliver(result, status("busy"))
        if (name == null || !filenamePattern.matches(name) || bytes == null ||
            bytes.isEmpty() || bytes.size > ThemeBoundedInput.MAX_THEME_BYTES) {
            return deliver(result, status("failed"))
        }
        val request = Pending(result, ThemeBoundedInput.MAX_THEME_BYTES)
        pending = request
        startWorker(request, read = false) { writeDownloads(name, bytes) }
    }

    private fun writeDownloads(name: String, bytes: ByteArray): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return status("unavailable")
        var inserted: Uri? = null
        var published = false
        return try {
            if (Thread.currentThread().isInterrupted) return status("cancelled")
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "application/json")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: return status("failed")
            inserted = uri
            val output = resolver.openOutputStream(uri, "w") ?: return status("failed")
            output.use { stream ->
                var offset = 0
                while (offset < bytes.size) {
                    if (Thread.currentThread().isInterrupted) return status("cancelled")
                    val count = minOf(8192, bytes.size - offset)
                    stream.write(bytes, offset, count)
                    offset += count
                }
                stream.flush()
            }
            if (Thread.currentThread().isInterrupted) return status("cancelled")
            val changed = resolver.update(uri, ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
            }, null, null)
            if (changed != 1) return status("failed")
            published = true
            val actual = runCatching {
                resolver.query(uri, arrayOf(MediaStore.Downloads.DISPLAY_NAME), null, null, null)
                    ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
            }.getOrNull()
            // The OS may disambiguate a collision; only return an expected
            // safe public name, never a path or URI. A null name still means
            // publication was verified, not that deletion is needed.
            if (actual != null && returnedNamePattern.matches(actual)) {
                mapOf("status" to "saved", "name" to actual)
            } else {
                status("saved")
            }
        } catch (_: Exception) {
            status(if (Thread.currentThread().isInterrupted) "cancelled" else "failed")
        } finally {
            val cleanup = inserted
            if (!published && cleanup != null) runCatching { resolver.delete(cleanup, null, null) }
        }
    }

    private fun startWorker(request: Pending, read: Boolean, block: () -> Map<String, Any>) {
        val task = Thread({
            val current = Thread.currentThread()
            val response = try { block() } catch (_: Exception) { status("failed") }
            main.post {
                if (worker === current) {
                    worker = null
                    signal = null
                }
                finish(request, response)
            }
        }, "monetbox-theme-document-io").apply { isDaemon = true }
        worker = task
        try {
            task.start()
        } catch (_: Exception) {
            worker = null
            signal = null
            finish(request, status("failed"))
            return
        }
        if (read) {
            // User time spent in the picker is not timed. A provider that
            // ignores cancellation still occupies the single worker; further
            // picks fail busy instead of accumulating unbounded stuck reads.
            val timer = Runnable {
                if (pending === request) {
                    finish(request, status("failed"))
                    cancelWorker()
                }
            }
            timeout = timer
            main.postDelayed(timer, READ_TIMEOUT_MS)
        }
    }

    private fun finish(request: Pending, payload: Map<String, Any>) {
        if (pending !== request) return
        pending = null
        timeout?.let(main::removeCallbacks)
        timeout = null
        deliver(request.result, payload)
    }

    private fun cancelWorker() {
        runCatching { worker?.interrupt() }
        val cancellation = signal
        signal = null
        if (cancellation != null) {
            // CancellationSignal may communicate with an untrusted provider.
            // Never let a stalled remote cancellation block the UI thread.
            runCatching {
                Thread({ runCatching { cancellation.cancel() } },
                    "monetbox-theme-document-cancel").apply { isDaemon = true }.start()
            }
        }
    }

    fun close() {
        if (closed) return
        closed = true
        timeout?.let(main::removeCallbacks)
        timeout = null
        pending?.let { finish(it, status("cancelled")) }
        cancelWorker()
    }
}
