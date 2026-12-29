package com.leadaxe.lxbox.bgupdate

import java.io.File

/** Shared by the UI and background Flutter engines of the :ui process.
 * Compare the exact private consent document and replace it atomically; never
 * accept a stale write after the user withdrew consent in another engine. */
internal object UsageStateFileTransaction {
    @Synchronized
    fun compareAndSwap(dir: File, expected: String?, next: String, share: Boolean): Boolean {
        val file = File(dir, "share.json")
        val current = if (file.exists()) file.readText(Charsets.UTF_8) else null
        if (current != expected) return false
        if (!dir.exists() && !dir.mkdirs() && !dir.isDirectory) {
            throw java.io.IOException("Usage state directory unavailable")
        }
        val temp = File.createTempFile("share-", ".tmp", dir)
        try {
            temp.outputStream().use { stream ->
                stream.write(next.toByteArray(Charsets.UTF_8))
                stream.fd.sync()
            }
            if (!temp.renameTo(file)) throw java.io.IOException("Usage state commit failed")
        } finally {
            if (temp.exists()) temp.delete()
        }
        // Same critical section as the share file, so an older marker cannot
        // win after withdrawal. The marker is only a journal-retention hint.
        runCatching {
            val window = File(dir, "window")
            if (share) window.writeText("30") else if (window.exists()) window.delete()
        }
        return true
    }
}
