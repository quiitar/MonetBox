package com.leadaxe.lxbox.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import com.leadaxe.lxbox.R
import com.leadaxe.lxbox.vpn.L10n
import com.leadaxe.lxbox.vpn.NativeCache
import com.leadaxe.lxbox.vpn.ProcessRole
import com.leadaxe.lxbox.vpn.QuickActionActivity
import com.leadaxe.lxbox.vpn.QuickSurfaceState
import com.leadaxe.lxbox.vpn.VpnStatus
import java.util.concurrent.atomic.AtomicBoolean

/** All provider callbacks and preferences belong exclusively to the VPN-owning :bg process. */
abstract class MonetWidgetProvider(private val compact: Boolean) : AppWidgetProvider() {
    private val kind get() = if (compact) WidgetKind.Compact else WidgetKind.Dashboard

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id ->
            if (MonetWidgets.kindOf(context, manager, id) == kind) MonetWidgets.update(context, id, kind)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle,
    ) {
        if (MonetWidgets.kindOf(context, manager, id) == kind) MonetWidgets.update(context, id, kind, newOptions)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        MonetWidgets.settingsStore(context).delete(ids)
        ids.filter { it > 0 }.forEach { MonetWidgets.cancelPending(context, it) }
    }

    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) {
        // System-owned onRestored: the platform follows this with onUpdate.
        if (MonetWidgets.settingsStore(context).restore(oldIds, newIds)) {
            oldIds.filter { it > 0 && it !in newIds }.forEach { MonetWidgets.cancelPending(context, it) }
        }
    }
}

class CompactWidgetProvider : MonetWidgetProvider(true)
class DashboardWidgetProvider : MonetWidgetProvider(false)

internal object MonetWidgets {
    private const val TAG = "MonetWidgets"
    private val scheduled = AtomicBoolean(false)
    private val handler by lazy { Handler(Looper.getMainLooper()) }

    fun settingsStore(context: Context): WidgetSettingsStore = WidgetSettingsStore(object : WidgetRecords {
        override fun read(id: Int) = NativeCache.widgetAppearanceRecord(context, id)
        override fun replace(changes: Map<Int, String?>): Boolean =
            NativeCache.replaceWidgetAppearanceRecords(context, changes)
    })

    private fun component(context: Context, kind: WidgetKind) = ComponentName(
        context, if (kind == WidgetKind.Compact) CompactWidgetProvider::class.java else DashboardWidgetProvider::class.java,
    )

    fun kindOf(context: Context, manager: AppWidgetManager, id: Int): WidgetKind? {
        if (id <= 0 || !ProcessRole.isBg) return null
        val owner = runCatching { manager.getAppWidgetInfo(id)?.provider }.getOrNull() ?: return null
        return WidgetKind.entries.firstOrNull { component(context, it) == owner }
    }

    /** Coalesce incidental state changes; run after rather than inside the VPN transition. */
    fun refresh(context: Context) {
        if (!ProcessRole.isBg || !scheduled.compareAndSet(false, true)) return
        val app = context.applicationContext
        handler.post {
            scheduled.set(false)
            runCatching {
                val manager = AppWidgetManager.getInstance(app)
                WidgetKind.entries.forEach { kind ->
                    manager.getAppWidgetIds(component(app, kind)).forEach { id -> update(app, id, kind) }
                }
            }.onFailure { Log.w(TAG, "Launcher refresh failed", it) }
        }
    }

    fun update(context: Context, id: Int, kind: WidgetKind, options: Bundle? = null): Boolean {
        if (id <= 0 || !ProcessRole.isBg) return false
        return runCatching {
            val manager = AppWidgetManager.getInstance(context)
            if (kindOf(context, manager, id) != kind) return false
            val config = settingsStore(context).load(id)
            val dimensions = hostSizes(kind, options ?: manager.getAppWidgetOptions(id))
            val status = QuickSurfaceState.status() // authoritative owner and accepted command in flight
            val portrait = views(context, kind, dimensions.portrait.width, dimensions.portrait.height, config, status, id)
            val landscape = dimensions.landscape.takeIf { it != dimensions.portrait }?.let {
                views(context, kind, it.width, it.height, config, status, id)
            }
            manager.updateAppWidget(id, if (landscape == null) portrait else RemoteViews(landscape, portrait))
            true
        }.onFailure { Log.w(TAG, "Widget $id update failed", it) }.getOrDefault(false)
    }

