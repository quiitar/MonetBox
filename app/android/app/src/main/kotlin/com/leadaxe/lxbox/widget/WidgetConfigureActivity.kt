package com.leadaxe.lxbox.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import com.leadaxe.lxbox.R
import com.leadaxe.lxbox.vpn.L10n
import com.leadaxe.lxbox.vpn.TunnelState
import com.leadaxe.lxbox.vpn.VpnStatus
import kotlin.math.roundToInt

/**
 * Standard launcher configuration activity. An incoming appWidgetId selects
 * only the appearance of an existing MonetBox widget. No supplied extra can
 * perform a VPN action or persist a choice without an explicit Apply tap.
 */
class WidgetConfigureActivity : Activity() {

    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var kind: WidgetKind
    private var settings = WidgetSettings()
    private var sampleStatus = VpnStatus.Stopped
    private lateinit var editorColors: WidgetPalette
    private lateinit var preview: FrameLayout
    private lateinit var previewSizeHint: TextView
    private val controls = mutableListOf<Choice>()
    private data class Choice(val button: Button, val selected: () -> Boolean, val swatch: Int?)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        widgetId = runCatching {
            intent?.getIntExtra(
                AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID,
            ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        }.getOrDefault(AppWidgetManager.INVALID_APPWIDGET_ID)
        val owner = MonetWidgets.kindOf(this, AppWidgetManager.getInstance(this), widgetId)
        if (owner == null) {
            finish()
            return
        }
        kind = owner
        settings = if (savedInstanceState?.containsKey(KEY_SETTINGS) == true) {
            WidgetSettings.decode(savedInstanceState.getString(KEY_SETTINGS))
        } else MonetWidgets.settingsStore(this).load(widgetId)
        sampleStatus = VpnStatus.entries.firstOrNull {
            it.name == savedInstanceState?.getString(KEY_SAMPLE_STATUS)
        } ?: TunnelState.status
        editorColors = MonetWidgets.palette(this, WidgetSettings(accent = WidgetAccent.Copper))
        val light = WidgetPalette.contrast(editorColors.surface, Color.BLACK) >= 4.5
        window.statusBarColor = editorColors.surface
        window.navigationBarColor = editorColors.navigationBarColor(
            supportsDarkIcons = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O,
        )
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = (if (light) View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR else 0) or
            (if (light && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR else 0)
        buildContent()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putString(KEY_SETTINGS, settings.encode())
        outState.putString(KEY_SAMPLE_STATUS, sampleStatus.name)
        super.onSaveInstanceState(outState)
    }

