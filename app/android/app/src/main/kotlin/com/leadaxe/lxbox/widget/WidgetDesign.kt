package com.leadaxe.lxbox.widget

import com.leadaxe.lxbox.vpn.VpnStatus
import kotlin.math.pow
import kotlin.math.roundToInt

internal enum class WidgetTheme { System, Light, Dark, Amoled }

/** Match the six original MonetBox accent seeds; wallpaper is optional. */
internal enum class WidgetAccent(val seed: Int) {
    System(0xffc6531b.toInt()),
    Copper(0xffc6531b.toInt()),
    Ocean(0xff2277a3.toInt()),
    Forest(0xff3b8066.toInt()),
    Iris(0xff6155be.toInt()),
    Rose(0xffa64c77.toInt()),
    Slate(0xff62666e.toInt()),
}

internal enum class WidgetShape { Signal, Classic }
internal enum class WidgetStyle { Standard, Mosaic, Console }
internal enum class WidgetKind { Compact, Dashboard }

internal enum class WidgetAction {
    Connect, Disconnect;

    companion object {
        // Never use a toggle: a frame on the launcher can be stale.
        fun forStatus(status: VpnStatus): WidgetAction? = when (status) {
            VpnStatus.Stopped -> Connect
            VpnStatus.Started -> Disconnect
            VpnStatus.Starting, VpnStatus.Stopping -> null
        }
    }
}

internal enum class WidgetLayout {
    Compact, Controls, Bar, Card;
    companion object {
        fun choose(kind: WidgetKind, width: Int, height: Int, scale: Float): WidgetLayout {
            val textScale = if (scale.isFinite()) scale.coerceIn(1f, 3f) else 1f
            val extra = textScale - 1f
            if (kind == WidgetKind.Compact || width < 104 || height < 52) return Compact
            if (width < 152 + 60 * extra || height < 54 + 34 * extra) return Controls
            return if (width >= 176 + 65 * extra && height >= 106 + 40 * extra) Card else Bar
        }
    }
}

internal data class WidgetPresentation(val layout: WidgetLayout, val style: WidgetStyle) {
    companion object {
        fun choose(kind: WidgetKind, width: Int, height: Int, scale: Float, requested: WidgetStyle): WidgetPresentation {
            val layout = WidgetLayout.choose(kind, width, height, scale)
            val textScale = if (scale.isFinite()) scale.coerceIn(1f, 3f) else 1f
            val extra = textScale - 1f
            val fits = when (layout) {
                WidgetLayout.Compact -> kind == WidgetKind.Compact
                WidgetLayout.Controls -> false
                WidgetLayout.Bar -> width >= 176 + 110 * extra && height >= 62 + 32 * extra
                // The card command row is 56dp; a very large CJK font plus
                // glyph can exceed it even when the host is otherwise roomy.
                WidgetLayout.Card -> textScale <= 1.6f && width >= 184 + 150 * extra && height >= 124 + 52 * extra
            }
            if (requested != WidgetStyle.Standard && fits) return WidgetPresentation(layout, requested)

            val standardBarFits = width >= 176 + 120 * extra && height >= 56 + 34 * extra
            val standardCardFits = width >= 176 + 110 * extra
            val standardLayout = when (layout) {
                WidgetLayout.Card -> if (standardCardFits) WidgetLayout.Card else WidgetLayout.Controls
                WidgetLayout.Bar -> if (standardBarFits) WidgetLayout.Bar else WidgetLayout.Controls
                else -> layout
            }
            return WidgetPresentation(standardLayout, WidgetStyle.Standard)
        }
    }
}

/** Limit three independently painted panels plus their alternate-orientation copies. */
internal data class WidgetBitmapSize(val width: Int, val height: Int, val scale: Float) {
    companion object {
        fun forPanel(width: Int, height: Int): WidgetBitmapSize {
            val w = width.coerceIn(1, 2000)
            val h = height.coerceIn(1, 2000)
            val scale = minOf(240f / w, 120f / h, 2f)
            return WidgetBitmapSize(
                (w * scale).roundToInt().coerceIn(1, 240),
                (h * scale).roundToInt().coerceIn(1, 120),
                scale,
            )
        }
    }
}

