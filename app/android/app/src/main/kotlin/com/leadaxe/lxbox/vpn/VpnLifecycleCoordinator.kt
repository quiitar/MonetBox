package com.leadaxe.lxbox.vpn

import java.util.UUID
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.withTimeoutOrNull

internal class VpnStartIntentGate(private val owner: String = UUID.randomUUID().toString()) {
    private var generation = 0L
    @Synchronized fun begin(): String = "$owner:${++generation}"
    @Synchronized fun cancel(token: String? = null) {
        if (token == null || token == "$owner:$generation") generation++
    }
    @Synchronized fun launch(token: String?, action: () -> Boolean): Boolean {
        if (token != null && token != "$owner:$generation") return false
        generation++
        return action()
    }
}

internal suspend fun awaitPreviousTeardown(job: Job?, timeoutMs: Long): Boolean =
    job == null || withTimeoutOrNull(timeoutMs) { job.join(); true } == true

internal class StopCompletion {
    private var pending: CompletableDeferred<Unit>? = null
    @Synchronized fun waitForStop(): CompletableDeferred<Unit> =
        pending ?: CompletableDeferred<Unit>().also { pending = it }
    fun complete() {
        val old = synchronized(this) { pending.also { pending = null } }
        old?.complete(Unit)
    }
}

internal class TunnelStatusDelivery {
    private var last: TunnelState.Wire? = null
    private var detailsDelivered = false
    fun reset() { last = null; detailsDelivered = false }
    fun shouldDeliver(w: TunnelState.Wire, hasDetails: Boolean): Boolean {
        val old = last
        if (old != null) {
            when (compareMirrorOrder(w, old.epoch, old.seq)) {
                MirrorOrder.OLDER -> return false
                MirrorOrder.EQUAL -> {
                    if (!hasDetails || detailsDelivered) return false
                    detailsDelivered = true
                    return true
                }
                MirrorOrder.NEWER -> Unit
            }
        }
        last = w
        detailsDelivered = hasDetails
        return old == null || hasDetails || w.epoch != old.epoch ||
            w.snapshot.status != old.snapshot.status || w.snapshot.revoked != old.snapshot.revoked
    }
}
