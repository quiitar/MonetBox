package com.leadaxe.lxbox.vpn

import org.junit.Assert.*
import org.junit.Test

class NotificationPingTest {
    private val key = NotificationPing.Key("MonetBox", "VPN: Auto")
    private val other = NotificationPing.Key("MonetBox", "VPN: B")

    @Test fun `one invocation at a time and zero ms is valid`() {
        val ping = NotificationPing()
        val id = ping.begin(key)!!
        assertEquals(NotificationPing.View.Checking, ping.view(key))
        assertNull(ping.begin(key))
        assertTrue(ping.complete(id, 0))
        assertEquals(NotificationPing.View.Result(0), ping.view(key))
        assertNotNull(ping.begin(key))
    }

    @Test fun `error is displayed but retry remains possible`() {
        val ping = NotificationPing()
        val id = ping.begin(key)!!
        assertTrue(ping.complete(id, null))
        assertEquals(NotificationPing.View.Failed, ping.view(key))
        assertNotNull(ping.begin(key))
    }

    @Test fun `invalidate drops in flight result without parallel request`() {
        val ping = NotificationPing()
        val id = ping.begin(key)!!
        assertTrue(ping.invalidate())
        assertFalse(ping.isCurrent(id))
        assertNull(ping.view(key))
        assertNull(ping.begin(key))
        assertFalse(ping.complete(id, 42))
        assertNotNull(ping.begin(key))
    }

    @Test fun `UI deadline shows failure and late native response cannot replace it`() {
        val ping = NotificationPing()
        val id = ping.begin(key)!!
        assertTrue(ping.expire(id))
        assertEquals(NotificationPing.View.Failed, ping.view(key))
        assertFalse(ping.isCurrent(id))
        assertNull(ping.begin(key))
        assertFalse(ping.complete(id, 50))
        assertEquals(NotificationPing.View.Failed, ping.view(key))
        assertNotNull(ping.begin(key))
    }

    @Test fun `changed label clears result and stale completion is ignored`() {
        val ping = NotificationPing()
        val first = ping.begin(key)!!
        assertTrue(ping.complete(first, 1))
        assertNull(ping.view(other))
        val second = ping.begin(other)!!
        assertFalse(ping.complete(first, 99))
        assertEquals(NotificationPing.View.Checking, ping.view(other))
        assertTrue(ping.complete(second, 2))
    }

    @Test fun `default route resolves through auto to one known proxy only`() {
        val selected = mapOf("VPN" to "Auto", "Auto" to "A")
        assertEquals("A", NotificationPing.selectedProxy("VPN", selected, setOf("A", "B")))
        assertEquals("A", NotificationPing.selectedProxy("A", selected, setOf("A")))
        assertNull(NotificationPing.selectedProxy("VPN", selected, setOf("B")))
        assertNull(NotificationPing.selectedProxy("missing", selected, setOf("A")))
        assertNull(NotificationPing.selectedProxy("VPN", mapOf("VPN" to "Auto", "Auto" to "VPN"), setOf("A")))
        assertNull(NotificationPing.selectedProxy("VPN", mapOf("VPN" to ""), setOf("A")))
    }

    @Test fun `only spare Android action slot can show ping`() {
        assertTrue(NotificationPing.hasActionSlot(true, true, false))
        assertTrue(NotificationPing.hasActionSlot(false, true, true))
        assertFalse(NotificationPing.hasActionSlot(true, true, true))
    }
}