/** A host's dimensions are in dp, excluding launcher padding. */
internal data class WidgetSize(val width: Int, val height: Int) {
    fun fit(maxWidth: Int, maxHeight: Int): WidgetPreview {
        val scale = minOf(
            1f, maxWidth.coerceAtLeast(1).toFloat() / width,
            maxHeight.coerceAtLeast(1).toFloat() / height,
        )
        return WidgetPreview(this, WidgetSize(
            (width * scale).roundToInt().coerceAtLeast(1),
            (height * scale).roundToInt().coerceAtLeast(1),
        ), scale)
    }
}

internal data class WidgetPreview(val render: WidgetSize, val display: WidgetSize, val scale: Float)

internal data class WidgetHostSizes(val portrait: WidgetSize, val landscape: WidgetSize) {
    fun current(landscape: Boolean) = if (landscape) this.landscape else portrait

    companion object {
        fun resolve(kind: WidgetKind, minWidth: Int, maxWidth: Int, minHeight: Int, maxHeight: Int): WidgetHostSizes {
            val fallback = if (kind == WidgetKind.Compact) WidgetSize(48, 48) else WidgetSize(180, 110)
            // Preserve a small real host size. Only a missing dimension uses
            // the other orientation's hint or the provider's default.
            fun known(value: Int, other: Int, default: Int) =
                (value.takeIf { it > 0 } ?: other.takeIf { it > 0 } ?: default).coerceAtMost(1600)
            return WidgetHostSizes(
                WidgetSize(known(minWidth, maxWidth, fallback.width), known(maxHeight, minHeight, fallback.height)),
                WidgetSize(known(maxWidth, minWidth, fallback.width), known(minHeight, maxHeight, fallback.height)),
            )
        }
    }
}

internal data class WidgetSettings(
    val theme: WidgetTheme = WidgetTheme.System,
    val accent: WidgetAccent = WidgetAccent.System,
    val shape: WidgetShape = WidgetShape.Signal,
    val showStatus: Boolean = true,
    val style: WidgetStyle = WidgetStyle.Standard,
) {
    fun encode(): String {
        val legacy = "${theme.name}|${accent.name}|${shape.name}|${if (showStatus) 1 else 0}"
        return if (style == WidgetStyle.Standard) legacy else "$legacy|${style.name}"
    }

    companion object {
        fun decode(raw: String?): WidgetSettings {
            val parts = raw?.split('|')?.takeIf { it.size == 4 || it.size == 5 } ?: return WidgetSettings()
            val theme = WidgetTheme.entries.firstOrNull { it.name == parts[0] } ?: return WidgetSettings()
            val accent = WidgetAccent.entries.firstOrNull { it.name == parts[1] } ?: return WidgetSettings()
            val shape = WidgetShape.entries.firstOrNull { it.name == parts[2] } ?: return WidgetSettings()
            val status = when (parts[3]) {
                "1" -> true
                "0" -> false
                else -> return WidgetSettings()
            }
            val style = WidgetStyle.entries.firstOrNull { it.name == parts.getOrNull(4) } ?: WidgetStyle.Standard
            return WidgetSettings(theme, accent, shape, status, style)
        }
    }
}

/** Per-instance records. One batch replacement maps to one preference transaction. */
internal interface WidgetRecords {
    fun read(id: Int): String?
    fun replace(changes: Map<Int, String?>): Boolean
}

internal class WidgetSettingsStore(private val records: WidgetRecords) {
    fun load(id: Int) = if (id > 0) WidgetSettings.decode(records.read(id)) else WidgetSettings()
    fun save(id: Int, settings: WidgetSettings) =
        id > 0 && records.replace(mapOf(id to settings.encode()))

    fun delete(ids: IntArray): Boolean =
        records.replace(ids.filter { it > 0 }.associateWith { null })

