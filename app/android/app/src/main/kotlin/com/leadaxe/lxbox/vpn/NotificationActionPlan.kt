package com.leadaxe.lxbox.vpn

/** One render's action eligibility. Ping never displaces a previously available action. */
internal data class NotificationActionPlan(
    val stop: Boolean,
    val restart: Boolean,
    val send: Boolean,
    val ping: Boolean,
) {
    companion object {
        fun resolve(
            stop: Boolean,
            restart: Boolean,
            sendEnabled: Boolean,
            sendAvailable: Boolean,
            pingRequested: Boolean,
            pingPermitted: Boolean,
        ): NotificationActionPlan {
            val send = sendEnabled && sendAvailable
            val ping = pingRequested && pingPermitted &&
                NotificationPing.hasActionSlot(stop, restart, send)
            return NotificationActionPlan(stop, restart, send, ping)
        }
    }
}
