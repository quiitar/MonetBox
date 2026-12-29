package com.leadaxe.lxbox.vpn

/**
 * Main-thread state for a single interactive VPN start. Consent history stays
 * visible until the next accepted start, even after its dialog has closed.
 */
internal class VpnStartConsentState<T : Any> {
    private var request: T? = null
    private var requestedConsent = false
    private var dialogOpen = false

    val phase: String
        @Synchronized get() = when {
            dialogOpen -> "open"
            requestedConsent -> "closed"
            else -> "none"
        }

    @Synchronized fun begin(owner: T): Boolean {
        if (request != null) return false
        request = owner
        requestedConsent = false
        dialogOpen = false
        return true
    }

    @Synchronized fun showDialog(owner: T) {
        if (request !== owner) return
        requestedConsent = true
        dialogOpen = true
    }

    @Synchronized fun closeDialog(owner: T) {
        if (request === owner) dialogOpen = false
    }

    /** Only the owning request may finish; late callbacks cannot reset another start. */
    @Synchronized fun finish(owner: T): Boolean {
        if (request !== owner) return false
        request = null
        dialogOpen = false
        return true
    }
    @Synchronized fun owns(owner: T): Boolean = request === owner

    @Synchronized fun cancel(): T? {
        val old = request
        request = null
        dialogOpen = false
        return old
    }
}
