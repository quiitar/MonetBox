package com.leadaxe.lxbox.theme

import android.app.Activity
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.SoundEffectConstants
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.Future
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** Foreground-only one-shot UI sonification. No media URLs, arbitrary paths,
 * audio focus, wake locks, repeat, volume modification or DND bypass. The
 * method channel accepts only verified canonical short PCM and tokenized
 * accepted gestures. Loading never queues a play. All playback state and
 * callbacks live on main; the one bounded worker writes a private bank. */
internal class ThemeFeedbackAndroid(
    private val activity: Activity,
    private val channel: MethodChannel,
) {
    companion object {
        const val CHANNEL = "com.leadaxe.lxbox/theme_feedback"
        private val AUDIO_ATTRIBUTES = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
    }

    private val main = Handler(Looper.getMainLooper())
    private val policy = ThemeFeedbackPolicy()
    private val executor = ThreadPoolExecutor(1, 1, 0, TimeUnit.MILLISECONDS,
        ArrayBlockingQueue<Runnable>(1)) { action ->
        Thread(action, "monet-theme-feedback-bank").apply { isDaemon = true }
    }
    private var preparation: Future<*>? = null
    private var token = 0L
    private var pool: SoundPool? = null
    private data class Sound(val id: Int, val durationMs: Int, var ready: Boolean = false)
    private val sounds = mutableMapOf<String, Sound>()
    private var stream = 0
    private var ownsWaveformUntil = 0L
    private var closed = false
    private var observing = false
    private val systemChanges = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            // A settings change can only stop our own outputs, never start one.
            val caps = capabilities()
            if (!caps.soundAllowed) stopSound()
            if (!caps.hapticAllowed) stopHaptic()
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<*, *>
            val response = try {
                when (call.method) {
                    "prepare" -> prepare(args)
                    "play" -> play(args)
                    "invalidate" -> invalidate(args)
                    "capabilities" -> capabilities().wire()
                    else -> { result.notImplemented(); return@setMethodCallHandler }
                }
            } catch (_: Exception) {
                // No paths, provider data, backend errors or raw exception text.
                if (call.method == "play") outcome(args, "failed") else mapOf("status" to "failed")
            }
            result.success(response)
        }
    }

    fun onResume() {
        if (closed) return
        val now = SystemClock.elapsedRealtime()
        policy.setResumed(true, now)
        policy.noteWindowFocus(activity.hasWindowFocus(), now)
        if (!observing) {
            runCatching {
                val filter = IntentFilter(AudioManager.RINGER_MODE_CHANGED_ACTION).apply {
                    addAction(NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    activity.registerReceiver(systemChanges, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    @Suppress("DEPRECATION")
                    activity.registerReceiver(systemChanges, filter)
                }
                observing = true
            }
        }
    }

    fun onPause() {
        policy.setResumed(false, SystemClock.elapsedRealtime())
        resetBank()
        unregisterPolicyObserver()
    }

    fun onWindowFocusChanged(focused: Boolean) {
        policy.noteWindowFocus(focused, SystemClock.elapsedRealtime())
        if (!focused) stopOutputs()
    }

    fun close() {
        if (closed) return
        closed = true
        onPause()
        executor.shutdownNow()
        channel.setMethodCallHandler(null)
    }

    private fun unregisterPolicyObserver() {
        if (observing) {
            observing = false
            runCatching { activity.unregisterReceiver(systemChanges) }
        }
    }

    private fun integer(value: Any?): Long? = when (value) {
        is Int -> value.toLong()
        is Long -> value
        else -> null
    }

    private fun keys(args: Map<*, *>?, required: Set<String>, optional: Set<String> = emptySet()): Boolean =
        args != null && args.keys.containsAll(required) && args.keys.all { it is String && (it in required || it in optional) }

    private fun prepare(args: Map<*, *>?): Map<String, Any?> {
        if (closed || !keys(args, setOf("generation", "clips"))) return mapOf("status" to "failed")
        val generation = integer(args?.get("generation")) ?: return mapOf("status" to "failed")
        val source = args?.get("clips") as? Map<*, *> ?: return mapOf("status" to "failed")
        val verified = ThemeFeedbackAssets.validate(source)
        if (!policy.prepare(generation)) return mapOf("status" to "blocked")
        resetBank()
        if (verified.isNotEmpty()) {
            val current = token
            try {
                preparation = executor.submit { writeBank(current, generation, verified) }
            } catch (_: Exception) {
                policy.invalidate(generation)
                return mapOf("status" to "unready")
            }
        }
        // Clock sync establishes the native generation, not a loaded sample.
        // Calls before onLoadComplete report unready immediately; never retry.
        return mapOf("status" to "ready", "elapsedMs" to SystemClock.elapsedRealtime(),
            "capabilities" to capabilities().wire())
    }

    private fun invalidate(args: Map<*, *>?): Map<String, Any> {
        if (!keys(args, setOf("generation"))) return mapOf("status" to "failed")
        val generation = integer(args?.get("generation")) ?: return mapOf("status" to "failed")
        if (!policy.invalidate(generation)) return mapOf("status" to "blocked")
        resetBank()
        return mapOf("status" to "ready")
    }

    private data class Slice(val key: String, val offset: Long, val length: Long, val durationMs: Int)

    private fun writeBank(current: Long, generation: Long, clips: Map<String, ByteArray>) {
        var temp: File? = null
        try {
            if (Thread.currentThread().isInterrupted) return
            val file = File.createTempFile("monet-feedback-", ".wav", activity.cacheDir)
            temp = file
            val slices = mutableListOf<Slice>()
            FileOutputStream(file).use { output ->
                var offset = 0L
                for ((key, bytes) in clips) {
                    if (Thread.currentThread().isInterrupted) return
                    output.write(bytes)
                    slices.add(Slice(key, offset, bytes.size.toLong(), ThemeFeedbackAssets.durationMs(bytes)))
                    offset += bytes.size
                }
            }
            if (Thread.currentThread().isInterrupted) return
            // File descriptor slices are SoundPool's documented bundled-asset
            // loading mode. The path is never input, persisted or returned.
            if (main.post { installBank(current, generation, file, slices) }) temp = null
        } catch (_: Exception) {
            // Failure means no loaded sound, never late fallback or a replay.
        } finally {
            temp?.let { runCatching { it.delete() } }
        }
    }

    private fun installBank(current: Long, generation: Long, file: File, slices: List<Slice>) {
        try {
            if (closed || token != current || !policy.isReady(generation)) return
            val bank = SoundPool.Builder().setMaxStreams(1).setAudioAttributes(AUDIO_ATTRIBUTES).build()
            pool = bank
            bank.setOnLoadCompleteListener { source, id, status ->
                if (pool === source && token == current && policy.isReady(generation)) {
                    val sound = sounds.values.firstOrNull { it.id == id }
                    if (status == 0) sound?.ready = true
                }
                // No play is dispatched by a load callback.
            }
            FileInputStream(file).use { input ->
                for (slice in slices) {
                    val id = bank.load(input.fd, slice.offset, slice.length, 1)
                    if (id > 0) sounds[slice.key] = Sound(id, slice.durationMs)
                }
            }
        } catch (_: Exception) {
            releasePool()
        } finally {
            // SoundPool retains its own descriptor for asynchronous loads.
            runCatching { file.delete() }
        }
    }

    private fun resetBank() {
        token++
        preparation?.cancel(true)
        preparation = null
        executor.purge()
        stopOutputs()
        releasePool()
    }

    private fun releasePool() {
        val old = pool
        pool = null
        sounds.clear()
        runCatching { old?.release() }
    }

    private fun stopSound() {
        if (stream != 0) runCatching { pool?.stop(stream) }
        stream = 0
    }

    private fun stopHaptic() {
        if (ownsWaveformUntil > SystemClock.elapsedRealtime()) runCatching { vibrator()?.cancel() }
        ownsWaveformUntil = 0
    }

    private fun stopOutputs() {
        stopSound()
        stopHaptic()
        policy.stopOutputs()
    }

    private fun outcome(args: Map<*, *>?, status: String): Map<String, String> = mapOf(
        "sound" to if (args?.get("sound") != null) status else "notRequested",
        "haptic" to if (args?.get("haptic") != null) status else "notRequested",
    )

    private fun play(args: Map<*, *>?): Map<String, String> {
        if (closed || !keys(args, setOf("generation", "serial", "issuedAtMs", "expiresAtMs"), setOf("sound", "haptic"))) {
            return outcome(args, "failed")
        }
        val generation = integer(args?.get("generation")) ?: return outcome(args, "failed")
        val serial = integer(args?.get("serial")) ?: return outcome(args, "failed")
        val issued = integer(args?.get("issuedAtMs")) ?: return outcome(args, "failed")
        val expires = integer(args?.get("expiresAtMs")) ?: return outcome(args, "failed")
        val now = SystemClock.elapsedRealtime()
        val status = policy.accept(generation, serial, issued, expires, now, activity.hasWindowFocus())
        if (status != ThemeFeedbackPolicy.Status.PLAYED) {
            return outcome(args, if (status == ThemeFeedbackPolicy.Status.UNREADY) "unready" else "blocked")
        }
        val caps = capabilities()
        val sound = args?.get("sound")
        val haptic = args?.get("haptic")
        // Recheck remaining deadline after system settings IPC, not only on
        // channel entry. No pending activation survives a late response.
        if (SystemClock.elapsedRealtime() >= expires || !activity.hasWindowFocus()) return outcome(args, "blocked")
        val a = if (sound == null) "notRequested" else runCatching { playSound(sound as? Map<*, *>, caps) }.getOrDefault("failed")
        val b = if (haptic == null) "notRequested" else if (SystemClock.elapsedRealtime() >= expires || !activity.hasWindowFocus()) "blocked"
            else runCatching { playHaptic(haptic as? Map<*, *>, caps) }.getOrDefault("failed")
        return mapOf("sound" to a, "haptic" to b)
    }

    private fun playSound(value: Map<*, *>?, caps: Capabilities): String {
        val raw = value ?: return "failed"
        if (!caps.soundAllowed) return if (caps.soundSupported == false) "unsupported" else "blocked"
        val now = SystemClock.elapsedRealtime()
        if (policy.soundBusy(now)) return "busy"
        val mode = raw["mode"] as? String ?: return "failed"
        if (mode == "system") {
            if (!keys(raw, setOf("mode"))) return "failed"
            val view = activity.window.decorView
            if (!view.isSoundEffectsEnabled) return "blocked"
            view.playSoundEffect(SoundEffectConstants.CLICK)
            policy.soundPlayed(now, 45)
            return "played"
        }
        val key = when (mode) {
            "builtIn" -> {
                if (!keys(raw, setOf("mode", "earcon", "volumePermille"))) return "failed"
                val earcon = raw["earcon"] as? String ?: return "failed"
                if (earcon !in setOf("tick", "pop", "confirm", "soft")) return "failed"
                "stock:$earcon"
            }
            "clip" -> {
                if (!keys(raw, setOf("mode", "sha256", "volumePermille"))) return "failed"
                val digest = raw["sha256"] as? String ?: return "failed"
                if (digest.length != 64 || !digest.matches(Regex("[0-9a-f]{64}"))) return "failed"
                digest
            }
            "off" -> return "notRequested"
            else -> return "failed"
        }
        val volume = integer(raw["volumePermille"]) ?: return "failed"
        if (volume !in 0L..1000L) return "failed"
        if (volume == 0L) return "blocked"
        val bank = pool ?: return "unready"
        val sound = sounds[key] ?: return "unready"
        if (!sound.ready) return "unready"
        // User-selected volume is relative to the system sonification stream,
        // and additionally bounded for intermittent tap cues. No stream volume
        // or routing/focus settings are ever modified.
        val gain = ThemeFeedbackPolicy.soundGain(volume.toInt())
        stream = bank.play(sound.id, gain, gain, 1, 0, 1f)
        if (stream == 0) return "unready"
        policy.soundPlayed(now, sound.durationMs)
        return "played"
    }

    private fun playHaptic(value: Map<*, *>?, caps: Capabilities): String {
        val raw = value ?: return "failed"
        if (!caps.hapticAllowed) return if (caps.hapticSupported == false) "unsupported" else "blocked"
        val now = SystemClock.elapsedRealtime()
        if (policy.hapticBusy(now)) return "busy"
        val view = activity.window.decorView
        if (!view.isHapticFeedbackEnabled) return "blocked"
        val mode = raw["mode"] as? String ?: return "failed"
        if (mode == "pattern") {
            if (!keys(raw, setOf("mode", "pulses"))) return "failed"
            val pulses = raw["pulses"] as? Map<*, *> ?: return "failed"
            val waveform = ThemeFeedbackPolicy.waveform(pulses)
            val engine = vibrator() ?: return "unsupported"
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !engine.hasAmplitudeControl()) return "unsupported"
            val effect = VibrationEffect.createWaveform(waveform.timings, waveform.amplitudes, -1)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                engine.vibrate(effect, VibrationAttributes.Builder().setUsage(VibrationAttributes.USAGE_TOUCH).build())
            } else {
                @Suppress("DEPRECATION")
                engine.vibrate(effect, AUDIO_ATTRIBUTES)
            }
            ownsWaveformUntil = now + waveform.totalMs
            policy.hapticPlayed(now, waveform.totalMs)
            return "played"
        }
        val preset = when (mode) {
            "off" -> return "notRequested"
            "system" -> {
                if (!keys(raw, setOf("mode"))) return "failed"
                HapticFeedbackConstants.VIRTUAL_KEY
            }
            "preset" -> {
                if (!keys(raw, setOf("mode", "preset"))) return "failed"
                when (raw["preset"]) {
                    "selection" -> HapticFeedbackConstants.CLOCK_TICK
                    "lightImpact" -> HapticFeedbackConstants.KEYBOARD_TAP
                    "mediumImpact" -> HapticFeedbackConstants.VIRTUAL_KEY
                    "heavyImpact" -> HapticFeedbackConstants.LONG_PRESS
                    else -> return "failed"
                }
            }
            else -> return "failed"
        }
        if (!view.performHapticFeedback(preset)) return "unsupported"
        policy.hapticPlayed(now, 50)
        return "played"
    }

    private fun vibrator(): Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        activity.getSystemService(VibratorManager::class.java)?.defaultVibrator
    } else {
        @Suppress("DEPRECATION")
        activity.getSystemService(Vibrator::class.java)
    }

    private data class Capabilities(
        val systemSoundEnabled: Boolean?, val systemHapticEnabled: Boolean?,
        val audibleSoundVolume: Boolean?, val soundSupported: Boolean?,
        val hapticSupported: Boolean?, val ringer: ThemeFeedbackPolicy.Ringer,
        val dndClear: Boolean?,
    ) {
        val soundAllowed get() = ThemeFeedbackPolicy.canSound(systemSoundEnabled == true,
            audibleSoundVolume == true, dndClear == true, ringer, soundSupported == true)
        val hapticAllowed get() = ThemeFeedbackPolicy.canHaptic(systemHapticEnabled == true,
            dndClear == true, ringer, hapticSupported == true)
        fun wire(): Map<String, Any?> = mapOf("systemSoundEnabled" to systemSoundEnabled,
            "systemHapticEnabled" to systemHapticEnabled, "audibleSoundVolume" to audibleSoundVolume,
            "soundSupported" to soundSupported, "hapticSupported" to hapticSupported,
            "ringer" to ringer.name.lowercase(java.util.Locale.ROOT), "dndClear" to dndClear)
    }

    @Suppress("DEPRECATION")
    private fun capabilities(): Capabilities {
        val audio = runCatching { activity.getSystemService(AudioManager::class.java) }.getOrNull()
        val ringer = when (runCatching { audio?.ringerMode }.getOrNull()) {
            AudioManager.RINGER_MODE_NORMAL -> ThemeFeedbackPolicy.Ringer.NORMAL
            AudioManager.RINGER_MODE_VIBRATE -> ThemeFeedbackPolicy.Ringer.VIBRATE
            AudioManager.RINGER_MODE_SILENT -> ThemeFeedbackPolicy.Ringer.SILENT
            else -> ThemeFeedbackPolicy.Ringer.UNKNOWN
        }
        fun enabled(key: String) = runCatching {
            Settings.System.getInt(activity.contentResolver, key) != 0
        }.getOrNull()
        val audible = runCatching { audio?.let {
            !it.isStreamMute(AudioManager.STREAM_SYSTEM) && it.getStreamVolume(AudioManager.STREAM_SYSTEM) > 0
        } }.getOrNull()
        val dnd = runCatching {
            activity.getSystemService(NotificationManager::class.java)?.currentInterruptionFilter?.let {
                it == NotificationManager.INTERRUPTION_FILTER_ALL
            }
        }.getOrNull()
        return Capabilities(enabled(Settings.System.SOUND_EFFECTS_ENABLED), enabled(Settings.System.HAPTIC_FEEDBACK_ENABLED),
            audible, audio != null, runCatching { vibrator()?.hasVibrator() }.getOrNull(), ringer, dnd)
    }
}