    fun restore(oldIds: IntArray, newIds: IntArray): Boolean {
        if (oldIds.size != newIds.size || oldIds.any { it <= 0 } || newIds.any { it <= 0 } ||
            oldIds.distinct().size != oldIds.size || newIds.distinct().size != newIds.size) return false
        // Capture every old value before writing: an old ID can also be a new ID.
        val snapshots = oldIds.map { load(it).encode() }
        val changes = mutableMapOf<Int, String?>()
        oldIds.forEach { changes[it] = null }
        newIds.forEachIndexed { index, id -> changes[id] = snapshots[index] }
        return records.replace(changes)
    }
}

internal data class WidgetPalette(
    val surface: Int,
    val label: Int,
    val support: Int,
    val outline: Int,
    val activePlate: Int,
    val onActive: Int,
    val idlePlate: Int,
    val onIdle: Int,
    val pendingPlate: Int,
    val onPending: Int,
) {
    fun labelContrast() = contrast(surface, label)
    fun supportContrast() = contrast(surface, support)
    fun actionRim(fill: Int, onFill: Int): Int {
        val fartherInk = if (contrast(onFill, black) >= contrast(onFill, white)) black else white
        return mix(fill, fartherInk, .16)
    }
    fun controlOutline(): Int {
        var result = outline
        while (contrast(surface, result) < 3.0 && result != label) {
            result = mix(result, label, .22)
        }
        return result
    }
    // Android 7 uses white navigation icons even in a light editor.
    fun navigationBarColor(supportsDarkIcons: Boolean) =
        if (supportsDarkIcons || contrast(surface, 0xffffffff.toInt()) >= 4.5) surface else label

    companion object {
        private val black = 0xff000000.toInt()
        private val white = 0xffffffff.toInt()

        fun resolve(settings: WidgetSettings, systemDark: Boolean, wallpaperAccent: Int?): WidgetPalette {
            val dark = when (settings.theme) {
                WidgetTheme.System -> systemDark
                WidgetTheme.Amoled, WidgetTheme.Dark -> true
                WidgetTheme.Light -> false
            }
            val seed = if (settings.accent == WidgetAccent.System) {
                wallpaperAccent?.takeIf { it ushr 24 == 255 } ?: WidgetAccent.Copper.seed
            } else settings.accent.seed
            val surface = when {
                settings.theme == WidgetTheme.Amoled -> black
                dark -> 0xff1b1c1c.toInt()
                else -> 0xfffbfaf9.toInt()
            }
            val label = if (dark) 0xfff5f0eb.toInt() else 0xff1d1d1d.toInt()
            val support = if (dark) 0xffc5c6c1.toInt() else 0xff454745.toInt()
            val outline = if (dark) 0xff474a47.toInt() else 0xffc8c8c3.toInt()
            val toward = if (dark) white else black
            var active = mix(seed, toward, if (dark) .40 else .17)
            // Make the button silhouette perceivable even with an extreme wallpaper seed.
            while (contrast(surface, active) < 3.0 && active != toward) {
                active = mix(active, toward, .20)
            }
            val idle = mix(surface, if (dark) white else seed, if (dark) .11 else .14)
            val pending = mix(surface, active, .26)
            return WidgetPalette(
                surface, label, support, outline,
                active, readableInk(active), idle, readableInk(idle), pending, readableInk(pending),
            )
        }

        private fun readableInk(on: Int): Int =
            if (contrast(on, black) >= contrast(on, white)) black else white

        fun contrast(a: Int, b: Int): Double {
            val first = luminance(a)
            val second = luminance(b)
            return (maxOf(first, second) + .05) / (minOf(first, second) + .05)
        }

        private fun luminance(value: Int): Double {
            fun channel(shift: Int): Double {
                val x = ((value ushr shift) and 255) / 255.0
                return if (x <= .04045) x / 12.92 else ((x + .055) / 1.055).pow(2.4)
            }
            return .2126 * channel(16) + .7152 * channel(8) + .0722 * channel(0)
        }

        private fun mix(from: Int, to: Int, ratio: Double): Int {
            fun channel(shift: Int) = ((((from ushr shift) and 255) * (1 - ratio) +
                ((to ushr shift) and 255) * ratio).roundToInt()).coerceIn(0, 255)
            return (255 shl 24) or (channel(16) shl 16) or (channel(8) shl 8) or channel(0)
        }
    }
}