    fun hostSizes(kind: WidgetKind, sizes: Bundle) = WidgetHostSizes.resolve(
        kind,
        sizes.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH),
        sizes.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH),
        sizes.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT),
        sizes.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT),
    )

    fun palette(context: Context, settings: WidgetSettings): WidgetPalette {
        val dark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val wallpaper = if (settings.accent == WidgetAccent.System && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            runCatching { wallpaperColor(context) }.getOrNull()
        } else null
        return WidgetPalette.resolve(settings, dark, wallpaper)
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun wallpaperColor(context: Context) =
        context.getColor(android.R.color.system_accent1_500)

    fun statusLabel(context: Context, status: VpnStatus) = L10n.str(context, when (status) {
        VpnStatus.Stopped -> R.string.tile_status_disconnected
        VpnStatus.Starting -> R.string.tile_status_connecting
        VpnStatus.Started -> R.string.status_connected
        VpnStatus.Stopping -> R.string.tile_status_stopping
    })

    private fun actionLabel(context: Context, status: VpnStatus): String = when (WidgetAction.forStatus(status)) {
        WidgetAction.Connect -> L10n.str(context, R.string.qc_connect_label)
        WidgetAction.Disconnect -> L10n.str(context, R.string.qc_disconnect_label)
        null -> statusLabel(context, status)
    }

    /**
     * Shared rendering path for the launcher and the configuration preview.
     * id=null is explicitly a preview, with no executable PendingIntents.
     * No server data, endpoints, subscription metadata or network requests enter a widget.
     */
    fun views(
        context: Context, kind: WidgetKind, width: Int, height: Int,
        config: WidgetSettings, status: VpnStatus, id: Int? = null,
    ): RemoteViews {
        val presentation = WidgetPresentation.choose(kind, width, height, context.resources.configuration.fontScale, config.style)
        val layout = presentation.layout
        val style = presentation.style
        val views = RemoteViews(context.packageName, when (layout) {
            WidgetLayout.Compact -> R.layout.widget_monet_compact
            WidgetLayout.Controls -> R.layout.widget_monet_controls
            WidgetLayout.Bar -> when (style) {
                WidgetStyle.Standard -> R.layout.widget_monet_bar
                WidgetStyle.Mosaic -> R.layout.widget_monet_mosaic_bar
                WidgetStyle.Console -> R.layout.widget_monet_console_bar
            }
            WidgetLayout.Card -> when (style) {
                WidgetStyle.Standard -> R.layout.widget_monet_card
                WidgetStyle.Mosaic -> R.layout.widget_monet_mosaic_card
                WidgetStyle.Console -> R.layout.widget_monet_console_card
            }
        })
        val colors = palette(context, config)
        val action = WidgetAction.forStatus(status)
        val plate = when (status) {
            VpnStatus.Started -> colors.activePlate to colors.onActive
            VpnStatus.Stopped -> colors.idlePlate to colors.onIdle
            VpnStatus.Starting, VpnStatus.Stopping -> colors.pendingPlate to colors.onPending
        }
        val outline = if (status == VpnStatus.Started) null else colors.outline
        if (style == WidgetStyle.Standard) {
            views.setImageViewBitmap(R.id.widget_plate, WidgetArtwork.plate(status, config.shape, plate.first, outline))
        } else if (layout == WidgetLayout.Compact) {
            views.setImageViewBitmap(R.id.widget_plate, WidgetArtwork.styledCompact(status, config.shape, style, plate.first, colors))
        }
        views.setImageViewResource(R.id.widget_glyph, when (action) {
            WidgetAction.Connect -> R.drawable.ic_qc_play
            WidgetAction.Disconnect -> R.drawable.ic_qc_stop
            null -> R.drawable.ic_widget_pending
        })
        views.setInt(R.id.widget_glyph, "setColorFilter", plate.second)
        val statusText = statusLabel(context, status)
        val actionText = actionLabel(context, status)
        val description = if (action == null) statusText else L10n.str(
            context, R.string.widget_control_description, statusText, actionText,
        )
        views.setContentDescription(R.id.widget_control, description)
        val control = if (id == null || action == null) null else controlPending(context, id, action, false)
        views.setOnClickPendingIntent(R.id.widget_control, control)
        if (style != WidgetStyle.Standard && layout != WidgetLayout.Compact) {
            renderStyledPanels(context, views, presentation, width, height, config, status, colors, plate, statusText, actionText)
        } else if (layout != WidgetLayout.Compact) {
            views.setImageViewBitmap(
                R.id.widget_backdrop,
                WidgetArtwork.backdrop(width, height, colors),
            )
            if (layout == WidgetLayout.Bar || layout == WidgetLayout.Card) {
                val primary = if (config.showStatus) statusText else actionText
                views.setTextViewText(R.id.widget_primary, primary)
                views.setTextColor(R.id.widget_primary, colors.label)
                views.setTextViewText(R.id.widget_support, if (layout == WidgetLayout.Card) actionText else L10n.str(context, R.string.widget_vpn_label))
                views.setTextColor(R.id.widget_support, colors.support)
                // Card's action text is redundant during a transition or when status is hidden.
                views.setViewVisibility(
                    R.id.widget_support,
                    if (layout == WidgetLayout.Card && (!config.showStatus || action == null)) View.GONE else View.VISIBLE,
                )
            }
            if (layout == WidgetLayout.Card) {
                views.setTextViewText(R.id.widget_brand, L10n.str(context, R.string.app_name))
                views.setTextColor(R.id.widget_brand, colors.support)
                views.setInt(R.id.widget_brand_icon, "setColorFilter", colors.support)
            }
            if (layout == WidgetLayout.Card || layout == WidgetLayout.Controls) {
                views.setInt(R.id.widget_edit_icon, "setColorFilter", colors.support)
            }
        }
        if (layout != WidgetLayout.Compact) {
            views.setContentDescription(R.id.widget_edit, L10n.str(context, R.string.widget_customize))
            views.setOnClickPendingIntent(R.id.widget_edit, if (id == null) null else configPending(context, id, false))
        }
        return views
    }

    private fun renderStyledPanels(
        context: Context, views: RemoteViews, presentation: WidgetPresentation,
        width: Int, height: Int, config: WidgetSettings, status: VpnStatus, colors: WidgetPalette,
        plate: Pair<Int, Int>, statusText: String, actionText: String,
    ) {
        val card = presentation.layout == WidgetLayout.Card
        val mosaic = presentation.style == WidgetStyle.Mosaic
        val actionWidth: Int
        val actionHeight: Int
        if (mosaic) {
            actionWidth = width - 54
            actionHeight = if (card) 56 else height
            views.setImageViewBitmap(R.id.widget_edit_plate, WidgetArtwork.styledSurface(48, actionHeight, colors, 21f))
            if (card) views.setImageViewBitmap(R.id.widget_backdrop, WidgetArtwork.styledSurface(width, height - 62, colors))
        } else {
            actionWidth = if (card) width - 16 else width - 56
            actionHeight = if (card) 56 else height - 8
            views.setImageViewBitmap(R.id.widget_backdrop, WidgetArtwork.styledSurface(width, height, colors))
        }
        views.setImageViewBitmap(R.id.widget_plate, WidgetArtwork.styledAction(
            actionWidth, actionHeight, status, config.shape, presentation.style, plate.first, plate.second, colors,
        ))
        views.setInt(R.id.widget_edit_icon, "setColorFilter", colors.support)
        if (card) {
            // If status is hidden, the upper pane remains a simple label;
            // the command below still reflects the current native state.
            val primary = if (config.showStatus) statusText else L10n.str(context, R.string.widget_vpn_label)
            views.setTextViewText(R.id.widget_primary, primary)
            views.setTextColor(R.id.widget_primary, colors.label)
            views.setTextViewText(R.id.widget_action, actionText)
            views.setTextColor(R.id.widget_action, plate.second)
            views.setTextViewText(R.id.widget_brand, L10n.str(context, R.string.app_name))
            views.setTextColor(R.id.widget_brand, colors.support)
            views.setInt(R.id.widget_brand_icon, "setColorFilter", colors.support)
        } else {
            views.setTextViewText(R.id.widget_primary, if (config.showStatus) statusText else actionText)
            views.setTextColor(R.id.widget_primary, plate.second)
        }
    }

    private fun actionIntent(context: Context, id: Int, action: WidgetAction): Intent =
        QuickActionActivity.intent(context, when (action) {
            WidgetAction.Connect -> QuickActionActivity.ACTION_CONNECT
            WidgetAction.Disconnect -> QuickActionActivity.ACTION_DISCONNECT
        }).apply {
            // Different actions must not update one another's PendingIntent extras.
            data = Uri.parse("monetbox-widget://control/$id/${action.name}")
        }

    private fun controlPending(context: Context, id: Int, action: WidgetAction, existing: Boolean): PendingIntent? =
        PendingIntent.getActivity(
            context, id, actionIntent(context, id, action),
            PendingIntent.FLAG_IMMUTABLE or if (existing) PendingIntent.FLAG_NO_CREATE else PendingIntent.FLAG_UPDATE_CURRENT,
        )

    private fun configPending(context: Context, id: Int, existing: Boolean): PendingIntent? =
        PendingIntent.getActivity(
            context, id, Intent(context, WidgetConfigureActivity::class.java).apply {
                data = Uri.parse("monetbox-widget://appearance/$id")
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            },
            PendingIntent.FLAG_IMMUTABLE or if (existing) PendingIntent.FLAG_NO_CREATE else PendingIntent.FLAG_UPDATE_CURRENT,
        )

    fun cancelPending(context: Context, id: Int) {
        WidgetAction.entries.forEach { action -> controlPending(context, id, action, true)?.cancel() }
        configPending(context, id, true)?.cancel()
    }
}