    private fun buildContent() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(editorColors.surface)
            fitsSystemWindows = true
        }
        val scroll = ScrollView(this).apply {
            id = R.id.widget_editor_scroll
            isFillViewport = true
        }
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(12), dp(20), dp(18))
        }
        scroll.addView(body, FrameLayout.LayoutParams(-1, -2))
        root.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        body.addView(label(text(R.string.app_name), 12f, editorColors.support, true), rowParams(2))
        body.addView(label(text(R.string.widget_editor_title), 28f, editorColors.label, true), rowParams(6))
        body.addView(label(text(R.string.widget_editor_subtitle), 14f, editorColors.support), rowParams(14))

        val previewPanel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = rounded(editorColors.idlePlate, 26)
            setPadding(dp(10), dp(12), dp(10), dp(12))
        }
        val previewLabel = label(text(R.string.widget_preview_label), 12f, editorColors.label, true)
        previewPanel.addView(previewLabel, rowParams(4))
        preview = FrameLayout(this)
        previewPanel.addView(preview, LinearLayout.LayoutParams(-1, -2))
        val hint = label(text(R.string.widget_preview_hint), 12f, editorColors.support).apply {
            gravity = Gravity.CENTER
        }
        previewPanel.addView(hint, rowParams(8))
        previewSizeHint = label("", 12f, editorColors.support).apply {
            gravity = Gravity.CENTER
            visibility = View.GONE
        }
        previewPanel.addView(previewSizeHint, rowParams(8))
        addChoices(
            previewPanel, listOf(VpnStatus.Stopped, VpnStatus.Started, VpnStatus.Starting, VpnStatus.Stopping),
            { MonetWidgets.statusLabel(this, it) }, { sampleStatus == it },
        ) { sampleStatus = it }
        body.addView(previewPanel)

        section(body, R.string.widget_style)
        addChoices(body, WidgetStyle.entries, { styleLabel(it) }, { settings.style == it }) {
            settings = settings.copy(style = it)
        }

        section(body, R.string.widget_theme)
        addChoices(body, WidgetTheme.entries, { themeLabel(it) }, { settings.theme == it }) {
            settings = settings.copy(theme = it)
        }

        section(body, R.string.widget_accent)
        addChoices(
            body, WidgetAccent.entries, { accentLabel(it) }, { settings.accent == it },
            swatch = { MonetWidgets.palette(this, WidgetSettings(accent = it)).activePlate },
        ) { settings = settings.copy(accent = it) }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            body.addView(label(text(R.string.widget_wallpaper_fallback), 12f, editorColors.support), rowParams(4))
        }

        section(body, R.string.widget_shape)
        addChoices(body, WidgetShape.entries, { shapeLabel(it) }, { settings.shape == it }) {
            settings = settings.copy(shape = it)
        }

        if (kind == WidgetKind.Dashboard) {
            val show = Switch(this).apply {
                this.text = text(R.string.widget_show_status)
                textSize = 14f
                setTextColor(editorColors.label)
                minHeight = dp(48)
                isChecked = settings.showStatus
                setOnCheckedChangeListener { _, checked ->
                    settings = settings.copy(showStatus = checked)
                    renderPreview()
                }
            }
            body.addView(show)
        }

        val actions = LinearLayout(this).apply {
            gravity = Gravity.END
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(20), dp(8), dp(20), dp(12))
        }
        val cancel = button(text(R.string.widget_cancel)).apply {
            background = rounded(editorColors.idlePlate, 22)
            setTextColor(editorColors.onIdle)
            setOnClickListener { finish() }
        }
        val save = button(text(R.string.widget_save)).apply {
            background = rounded(editorColors.activePlate, 22)
            setTextColor(editorColors.onActive)
            setOnClickListener { this@WidgetConfigureActivity.save() }
        }
        actions.addView(cancel, LinearLayout.LayoutParams(0, -2, 1f))
        actions.addView(save, LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = dp(10) })
        root.addView(actions, LinearLayout.LayoutParams(-1, -2))
        setContentView(root)
        refreshChoices()
    }

    private fun refreshChoices() {
        controls.forEach { choice ->
            val selected = choice.selected()
            choice.button.isSelected = selected
            choice.button.background = rounded(
                if (selected) editorColors.activePlate else editorColors.surface,
                18, if (selected) null else editorColors.outline,
            )
            choice.button.setTextColor(if (selected) editorColors.onActive else editorColors.label)
            choice.swatch?.let { color ->
                val dot = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(color)
                    setStroke(dp(1), if (selected) editorColors.onActive else editorColors.outline)
                    setBounds(0, 0, dp(14), dp(14))
                }
                choice.button.setCompoundDrawablesRelative(dot, null, null, null)
                choice.button.compoundDrawablePadding = dp(8)
            }
        }
        renderPreview()
    }

    private fun renderPreview() {
        val configuration = resources.configuration
        val screenWidth = configuration.screenWidthDp.takeIf { it > 0 } ?: 320
        val dimensions = MonetWidgets.hostSizes(
            kind, AppWidgetManager.getInstance(this).getAppWidgetOptions(widgetId),
        ).current(landscape = configuration.orientation == Configuration.ORIENTATION_LANDSCAPE)
        val fitted = dimensions.fit((screenWidth - 68).coerceAtLeast(1), 200)
        val presentation = WidgetPresentation.choose(
            kind, fitted.render.width, fitted.render.height, configuration.fontScale, settings.style,
        )
        val hints = buildList {
            if (kind == WidgetKind.Dashboard) {
                when (presentation.layout) {
                    WidgetLayout.Compact -> add(R.string.widget_preview_compact_hint)
                    WidgetLayout.Controls -> add(R.string.widget_preview_controls_hint)
                    else -> Unit
                }
                if (settings.style != WidgetStyle.Standard && presentation.style == WidgetStyle.Standard) {
                    add(R.string.widget_style_fallback_hint)
                }
            }
        }
        previewSizeHint.visibility = if (hints.isEmpty()) View.GONE else View.VISIBLE
        previewSizeHint.text = hints.joinToString("\n") { text(it) }
        preview.removeAllViews()
        preview.layoutParams = preview.layoutParams.apply { height = dp(fitted.display.height) }
        // Render at actual host dimensions; scaling the finished frame keeps
        // narrow Station layouts and large-text thresholds identical to the launcher.
        val remote = MonetWidgets.views(this, kind, fitted.render.width, fitted.render.height, settings, sampleStatus)
        val frame = remote.apply(this, preview)
        frame.scaleX = fitted.scale
        frame.scaleY = fitted.scale
        preview.addView(frame, FrameLayout.LayoutParams(
            dp(fitted.render.width), dp(fitted.render.height), Gravity.CENTER,
        ))
    }

    private fun save() {
        val manager = AppWidgetManager.getInstance(this)
        if (MonetWidgets.kindOf(this, manager, widgetId) != kind) {
            finish()
            return
        }
        val store = MonetWidgets.settingsStore(this)
        val previous = store.load(widgetId)
        val saved = store.save(widgetId, settings)
        val updated = saved && MonetWidgets.update(this, widgetId, kind)
        if (!updated) {
            if (saved) store.save(widgetId, previous)
            Toast.makeText(this, text(R.string.widget_save_error), Toast.LENGTH_SHORT).show()
            return
        }
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }

    private fun <T> addChoices(
        parent: LinearLayout,
        values: List<T>,
        title: (T) -> String,
        selected: (T) -> Boolean,
        swatch: ((T) -> Int)? = null,
        change: (T) -> Unit,
    ) {
        // Buttons wrap rather than hiding choices behind a horizontal scroll at
        // high font scaling. Each retains its own focus and selected state.
        val two = resources.configuration.screenWidthDp >= 340 && resources.configuration.fontScale <= 1.3f
        for (line in values.chunked(if (two) 2 else 1)) {
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            line.forEachIndexed { index, value ->
                val button = button(title(value))
                button.setOnClickListener {
                    change(value)
                    refreshChoices()
                }
                row.addView(button, LinearLayout.LayoutParams(0, -2, 1f).apply {
                    if (index > 0) marginStart = dp(8)
                })
                controls += Choice(button, { selected(value) }, swatch?.invoke(value))
            }
            if (two && line.size == 1) row.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f))
            parent.addView(row, rowParams(8))
        }
    }

    private fun section(body: LinearLayout, id: Int) {
        val h = label(text(id), 16f, editorColors.label, true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) markHeading(h)
        body.addView(h, rowParams(10).apply { topMargin = dp(18) })
    }

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.P)
    private fun markHeading(view: TextView) { view.isAccessibilityHeading = true }

    private fun label(value: String, size: Float, color: Int, medium: Boolean = false) =
        TextView(this).apply {
            text = value
            textSize = size
            setTextColor(color)
            if (medium) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        }

    private fun button(value: String) = Button(this).apply {
        text = value
        isAllCaps = false
        textSize = 13f
        minHeight = dp(48)
        minimumHeight = dp(48)
        minWidth = 0
        minimumWidth = 0
        setPadding(dp(12), dp(8), dp(12), dp(8))
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    }

    private fun rounded(fill: Int, radius: Int, border: Int? = null) = GradientDrawable().apply {
        setColor(fill)
        cornerRadius = dp(radius).toFloat()
        if (border != null) setStroke(dp(1), border)
    }

    private fun rowParams(bottom: Int) = LinearLayout.LayoutParams(-1, -2).apply {
        bottomMargin = dp(bottom)
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()
    private fun text(id: Int) = L10n.str(this, id)

    private fun themeLabel(theme: WidgetTheme) = text(when (theme) {
        WidgetTheme.System -> R.string.widget_surface_system
        WidgetTheme.Light -> R.string.widget_surface_light
        WidgetTheme.Dark -> R.string.widget_surface_dark
        WidgetTheme.Amoled -> R.string.widget_surface_amoled
    })

    private fun accentLabel(accent: WidgetAccent) = text(when (accent) {
        WidgetAccent.System -> R.string.widget_accent_system
        WidgetAccent.Copper -> R.string.widget_accent_copper
        WidgetAccent.Ocean -> R.string.widget_accent_ocean
        WidgetAccent.Forest -> R.string.widget_accent_forest
        WidgetAccent.Iris -> R.string.widget_accent_iris
        WidgetAccent.Rose -> R.string.widget_accent_rose
        WidgetAccent.Slate -> R.string.widget_accent_slate
    })

    private fun styleLabel(style: WidgetStyle) = text(when (style) {
        WidgetStyle.Standard -> R.string.widget_style_standard
        WidgetStyle.Mosaic -> R.string.widget_style_mosaic
        WidgetStyle.Console -> R.string.widget_style_console
    })

    private fun shapeLabel(shape: WidgetShape) = text(when (shape) {
        WidgetShape.Signal -> R.string.widget_shape_signal
        WidgetShape.Classic -> R.string.widget_shape_classic
    })

    private companion object {
        const val KEY_SETTINGS = "widget_settings"
        const val KEY_SAMPLE_STATUS = "widget_preview_status"
    }
}
