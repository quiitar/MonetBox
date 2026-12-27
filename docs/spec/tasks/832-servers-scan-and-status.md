# 832 — Servers: scan, search, measure, retry

The beta separates source management from live routes, but refresh is shown even without a subscription, large text squeezes the most important state into the actions gutter, and only the Home picker can search route names. An automatic route’s displayed group fallback can also be mislabeled as a current-direction measurement.

- Offer refresh only when a subscription exists. Use the same add sheet from the empty card and toolbar. Announce real pending and error messages and keep the empty state focused on the next available action.
- Label quota to assistive technology and indicate exhausted quota without inventing freshness. Keep status across the full width when 48 dp actions would squeeze it. A failed refresh names its retry action.
- Put optional search and latency actions beside the Nodes heading. Search the visible name, automatic label, and displayed winner without changing route membership or ordering. Clearing the query restores the list. Preserve the existing connection-tool path and lazy list; use the existing latency cancellation action.
- Use the actual ping source when marking a delay approximate. Keep the active-route accent, simplify the selection mark, and don't reserve space for a hidden indicator.

No subscription fetching, payload logic, routing policy, core channels or install/release changes. Regressions cover route search and selection, fallback latency provenance, manual-route refresh gating, narrow failed-refresh action, accessibility announcements, and reduced-motion behavior.
