package com.leadaxe.lxbox.vpn

import org.junit.Assert.*
import org.junit.Test

class NotificationActionPlanTest {
    @Test fun everyPreferenceAvailabilityAndStageCombinationRetainsExistingActions() {
        for (mask in 0..7) {
            val stop = (mask and 1) != 0
            val restart = (mask and 2) != 0
            val sendEnabled = (mask and 4) != 0
            for (taildrop in listOf(false, true)) {
                for (pingRequested in listOf(false, true)) {
                    for (stage in VpnStatus.entries) {
                        val plan = NotificationActionPlan.resolve(
                            stop, restart, sendEnabled, taildrop, pingRequested,
                            pingPermitted = stage == VpnStatus.Started,
                        )
                        val send = sendEnabled && taildrop
                        assertEquals(stop, plan.stop)
                        assertEquals(restart, plan.restart)
                        assertEquals(send, plan.send)
                        assertEquals(
                            pingRequested && stage == VpnStatus.Started && !(stop && restart && send),
                            plan.ping,
                        )
                        assertTrue(listOf(plan.stop, plan.restart, plan.send, plan.ping).count { it } <= 3)
                    }
                }
            }
        }
    }

    @Test fun disabledPingRejectsAnOldActionEvenWithSpaceAndConnectedRoute() {
        val old = NotificationActionPlan.resolve(true, false, false, true, true, true)
        val current = NotificationActionPlan.resolve(true, false, false, true, false, true)
        assertTrue(old.ping)
        assertFalse(current.ping)
        assertTrue(current.stop)
    }

    @Test fun connectedButUnsupportedRouteStillHasNoPing() {
        assertFalse(NotificationActionPlan.resolve(false, false, false, false, true, false).ping)
    }

    @Test fun freeSlotNeverRequiresDisablingAButtonAutomatically() {
        val full = NotificationActionPlan.resolve(true, true, true, true, true, true)
        assertFalse(full.ping)
        assertEquals(listOf(true, true, true), listOf(full.stop, full.restart, full.send))
        val spare = NotificationActionPlan.resolve(true, true, false, true, true, true)
        assertTrue(spare.ping)
        assertEquals(listOf(true, true, false), listOf(spare.stop, spare.restart, spare.send))
    }
}
