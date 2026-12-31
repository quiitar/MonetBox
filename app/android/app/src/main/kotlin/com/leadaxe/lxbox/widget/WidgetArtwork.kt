package com.leadaxe.lxbox.widget

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import com.leadaxe.lxbox.vpn.VpnStatus
import kotlin.math.min
import kotlin.math.roundToInt

/** Small launcher bitmaps, bounded independently of a host's size hints. */
internal object WidgetArtwork {
    fun backdrop(width: Int, height: Int, palette: WidgetPalette): Bitmap {
        val scale = min(300f / width.coerceIn(1, 2000), 180f / height.coerceIn(1, 2000)).coerceAtMost(2f)
        val w = (width.coerceIn(1, 2000) * scale).roundToInt().coerceIn(1, 300)
        val h = (height.coerceIn(1, 2000) * scale).roundToInt().coerceIn(1, 180)
        return Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).also { bitmap ->
            val canvas = Canvas(bitmap)
            val bounds = RectF(1f, 1f, w - 1f, h - 1f)
            if (bounds.width() <= 0 || bounds.height() <= 0) return@also
            val radius = minOf(30f * scale, bounds.height() * .39f, bounds.width() * .39f)
            val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = palette.surface }
            canvas.drawRoundRect(bounds, radius, radius, fill)
            fill.color = palette.outline
            fill.style = Paint.Style.STROKE
            fill.strokeWidth = 1f
            canvas.drawRoundRect(bounds, radius, radius, fill)
        }
    }

    fun plate(status: VpnStatus, shape: WidgetShape, color: Int, outline: Int?): Bitmap {
        // A whole stable pose, not a continuous animation. RemoteViews cannot run
        // the foreground Hero's morph controller, and widgets must not poll.
        val size = 160
        return Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also { bitmap ->
            val canvas = Canvas(bitmap)
            canvas.scale(size.toFloat(), size.toFloat())
            val path = if (shape == WidgetShape.Signal) signalPath(status) else Path().apply {
                addRoundRect(RectF(.04f, .04f, .96f, .96f),
                    if (status == VpnStatus.Started) .33f else .24f,
                    if (status == VpnStatus.Started) .33f else .24f, Path.Direction.CW)
            }
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
            canvas.drawPath(path, paint)
            if (outline != null) {
                paint.color = outline
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = .006f
                canvas.drawPath(path, paint)
            }
        }
    }

    fun styledCompact(
        status: VpnStatus, shape: WidgetShape, style: WidgetStyle, color: Int, palette: WidgetPalette,
    ): Bitmap {
        val size = 160
        return Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also { bitmap ->
            val canvas = Canvas(bitmap)
            val bounds = RectF(2f, 2f, size - 2f, size - 2f)
            val radius = if (style == WidgetStyle.Console) bounds.width() / 2 else size * .27f
            val outline = if (status == VpnStatus.Started) palette.outline else palette.controlOutline()
            surface(canvas, bounds, radius, palette.surface, outline)
            drawPose(canvas, RectF(size * .085f, size * .085f, size * .915f, size * .915f),
                status, shape, color, if (status == VpnStatus.Started) null else palette.controlOutline())
        }
    }

    fun styledSurface(width: Int, height: Int, palette: WidgetPalette, radiusDp: Float = 25f): Bitmap =
        panel(width, height) { canvas, bounds, scale ->
            surface(canvas, bounds, minOf(radiusDp * scale, bounds.width() / 2, bounds.height() / 2),
                palette.surface, palette.outline)
        }

    fun styledAction(
        width: Int, height: Int, status: VpnStatus, shape: WidgetShape, style: WidgetStyle,
        color: Int, ink: Int, palette: WidgetPalette,
    ): Bitmap = panel(width, height) { canvas, bounds, scale ->
        val r = if (style == WidgetStyle.Mosaic) 23f else 20f
        val radius = minOf(r * scale, bounds.width() / 2, bounds.height() / 2)
        // The text and glyph use the same readable ink on both color layers,
        // even at the edges of a stretched contour after a launcher resize.
        surface(canvas, bounds, radius, palette.actionRim(color, ink),
            if (status == VpnStatus.Started) null else palette.controlOutline())
        val inner = RectF(bounds).apply { inset(2f * scale, 2f * scale) }
        drawPose(canvas, inner, status, shape, color, null)
    }

    private fun panel(width: Int, height: Int, draw: (Canvas, RectF, Float) -> Unit): Bitmap {
        val spec = WidgetBitmapSize.forPanel(width, height)
        return Bitmap.createBitmap(spec.width, spec.height, Bitmap.Config.ARGB_8888).also {
            val bounds = RectF(1f, 1f, spec.width - 1f, spec.height - 1f)
            if (bounds.width() > 0 && bounds.height() > 0) draw(Canvas(it), bounds, spec.scale)
        }
    }

    private fun surface(canvas: Canvas, bounds: RectF, radius: Float, color: Int, outline: Int?) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
        canvas.drawRoundRect(bounds, radius, radius, paint)
        if (outline != null) {
            paint.color = outline
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1f
            canvas.drawRoundRect(bounds, radius, radius, paint)
        }
    }

    private fun drawPose(
        canvas: Canvas, bounds: RectF, status: VpnStatus, shape: WidgetShape, color: Int, outline: Int?,
    ) {
        if (bounds.width() <= 0 || bounds.height() <= 0) return
        val path = if (shape == WidgetShape.Signal) signalPath(status) else Path().apply {
            addRoundRect(RectF(.04f, .04f, .96f, .96f),
                if (status == VpnStatus.Started) .33f else .24f,
                if (status == VpnStatus.Started) .33f else .24f, Path.Direction.CW)
        }
        canvas.save()
        canvas.translate(bounds.left, bounds.top)
        canvas.scale(bounds.width(), bounds.height())
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
        canvas.drawPath(path, paint)
        if (outline != null) {
            paint.color = outline
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = .006f
            canvas.drawPath(path, paint)
        }
        canvas.restore()
    }

    private data class Knot(val x: Float, val y: Float, val tx: Float, val ty: Float)

    /**
     * Native static counterparts of MonetBox's Signal Hero geometry
     * (app/lib/screens/home/widgets/signal_hero_geometry.dart). Same six knots
     * and tangent continuity; no new branding or animation engine.
     */
    private fun signalPath(status: VpnStatus): Path {
        val knots = when (status) {
            VpnStatus.Stopped -> arrayOf(
                Knot(.026f,.51f,0f,-.19f), Knot(.245f,.12f,.13f,-.014f),
                Knot(.745f,.085f,.145f,.01f), Knot(.974f,.45f,0f,.20f),
                Knot(.76f,.895f,-.13f,.008f), Knot(.245f,.875f,-.14f,-.008f),
            )
            VpnStatus.Starting -> arrayOf(
                Knot(.034f,.58f,0f,-.18f), Knot(.255f,.17f,.145f,-.025f),
                Knot(.78f,.075f,.14f,-.005f), Knot(.975f,.385f,0f,.20f),
                Knot(.75f,.925f,-.14f,0f), Knot(.24f,.855f,-.145f,-.03f),
            )
            VpnStatus.Started -> arrayOf(
                Knot(.026f,.54f,0f,-.205f), Knot(.235f,.18f,.142f,.004f),
                Knot(.79f,.062f,.14f,-.006f), Knot(.976f,.36f,0f,.21f),
                Knot(.765f,.94f,-.145f,-.003f), Knot(.235f,.825f,-.136f,-.018f),
            )
            VpnStatus.Stopping -> arrayOf(
                Knot(.035f,.46f,0f,-.205f), Knot(.24f,.08f,.145f,-.007f),
                Knot(.745f,.14f,.14f,.015f), Knot(.966f,.525f,0f,.195f),
                Knot(.745f,.885f,-.13f,.004f), Knot(.245f,.925f,-.14f,-.006f),
            )
        }
        return Path().apply {
            moveTo(knots.first().x, knots.first().y)
            for (i in knots.indices) {
                val current = knots[i]
                val next = knots[(i + 1) % knots.size]
                cubicTo(
                    current.x + current.tx, current.y + current.ty,
                    next.x - next.tx, next.y - next.ty,
                    next.x, next.y,
                )
            }
            close()
        }
    }
}
