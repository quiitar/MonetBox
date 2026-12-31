package com.leadaxe.lxbox.vpn

import android.content.ComponentName
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log
import androidx.annotation.RequiresApi
import com.leadaxe.lxbox.R

class LxBoxTileService : TileService() {

    companion object {
        private const val TAG = "LxBoxTileService"

        /// Weak-ref на текущий bound TileService — выставляется в
        /// onStartListening, сбрасывается в onStopListening. Нужно чтобы
        /// `refreshTile` мог напрямую вызвать `renderTile()` на живом
        /// инстансе, не полагаясь на `requestListeningState` (система
        /// которая «уже слушает» молчит и не передёргивает render).
        @Volatile
        private var instanceRef: java.lang.ref.WeakReference<LxBoxTileService>? = null

        private val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())

        /// Перерисовывает плитку. Сначала пытается напрямую через bound
        /// instance — это работает всегда когда шторка открыта/тайл виден.
        /// Дополнительно дёргает `requestListeningState` чтобы поднять
        /// instance если он ещё не bound.
        ///
        /// On Android 7–10 refresh a bound tile without asking SystemUI to
        /// wake an unbound tile (the existing best-effort compatibility policy).
        fun refreshTile(ctx: android.content.Context) {
            try {
                instanceRef?.get()?.let { svc ->
                    mainHandler.post { runCatching { svc.renderTile() } }
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    requestListeningState(
                        ctx,
                        ComponentName(ctx, LxBoxTileService::class.java),
                    )
                }
            } catch (e: Throwable) {
                // Throwable, не Exception — ловим и Error (NoClassDefFoundError,
                // VerifyError на проблемных OEM/Android-версиях).
                Log.w(TAG, "refreshTile failed: ${e.message}")
            }
        }
    }

    // §747 G — пока система привязана к плитке (шторка открыта и ещё
    // полминуты после), процесс `:bg` не завершается сам: иначе SystemUI
    // тут же поднял бы его заново ради привязки.
    override fun onCreate() {
        super.onCreate()
        BgLifecycle.hold()
    }

    override fun onDestroy() {
        if (instanceRef?.get() === this) instanceRef = null
        BgLifecycle.release(applicationContext)
        super.onDestroy()
    }

    override fun onStartListening() {
        super.onStartListening()
        instanceRef = java.lang.ref.WeakReference(this)
        renderTile()
    }

    override fun onStopListening() {
        super.onStopListening()
        // Если текущий ref указывает на нас — обнуляем.
        if (instanceRef?.get() === this) instanceRef = null
    }

    override fun onClick() {
        super.onClick()
        val cur = QuickSurfaceState.status()
        Log.d(TAG, "onClick — surfaceStatus=${cur.name}")
        try {
            when (QuickSurfacePolicy.tileAction(cur)) {
                QuickTileAction.Connect -> connectOrPromptConsent()
                QuickTileAction.Stop -> BoxVpnService.stop(applicationContext)
                null -> Unit
            }
        } catch (_: Exception) {
            Log.w(TAG, "Quick Settings action failed")
        } finally {
            // A denied consent or a failed start must never show Connected.
            renderTile()
        }
    }

    private fun connectOrPromptConsent() {
        // §192 — proxy-режим без TUN: prepare не нужен (и зря рвёт чужой VPN).
        val needConsent = BootReceiver.hasTun(applicationContext) &&
            VpnService.prepare(applicationContext) != null
        if (!needConsent) {
            BoxVpnService.start(applicationContext)
            return
        }
        val intent = QuickActionActivity.intent(applicationContext, QuickActionActivity.ACTION_CONNECT)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            // API 34+ — обновлённый API с PendingIntent для более жёсткого
            // background-launch контроля.
            val pi = android.app.PendingIntent.getActivity(
                applicationContext,
                0,
                intent,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or
                    android.app.PendingIntent.FLAG_IMMUTABLE,
            )
            startActivityAndCollapse(pi)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }

    private fun renderTile() {
        val tile = qsTile ?: return
        val status = QuickSurfaceState.status()
        val subtitle = L10n.str(this, when (status) {
            VpnStatus.Started -> R.string.status_connected
            VpnStatus.Starting -> R.string.tile_status_connecting
            VpnStatus.Stopping -> R.string.tile_status_stopping
            VpnStatus.Stopped -> R.string.tile_status_disconnected
        })
        val appLabel = L10n.str(this, R.string.app_name)
        val supportsSubtitle = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
        tile.state = if (QuickSurfacePolicy.tileActive(status)) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = QuickSurfacePolicy.tileLabel(appLabel, subtitle, supportsSubtitle)
        tile.contentDescription = QuickSurfacePolicy.tileDescription(appLabel, subtitle)
        // Tile.setSubtitle needs Android 10; the label carries status on older versions.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) applySubtitle(tile, subtitle)
        try {
            tile.icon = Icon.createWithResource(this, R.drawable.ic_lxbox_tile)
        } catch (_: Exception) {
            // Если по каким-то причинам ресурс не нашёлся, оставляем системный
            // дефолт — не критично.
        }
        tile.updateTile()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun applySubtitle(tile: Tile, text: String) {
        tile.subtitle = text
    }
}
