package com.leadaxe.lxbox.vpn

/// The notification's local, non-persistent one-shot test state. The result
/// is historical display data, never a trigger for a new network request.
class NotificationPing {
    // Raw routing labels, independent of the displayed notification title.
    data class Key(val title: String, val text: String)

    data class Route(val finalTag: String, val proxyTags: Set<String>)

    sealed interface View {
        data object Checking : View
        data object Failed : View
        data class Result(val ms: Long) : View
    }

    private var next = 0L
    private var active: Long? = null
    private var display: Pair<Key, View>? = null

    @Synchronized fun begin(key: Key): Long? {
        // An invalidated test may still be returning from native code.
        if (active != null) return null
        return (++next).also {
            active = it
            display = key to View.Checking
        }
    }

    @Synchronized fun isCurrent(id: Long): Boolean =
        active == id && display?.second == View.Checking

    /// A late result must not alter a newer or invalidated notification.
    @Synchronized fun complete(id: Long, ms: Long?): Boolean {
        if (active != id) return false
        active = null
        if (display?.second != View.Checking) return false
        val key = display?.first ?: return false
        display = key to (ms?.takeIf { it >= 0 }?.let { View.Result(it) } ?: View.Failed)
        return true
    }

    /// Native transport can return late. Update the display at its own budget
    /// but hold the active ticket until actual completion, avoiding overlap.
    @Synchronized fun expire(id: Long): Boolean {
        if (!isCurrent(id)) return false
        val key = display?.first ?: return false
        display = key to View.Failed
        return true
    }

    @Synchronized fun invalidate(): Boolean {
        val hadDisplay = display != null
        display = null
        return hadDisplay
    }

    @Synchronized fun view(key: Key): View? {
        if (display?.first != key) display = null
        return display?.second
    }

    companion object {
        // Android displays at most three standard actions. Never hide an
        // existing enabled Stop/Restart/Send action for the new button.
        fun hasActionSlot(stop: Boolean, restart: Boolean, send: Boolean) =
            !(stop && restart && send)

        /// Follow only the declared final route and its live selections;
        /// never fall back to another group or iterate all endpoints.
        fun selectedProxy(finalTag: String?, selections: Map<String, String>, proxyTags: Set<String>): String? {
            var tag = finalTag ?: return null
            val visited = mutableSetOf<String>()
            while (tag.isNotEmpty() && visited.add(tag)) {
                if (tag !in selections) return tag.takeIf { it in proxyTags }
                tag = selections[tag] ?: return null
            }
            return null
        }

        // Same endpoint and timeout as the existing default manual URL test
        // (assets/wizard_template.json); never accept target extras from a tap.
        const val TEST_URL = "https://www.gstatic.com/generate_204"
        const val TIMEOUT_MS = 5000
        const val DISPLAY_TIMEOUT_MS = 10_000L
    }
}
