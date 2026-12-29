package com.leadaxe.lxbox.vpn

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.junit.Assert.*
import org.junit.Test

class VpnLifecycleCoordinatorTest {
    @Test fun stopInvalidatesOnlyCurrentStart() {
        val gate = VpnStartIntentGate("owner")
        val old = gate.begin()
        gate.cancel()
        assertFalse(gate.launch(old) { error("late start") })
        val current = gate.begin()
        gate.cancel(old)
        assertFalse(gate.launch("other:2") { error("foreign token") })
        assertTrue(gate.launch(current) { true })
        assertFalse(gate.launch(current) { error("consumed token") })
    }

    @Test fun waitersShareCompletionButNotNextStop() {
        val stop = StopCompletion()
        val left = stop.waitForStop()
        val right = stop.waitForStop()
        assertSame(left, right)
        stop.complete()
        assertTrue(left.isCompleted)
        assertTrue(right.isCompleted)
        assertNotSame(left, stop.waitForStop())
    }

    @Test fun oneWaiterTimeoutDoesNotCancelOther() = runBlocking {
        val stop = StopCompletion()
        val left = stop.waitForStop()
        val right = stop.waitForStop()
        assertNull(withTimeoutOrNull(5) { left.await() })
        assertFalse(right.isCancelled)
        stop.complete()
        right.await()
    }

    @Test fun olderEventsCannotOverrideMirrorButEqualDetailsArriveOnce() {
        val d = TunnelStatusDelivery()
        TunnelState.resetForTest()
        try {
            val current = TunnelState.Wire(2, 1, TunnelState.Snapshot(status = VpnStatus.Started))
            val old = TunnelState.Wire(1, 100, TunnelState.Snapshot())
            assertTrue(TunnelState.acceptMirror(current))
            assertFalse(TunnelState.acceptMirror(old))
            assertEquals(current, TunnelState.mirrorWire())
            assertTrue(d.shouldDeliver(current, false))
            assertFalse(d.shouldDeliver(old, true))
            assertFalse(d.shouldDeliver(current, false))
            assertTrue(d.shouldDeliver(current, true))
            assertFalse(d.shouldDeliver(current, true))
        } finally { TunnelState.resetForTest() }
    }

    @Test fun cancelConsentRejectsObsoleteCallback() {
        val state = VpnStartConsentState<Any>()
        val old = Any()
        val next = Any()
        assertTrue(state.begin(old))
        state.showDialog(old)
        assertSame(old, state.cancel())
        assertFalse(state.owns(old))
        assertTrue(state.begin(next))
        assertFalse(state.finish(old))
        assertTrue(state.owns(next))
    }

    @Test fun cancelledJobCanStillBeExecutingTeardown() = runBlocking {
        val release = CompletableDeferred<Unit>()
        val job = launch(start = CoroutineStart.UNDISPATCHED) {
            withContext(NonCancellable) { release.await() }
        }
        job.cancel()
        assertFalse(job.isActive)
        assertFalse(job.isCompleted)
        assertFalse(awaitPreviousTeardown(job, 5))
        release.complete(Unit)
        assertTrue(awaitPreviousTeardown(job, 1_000))
    }
}
