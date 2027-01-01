package com.leadaxe.lxbox.widget

import com.leadaxe.lxbox.vpn.VpnStatus
import org.junit.Assert.*
import org.junit.Test

class WidgetDesignTest {
    @Test fun unknownAndMissingSettingsAreSafeDefaults() {
        assertEquals(WidgetSettings(), WidgetSettings.decode(null))
        assertEquals(WidgetSettings(), WidgetSettings.decode("junk|untrusted|x|x"))
    }

    @Test fun customizationRoundTripsWithIndependentWidgetIds() {
        val records = MapRecords()
        val store = WidgetSettingsStore(records)
        val one = WidgetSettings(WidgetTheme.Amoled, WidgetAccent.Rose, WidgetShape.Classic, false)
        val two = WidgetSettings(WidgetTheme.Light, WidgetAccent.Ocean, WidgetShape.Signal, true)
        assertTrue(store.save(17, one))
        assertTrue(store.save(29, two))
        assertEquals(one, store.load(17))
        assertEquals(two, store.load(29))
        assertEquals(WidgetSettings(), store.load(11))
        assertTrue(store.delete(intArrayOf(17)))
        assertEquals(WidgetSettings(), store.load(17))
        assertEquals(two, store.load(29))
    }

    @Test fun invalidIdsAndMalformedRestoreCannotModifySettings() {
        val records = MapRecords()
        val store = WidgetSettingsStore(records)
        val custom = WidgetSettings(accent = WidgetAccent.Forest)
        assertFalse(store.save(0, custom))
        assertFalse(store.save(-5, custom))
        assertTrue(store.save(7, custom))
        assertFalse(store.restore(intArrayOf(7), intArrayOf(8, 9)))
        assertFalse(store.restore(intArrayOf(7, 9), intArrayOf(8, 8)))
        assertFalse(store.restore(intArrayOf(7), intArrayOf(-1)))
        assertEquals(custom, store.load(7))
        assertEquals(setOf(7), records.values.keys)
    }

    @Test fun restoreSnapshotsOldIdsBeforeOverlappingWritesAndCleansOldKeys() {
        val records = MapRecords()
        val store = WidgetSettingsStore(records)
        val first = WidgetSettings(theme = WidgetTheme.Dark)
        val second = WidgetSettings(accent = WidgetAccent.Iris)
        store.save(1, first)
        store.save(2, second)
        store.save(8, WidgetSettings(accent = WidgetAccent.Forest))
        assertTrue(store.restore(intArrayOf(1, 2), intArrayOf(2, 3)))
        assertEquals(first, store.load(2))
        assertEquals(second, store.load(3))
        assertFalse(records.values.containsKey(1))
        assertTrue(records.values.containsKey(8))
    }

    @Test fun failedPersistenceDoesNotPretendToSave() {
        val records = MapRecords()
        records.fail = true
        assertFalse(WidgetSettingsStore(records).save(1, WidgetSettings(accent = WidgetAccent.Slate)))
        assertTrue(records.values.isEmpty())
    }

    @Test fun controlNeverInvertsAnOutOfDateCommand() {
        assertEquals(WidgetAction.Connect, WidgetAction.forStatus(VpnStatus.Stopped))
        assertEquals(WidgetAction.Disconnect, WidgetAction.forStatus(VpnStatus.Started))
        assertNull(WidgetAction.forStatus(VpnStatus.Starting))
        assertNull(WidgetAction.forStatus(VpnStatus.Stopping))
    }

    @Test fun expandedLayoutReflowsAndRespectsLargeText() {
        assertEquals(WidgetLayout.Compact, WidgetLayout.choose(WidgetKind.Compact, 300, 240, 1f))
        assertEquals(WidgetLayout.Compact, WidgetLayout.choose(WidgetKind.Dashboard, 98, 42, 1f))
        assertEquals(WidgetLayout.Controls, WidgetLayout.choose(WidgetKind.Dashboard, 136, 60, 1f))
        assertEquals(WidgetLayout.Controls, WidgetLayout.choose(WidgetKind.Dashboard, 300, 90, 3f))
        assertEquals(WidgetLayout.Bar, WidgetLayout.choose(WidgetKind.Dashboard, 160, 62, 1f))
        assertEquals(WidgetLayout.Card, WidgetLayout.choose(WidgetKind.Dashboard, 220, 150, 1f))
        assertEquals(WidgetLayout.Controls, WidgetLayout.choose(WidgetKind.Dashboard, 136, 60, 2f))
        assertEquals(WidgetLayout.Bar, WidgetLayout.choose(WidgetKind.Dashboard, 220, 150, 1.8f))
        assertEquals(WidgetLayout.Compact, WidgetLayout.choose(WidgetKind.Dashboard, 0, 0, Float.NaN))
    }

