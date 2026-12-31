package com.leadaxe.lxbox.vpn

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element

class NotificationRestartLabelTest {
    private fun assertRestartLabel(valuesDir: String, expected: String) {
        val strings = File("src/main/res/$valuesDir/strings.xml")
        val factory = DocumentBuilderFactory.newInstance().apply {
            setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
        }
        val entries = factory.newDocumentBuilder().parse(strings).getElementsByTagName("string")
        val labels = (0 until entries.length).mapNotNull { entries.item(it) as? Element }
            .filter { it.getAttribute("name") == "notification_action_reconnect" }
        assertEquals("$valuesDir contains exactly one restart notification label", 1, labels.size)
        assertEquals("$valuesDir restart notification label", expected, labels.single().textContent)
    }

    @Test fun `English notification restart label is plain text`() =
        assertRestartLabel("values", "Restart")

    @Test fun `Russian notification restart label is plain text`() =
        assertRestartLabel("values-ru", "Рестарт")

    @Test fun `Chinese notification restart label is plain text`() =
        assertRestartLabel("values-zh", "重连")

    @Test fun `foreground restart action retains localized label and restart intent`() {
        val source = File("src/main/kotlin/com/leadaxe/lxbox/vpn/ServiceNotification.kt").readText()
        assertTrue(
            Regex("L10n\\.str\\(service, R\\.string\\.notification_action_reconnect\\),\\s*" +
                "broadcastPI\\(BoxVpnService\\.ACTION_RECONNECT, 2\\),").containsMatchIn(source),
        )
    }
}
