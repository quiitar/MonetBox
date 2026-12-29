package com.leadaxe.lxbox.bgupdate

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class UsageStateFileTransactionTest {
    @Test
    fun staleConsentCannotRestoreIdOrRetentionMarker() {
        val dir = Files.createTempDirectory("usage-state-test").toFile()
        try {
            val on = "{\"share\":true,\"id\":\"synthetic\"}"
            val off = "{\"share\":false}"
            assertTrue(UsageStateFileTransaction.compareAndSwap(dir, null, on, true))
            assertEquals("30", File(dir,"window").readText())
            assertTrue(UsageStateFileTransaction.compareAndSwap(dir, on, off, false))
            assertFalse(UsageStateFileTransaction.compareAndSwap(dir, on, on, true))
            assertEquals(off, File(dir,"share.json").readText())
            assertFalse(File(dir,"window").exists())
        } finally { dir.deleteRecursively() }
    }

    @Test
    fun exactlyOneConcurrentCompareAndSwapWins() {
        val dir = Files.createTempDirectory("usage-state-test").toFile()
        try {
            assertTrue(UsageStateFileTransaction.compareAndSwap(dir, null, "initial", false))
            val gate = CountDownLatch(1)
            val done = CountDownLatch(2)
            val wins = java.util.concurrent.atomic.AtomicInteger(0)
            for (value in listOf("newA", "newB")) thread {
                try {
                    gate.await()
                    if (UsageStateFileTransaction.compareAndSwap(dir, "initial", value, false))
                        wins.incrementAndGet()
                } finally { done.countDown() }
            }
            gate.countDown()
            assertTrue(done.await(10, TimeUnit.SECONDS))
            assertEquals(1, wins.get())
            assertTrue(File(dir,"share.json").readText() in listOf("newA", "newB"))
            assertEquals(listOf("share.json"), dir.list()!!.toList())
        } finally { dir.deleteRecursively() }
    }
}