    @Test fun stationRetainsTwoTargetsOnlyWhereBothFit() {
        assertEquals(WidgetLayout.Controls, WidgetLayout.choose(WidgetKind.Dashboard, 104, 52, 1f))
        assertEquals(WidgetLayout.Compact, WidgetLayout.choose(WidgetKind.Dashboard, 103, 52, 1f))
        assertEquals(WidgetLayout.Compact, WidgetLayout.choose(WidgetKind.Dashboard, 104, 51, 1f))
    }

    @Test fun hostDimensionsMatchOrientationAndKeepKnownSmallSize() {
        val sizes = WidgetHostSizes.resolve(WidgetKind.Dashboard, 110, 260, 54, 140)
        assertEquals(WidgetSize(110, 140), sizes.current(landscape = false))
        assertEquals(WidgetSize(260, 54), sizes.current(landscape = true))
        assertEquals(
            WidgetLayout.Controls,
            WidgetLayout.choose(WidgetKind.Dashboard, sizes.portrait.width, sizes.portrait.height, 1f),
        )
        val partial = WidgetHostSizes.resolve(WidgetKind.Dashboard, 0, 98, 0, 56)
        assertEquals(WidgetSize(98, 56), partial.portrait)
        assertEquals(partial.portrait, partial.landscape)
        assertEquals(
            WidgetHostSizes(WidgetSize(180, 110), WidgetSize(180, 110)),
            WidgetHostSizes.resolve(WidgetKind.Dashboard, 0, -1, 0, 0),
        )
        assertEquals(WidgetSize(48, 48), WidgetHostSizes.resolve(WidgetKind.Compact, 0, 0, 0, 0).portrait)
    }

    @Test fun previewFitsAvailableSpaceWithoutChangingItsLayoutInputs() {
        val size = WidgetSize(360, 180)
        val fitted = size.fit(240, 200)
        assertEquals(size, fitted.render)
        assertEquals(WidgetSize(240, 120), fitted.display)
        assertEquals(2f / 3f, fitted.scale, 0.0001f)
        assertEquals(WidgetLayout.Card, WidgetLayout.choose(WidgetKind.Dashboard, size.width, size.height, 1.8f))
        val small = WidgetSize(110, 58).fit(240, 200)
        assertEquals(WidgetSize(110, 58), small.display)
        assertEquals(1f, small.scale)
    }

    @Test fun legacyNavigationBarAlwaysContrastsWhiteButtons() {
        val light = WidgetPalette.resolve(WidgetSettings(WidgetTheme.Light), false, null)
        assertEquals(light.surface, light.navigationBarColor(supportsDarkIcons = true))
        assertNotEquals(light.surface, light.navigationBarColor(supportsDarkIcons = false))
        assertTrue(WidgetPalette.contrast(light.navigationBarColor(false), 0xffffffff.toInt()) >= 4.5)
        val dark = WidgetPalette.resolve(WidgetSettings(WidgetTheme.Dark), true, null)
        assertEquals(dark.surface, dark.navigationBarColor(false))
    }

    @Test fun everyBrandPaletteIsReadableInEveryAppearanceAndSystemFallback() {
        for (theme in WidgetTheme.entries) {
            for (accent in WidgetAccent.entries) {
                for (dark in listOf(false, true)) {
                    for (system in listOf(null, 0xff000000.toInt(), 0xffffffff.toInt(), 0xffb0b0b0.toInt(), 0xffffeebb.toInt(), 0x00112233)) {
                        val palette = WidgetPalette.resolve(WidgetSettings(theme, accent), dark, system)
                        assertTrue(palette.labelContrast() >= 4.5)
                        assertTrue(palette.supportContrast() >= 4.5)
                        assertTrue(WidgetPalette.contrast(palette.activePlate, palette.onActive) >= 4.5)
                        assertTrue(WidgetPalette.contrast(palette.idlePlate, palette.onIdle) >= 4.5)
                        assertTrue(WidgetPalette.contrast(palette.surface, palette.activePlate) >= 3)
                        if (theme == WidgetTheme.Amoled) assertEquals(0xff000000.toInt(), palette.surface)
                    }
                }
            }
        }
        assertEquals(
            WidgetPalette.resolve(WidgetSettings(accent = WidgetAccent.Copper), false, null),
            WidgetPalette.resolve(WidgetSettings(accent = WidgetAccent.System), false, 0x00112233),
        )
        assertNotEquals(
            WidgetPalette.resolve(WidgetSettings(accent = WidgetAccent.Ocean), false, null),
            WidgetPalette.resolve(WidgetSettings(accent = WidgetAccent.Rose), false, null),
        )
    }

