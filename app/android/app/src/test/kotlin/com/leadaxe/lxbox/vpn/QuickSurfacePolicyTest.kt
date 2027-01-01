package com.leadaxe.lxbox.vpn

import com.leadaxe.lxbox.widget.WidgetAction
import org.junit.Assert.*
import org.junit.Test

class QuickSurfacePolicyTest {
    @Test fun coldReaderUsesLiveFallbackThenLiveOwnerWithoutCaching() {
        var fallback = VpnStatus.Stopped
        val reader = QuickSurfaceReader { fallback }
        assertEquals(VpnStatus.Stopped, reader.status())
        fallback = VpnStatus.Started
        assertEquals(VpnStatus.Started, reader.status())

        var owner = VpnStatus.Starting
        reader.bindOwner { owner }
        assertEquals(VpnStatus.Starting, reader.status())
        owner = VpnStatus.Stopping
        assertEquals(VpnStatus.Stopping, reader.status())
        owner = VpnStatus.Stopped
        assertEquals(VpnStatus.Stopped, reader.status())
    }

    @Test fun queuedStartIsConnectingNotConnected() {
        val status = QuickSurfacePolicy.status(VpnStatus.Stopped, pending = true, cancelled = false)
        assertEquals(VpnStatus.Starting, status)
        assertFalse(QuickSurfacePolicy.tileActive(status))
        assertEquals(QuickTileAction.Stop, QuickSurfacePolicy.tileAction(status))
        assertNull(WidgetAction.forStatus(status))
    }

    @Test fun cancellingQueuedStartBlocksAnotherTapUntilSettled() {
        val status = QuickSurfacePolicy.status(VpnStatus.Stopped, pending = true, cancelled = true)
        assertEquals(VpnStatus.Stopping, status)
        assertFalse(QuickSurfacePolicy.tileActive(status))
        assertNull(QuickSurfacePolicy.tileAction(status))
        assertNull(WidgetAction.forStatus(status))
        val settled = QuickSurfacePolicy.status(VpnStatus.Stopped, pending = false, cancelled = false)
        assertEquals(VpnStatus.Stopped, settled)
        assertEquals(QuickTileAction.Connect, QuickSurfacePolicy.tileAction(settled))
        assertEquals(WidgetAction.Connect, WidgetAction.forStatus(settled))
    }

    @Test fun realStartedAloneCanBeActive() {
        VpnStatus.entries.forEach { status ->
            assertEquals(status == VpnStatus.Started, QuickSurfacePolicy.tileActive(status))
        }
        assertEquals(QuickTileAction.Stop, QuickSurfacePolicy.tileAction(VpnStatus.Started))
        assertEquals(WidgetAction.Disconnect, WidgetAction.forStatus(VpnStatus.Started))
    }

    @Test fun authoritativeTransitionWinsOverLatePendingFlags() {
        listOf(VpnStatus.Starting, VpnStatus.Started, VpnStatus.Stopping).forEach { real ->
            assertEquals(real, QuickSurfacePolicy.status(real, pending = true, cancelled = false))
            assertEquals(real, QuickSurfacePolicy.status(real, pending = true, cancelled = true))
        }
    }

    @Test fun denialRejectedStartAndNewProcessAreDisconnectedWithoutPersistedPrediction() {
        // No accepted foreground-service request exists after denial/rejection or a fresh process.
        val status = QuickSurfacePolicy.status(VpnStatus.Stopped, pending = false, cancelled = false)
        assertEquals(VpnStatus.Stopped, status)
        assertEquals(QuickTileAction.Connect, QuickSurfacePolicy.tileAction(status))
        assertFalse(QuickSurfacePolicy.tileActive(status))
        assertEquals(VpnStatus.Stopped, QuickSurfacePolicy.status(status, pending = false, cancelled = true))
    }

    @Test fun deniedConsentAndRefusedLaunchCannotInventPending() {
        val gate = VpnStartIntentGate("test-owner")
        val denied = gate.begin()
        gate.cancel(denied)
        assertFalse(gate.launch(denied) { error("denied consent must not launch") })
        val refused = gate.begin()
        val accepted = gate.launch(refused) { false }
        assertFalse(accepted)
        assertEquals(VpnStatus.Stopped,
            QuickSurfacePolicy.status(VpnStatus.Stopped, pending = accepted, cancelled = false))

        val next = gate.begin()
        val queued = gate.launch(next) { true }
        assertTrue(queued)
        assertEquals(VpnStatus.Starting,
            QuickSurfacePolicy.status(VpnStatus.Stopped, pending = queued, cancelled = false))
        assertFalse(gate.launch(next) { error("consumed token must not launch again") })
    }

    @Test fun acceptedServiceStartRemainsCancellableUntilStopping() {
        val delivered = QuickSurfacePolicy.status(VpnStatus.Starting, pending = false, cancelled = false)
        assertEquals(QuickTileAction.Stop, QuickSurfacePolicy.tileAction(delivered))
        assertFalse(QuickSurfacePolicy.tileActive(delivered))
        assertNull(QuickSurfacePolicy.tileAction(VpnStatus.Stopping))
    }

    @Test fun oldAndroidShowsStateWithoutSubtitleAndAllVersionsDescribeIt() {
        assertEquals("Connecting… · MonetBox", QuickSurfacePolicy.tileLabel("MonetBox", "Connecting…", false))
        assertEquals("MonetBox", QuickSurfacePolicy.tileLabel("MonetBox", "Connecting…", true))
        assertEquals("MonetBox · Connecting…", QuickSurfacePolicy.tileDescription("MonetBox", "Connecting…"))
    }
}
