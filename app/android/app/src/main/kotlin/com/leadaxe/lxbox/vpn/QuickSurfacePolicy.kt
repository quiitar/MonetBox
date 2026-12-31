package com.leadaxe.lxbox.vpn

internal enum class QuickTileAction { Connect, Stop }

/** A cold launcher may read the owner snapshot without loading the VPN service class. */
internal class QuickSurfaceReader(fallback: () -> VpnStatus) {
    @Volatile private var reader = fallback

    fun bindOwner(owner: () -> VpnStatus) { reader = owner }
    fun status() = reader()
}

internal object QuickSurfaceState {
    private val reader = QuickSurfaceReader { TunnelState.status }
    fun bindOwner(owner: () -> VpnStatus) = reader.bindOwner(owner)
    fun status() = reader.status()
}

/** Presentation only: an accepted service request is pending, never a connected tunnel. */
internal object QuickSurfacePolicy {
    fun status(status: VpnStatus, pending: Boolean, cancelled: Boolean): VpnStatus = when {
        status != VpnStatus.Stopped -> status
        pending && cancelled -> VpnStatus.Stopping
        pending -> VpnStatus.Starting
        else -> VpnStatus.Stopped
    }

    fun tileActive(status: VpnStatus) = status == VpnStatus.Started

    fun tileAction(status: VpnStatus): QuickTileAction? = when (status) {
        VpnStatus.Stopped -> QuickTileAction.Connect
        VpnStatus.Starting, VpnStatus.Started -> QuickTileAction.Stop
        VpnStatus.Stopping -> null
    }

    fun tileDescription(appLabel: String, statusLabel: String) = "$appLabel · $statusLabel"

    fun tileLabel(appLabel: String, statusLabel: String, supportsSubtitle: Boolean) =
        if (supportsSubtitle) appLabel else "$statusLabel · $appLabel"
}