    @Test fun extendedAppearanceRecordPreservesKnownLegacyFields() {
        val settings = WidgetSettings.decode("Light|Ocean|Classic|0|Mosaic")
        assertEquals(WidgetTheme.Light, settings.theme)
        assertEquals(WidgetAccent.Ocean, settings.accent)
        assertEquals(WidgetShape.Classic, settings.shape)
        assertFalse(settings.showStatus)
    }

    @Test fun unknownOptionalStyleDoesNotEraseKnownAppearance() {
        val settings = WidgetSettings.decode("Amoled|Iris|Classic|0|FutureStyle")
        assertEquals(WidgetTheme.Amoled, settings.theme)
        assertEquals(WidgetAccent.Iris, settings.accent)
        assertEquals(WidgetShape.Classic, settings.shape)
        assertFalse(settings.showStatus)
    }

    @Test fun widgetStyleWireIsBackwardCompatibleAndRoundTripsNewChoices() {
        val standard = WidgetSettings(WidgetTheme.Light, WidgetAccent.Ocean, WidgetShape.Classic, false)
        assertEquals("Light|Ocean|Classic|0", standard.encode())
        assertEquals(standard, WidgetSettings.decode(standard.encode()))
        assertEquals(standard, WidgetSettings.decode("Light|Ocean|Classic|0|unknown"))
        for (style in listOf(WidgetStyle.Mosaic, WidgetStyle.Console)) {
            val value = standard.copy(style = style)
            assertEquals("Light|Ocean|Classic|0|${style.name}", value.encode())
            assertEquals(value, WidgetSettings.decode(value.encode()))
        }
        assertEquals(WidgetSettings(), WidgetSettings.decode("bad|Ocean|Classic|0|Mosaic"))
        assertEquals(WidgetSettings(), WidgetSettings.decode("Light|Ocean|Classic|8|Mosaic"))
    }

    @Test fun widgetStyleRemainsIndependentDuringOverlappingRestore() {
        val records = MapRecords()
        val store = WidgetSettingsStore(records)
        val a = WidgetSettings(theme = WidgetTheme.Amoled, style = WidgetStyle.Mosaic)
        val b = WidgetSettings(theme = WidgetTheme.Light, style = WidgetStyle.Console)
        assertTrue(store.save(1, a))
        assertTrue(store.save(2, b))
        assertTrue(store.restore(intArrayOf(1, 2), intArrayOf(2, 3)))
        assertEquals(a, store.load(2))
        assertEquals(b, store.load(3))
        assertEquals(WidgetSettings(), store.load(1))
    }

