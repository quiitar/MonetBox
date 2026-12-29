package com.leadaxe.lxbox.vpn

import org.junit.Assert.*
import org.junit.Test

class VpnStartConsentStateTest {
    @Test
    fun closedConsentRemainsVisibleUntilNextAcceptedStart() {
        val state = VpnStartConsentState<Any>()
        val first = Any()
        val second = Any()
        assertTrue(state.begin(first))
        assertEquals("none", state.phase)
        state.showDialog(first)
        assertEquals("open", state.phase)
        assertFalse(state.begin(second))
        assertEquals("open", state.phase)
        state.closeDialog(first)
        assertEquals("closed", state.phase)
        assertFalse(state.begin(second))
        assertEquals("closed", state.phase)
        assertTrue(state.finish(first))
        assertEquals("closed", state.phase)
        assertTrue(state.begin(second))
        assertEquals("none", state.phase)
        assertFalse(state.finish(first))
        assertEquals("none", state.phase)
        assertTrue(state.finish(second))
    }

    @Test
    fun denialOrPermanentDetachCanFinishAnOpenDialog() {
        val state = VpnStartConsentState<Any>()
        val owner = Any()
        assertTrue(state.begin(owner))
        state.showDialog(owner)
        assertTrue(state.finish(owner))
        assertEquals("closed", state.phase)
        assertFalse(state.finish(owner))
        assertTrue(state.begin(Any()))
        assertEquals("none", state.phase)
    }
}
