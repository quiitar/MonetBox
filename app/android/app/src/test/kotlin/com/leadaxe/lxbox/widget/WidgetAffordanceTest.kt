package com.leadaxe.lxbox.widget

import org.junit.Assert.*
import org.junit.Test
import org.w3c.dom.Element
import org.w3c.dom.Node
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class WidgetAffordanceTest {
    private val android = "http://schemas.android.com/apk/res/android"

    private fun elements(layout: String): List<Element> {
        val factory = DocumentBuilderFactory.newInstance().apply {
            isNamespaceAware = true
            setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
        }
        val path = File("src/main/res/layout/$layout.xml")
        val nodes = factory.newDocumentBuilder().parse(path).getElementsByTagName("*")
        return (0 until nodes.length).map { nodes.item(it) as Element }
    }

    private fun List<Element>.id(name: String): Element = single {
        it.getAttributeNS(android, "id").substringAfter('/') == name
    }

    private fun Element.attr(name: String) = getAttributeNS(android, name)

    private fun Element.isWithin(ancestor: Element): Boolean {
        var node: Node? = parentNode
        while (node != null) {
            if (node == ancestor) return true
            node = node.parentNode
        }
        return false
    }

    private fun assertIndependentCommands(layout: String) {
        val views = elements(layout)
        val control = views.id("widget_control")
        val edit = views.id("widget_edit")
        assertFalse("Edit must not inherit the control action", edit.isWithin(control))
        assertFalse("Control must not inherit the edit action", control.isWithin(edit))
        for (name in listOf("widget_plate", "widget_glyph", "widget_primary", "widget_support")) {
            val view = views.id(name)
            assertTrue("$layout/$name belongs to control", view.isWithin(control))
            assertFalse("$layout/$name cannot be an appearance action", view.isWithin(edit))
        }
        assertTrue("Visible appearance affordance belongs to edit", views.id("widget_edit_icon").isWithin(edit))
        assertEquals("@drawable/ic_widget_tune", views.id("widget_edit_icon").attr("src"))
        assertEquals("yes", control.attr("importantForAccessibility"))
        assertEquals("yes", edit.attr("importantForAccessibility"))
        assertEquals("48dp", edit.attr("layout_width"))
        assertEquals("48dp", edit.attr("minHeight"))
        assertEquals("48dp", control.attr("minHeight"))
    }

    @Test fun barVisibleLabelsAndGlyphBelongToTheirAdvertisedControl() {
        assertIndependentCommands("widget_monet_bar")
    }

    @Test fun cardVisibleActionLabelsBelongToTheirAdvertisedControl() {
        assertIndependentCommands("widget_monet_card")
    }

    private fun layout(width: Int, height: Int, scale: Float, style: WidgetStyle = WidgetStyle.Standard) =
        WidgetPresentation.choose(WidgetKind.Dashboard, width, height, scale, style)

    @Test fun standardBarOnlyShowsTextWithSpaceForSeparateActionsAndLocalizedLabels() {
        assertEquals(WidgetLayout.Controls, layout(152, 64, 1f).layout)
        assertEquals(WidgetLayout.Controls, layout(175, 64, 1f).layout)
        assertEquals(WidgetLayout.Bar, layout(176, 64, 1f).layout)
        assertEquals(WidgetLayout.Controls, layout(176, 55, 1f).layout)
        assertEquals(WidgetLayout.Bar, layout(176, 56, 1f).layout)
        assertEquals(WidgetLayout.Controls, layout(182, 80, 1.5f).layout)
        assertEquals(WidgetLayout.Controls, layout(235, 80, 1.5f).layout)
        assertEquals(WidgetLayout.Bar, layout(236, 80, 1.5f).layout)
        assertEquals(WidgetLayout.Controls, layout(415, 130, 3f).layout)
        assertEquals(WidgetLayout.Bar, layout(416, 130, 3f).layout)
    }

    @Test fun standardCardPreservesDefaultSizeAndReflowsBeforeLargeTextClips() {
        assertEquals(WidgetLayout.Card, layout(180, 110, 1f).layout)
        assertEquals(WidgetLayout.Controls, layout(209, 146, 1.5f).layout)
        assertEquals(WidgetLayout.Controls, layout(230, 146, 1.5f).layout)
        assertEquals(WidgetLayout.Card, layout(231, 146, 1.5f).layout)
        assertEquals(WidgetLayout.Controls, layout(395, 235, 3f).layout)
        assertEquals(WidgetLayout.Card, layout(396, 235, 3f).layout)
    }

    @Test fun styledPresentationsKeepTheirOwnFitChecks() {
        for (style in listOf(WidgetStyle.Mosaic, WidgetStyle.Console)) {
            assertEquals(WidgetPresentation(WidgetLayout.Bar, style), layout(176, 64, 1f, style))
            assertEquals(WidgetPresentation(WidgetLayout.Card, style), layout(184, 124, 1f, style))
            assertEquals(WidgetPresentation(WidgetLayout.Controls, WidgetStyle.Standard), layout(182, 80, 1.5f, style))
            assertEquals(WidgetPresentation(WidgetLayout.Card, style), layout(320, 176, 1.6f, style))
        }
    }
}