    @Test fun styledWidgetLayoutRequiresSpaceAndKeepsSafeFallback() {
        for (style in listOf(WidgetStyle.Mosaic, WidgetStyle.Console)) {
            fun chosen(width: Int, height: Int, font: Float = 1f, kind: WidgetKind = WidgetKind.Dashboard) =
                WidgetPresentation.choose(kind, width, height, font, style)
            assertEquals(WidgetPresentation(WidgetLayout.Compact, style), chosen(48, 48, kind = WidgetKind.Compact))
            assertEquals(WidgetPresentation(WidgetLayout.Compact, WidgetStyle.Standard), chosen(98, 42))
            assertEquals(WidgetPresentation(WidgetLayout.Controls, WidgetStyle.Standard), chosen(110, 54))
            assertEquals(WidgetPresentation(WidgetLayout.Controls, WidgetStyle.Standard), chosen(175, 64))
            assertEquals(WidgetPresentation(WidgetLayout.Bar, style), chosen(176, 64))
            assertEquals(WidgetPresentation(WidgetLayout.Card, WidgetStyle.Standard), chosen(183, 144))
            assertEquals(WidgetPresentation(WidgetLayout.Card, WidgetStyle.Standard), chosen(184, 123))
            assertEquals(WidgetPresentation(WidgetLayout.Card, style), chosen(184, 124))
            assertEquals(WidgetPresentation(WidgetLayout.Card, style), chosen(320, 144))
            assertEquals(WidgetPresentation(WidgetLayout.Controls, WidgetStyle.Standard), chosen(220, 150, 1.8f))
            assertEquals(WidgetPresentation(WidgetLayout.Card, WidgetStyle.Standard), chosen(320, 144, 1.7f))
            assertEquals(WidgetPresentation(WidgetLayout.Card, WidgetStyle.Standard), chosen(416, 235, 3f))
            assertEquals(WidgetPresentation(WidgetLayout.Card, WidgetStyle.Standard), chosen(484, 235, 3f))
            assertEquals(WidgetPresentation(WidgetLayout.Card, style), chosen(320, 176, 1.6f))
            assertEquals(WidgetPresentation(WidgetLayout.Card, WidgetStyle.Standard), chosen(320, 176, 1.7f))
            assertEquals(WidgetPresentation(WidgetLayout.Bar, style), chosen(176, 64, Float.NaN))
        }
        for (w in listOf(40, 110, 160, 184, 320, 1600)) {
            for (h in listOf(40, 52, 64, 124, 144, 1600)) {
                for (scale in listOf(1f, 1.3f, 1.7f, 3f, Float.NaN)) {
                    val coarse = WidgetLayout.choose(WidgetKind.Dashboard, w, h, scale)
                    val presentation = WidgetPresentation.choose(WidgetKind.Dashboard, w, h, scale, WidgetStyle.Standard)
                    assertEquals(WidgetStyle.Standard, presentation.style)
                    val permitted = when (coarse) {
                        WidgetLayout.Bar -> setOf(WidgetLayout.Bar, WidgetLayout.Controls)
                        WidgetLayout.Card -> setOf(WidgetLayout.Card, WidgetLayout.Controls)
                        else -> setOf(coarse)
                    }
                    assertTrue("$w x $h @ $scale: $presentation", presentation.layout in permitted)
                }
            }
        }
    }

    @Test fun styledPanelBitmapBudgetIsIndependentOfHostHints() {
        for (w in listOf(-1, 0, 40, 184, 320, 1600, Int.MAX_VALUE)) {
            for (h in listOf(-1, 0, 40, 64, 144, 1600, Int.MAX_VALUE)) {
                val bitmap = WidgetBitmapSize.forPanel(w, h)
                assertTrue(bitmap.width in 1..240)
                assertTrue(bitmap.height in 1..120)
                assertTrue(bitmap.scale.isFinite())
                assertTrue(bitmap.scale in 0f..2f)
                assertTrue(bitmap.width * bitmap.height * 4 * 3 * 2 <= 691_200)
            }
        }
        assertEquals(WidgetBitmapSize(240, 108, .75f), WidgetBitmapSize.forPanel(320, 144))
    }

    @Test fun styledOutlineAndEveryPendingGlyphAreReadable() {
        for (theme in WidgetTheme.entries) {
            for (accent in WidgetAccent.entries) {
                for (dark in listOf(false, true)) {
                    for (system in listOf(null, 0xff000000.toInt(), 0xffffffff.toInt(), 0xffb0b0b0.toInt())) {
                        val palette = WidgetPalette.resolve(WidgetSettings(theme, accent), dark, system)
                        assertTrue(WidgetPalette.contrast(palette.surface, palette.controlOutline()) >= 3)
                        assertTrue(WidgetPalette.contrast(palette.pendingPlate, palette.onPending) >= 4.5)
                        for ((fill, on) in listOf(
                            palette.activePlate to palette.onActive,
                            palette.idlePlate to palette.onIdle,
                            palette.pendingPlate to palette.onPending,
                        )) {
                            assertTrue(WidgetPalette.contrast(palette.actionRim(fill, on), on) >= 4.5)
                        }
                    }
                }
            }
        }
    }

    private class MapRecords : WidgetRecords {
        val values = mutableMapOf<Int, String>()
        var fail = false
        override fun read(id: Int) = values[id]
        override fun replace(changes: Map<Int, String?>): Boolean {
            if (fail) return false
            changes.forEach { (id, value) ->
                if (value == null) values.remove(id) else values[id] = value
            }
            return true
        }
    }
}
