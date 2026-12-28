# MonetBox interface redesign

## Intent and scope
The user asked for a complete redesign of UI and its interaction logic, delegated the design decisions, and previously preferred native recognizable icons, no decorative frame, and custom expressive Material rather than a copied palette. Design for everyday VPN users with expert features reachable without turning the home page into a control panel.

## Information architecture
Four primary destinations: Home, Servers, Routes, Settings. Home owns connection state, current route, real traffic and failures, link to diagnostics. Servers owns live nodes and saved source management, search and add/refresh. Routes is a task-oriented workspace: mode, directions, user rules/presets, DNS, split tunnel, each opening the existing canonical editor; do not persist a lazy editor as an offstage tab. Settings owns appearance/Theme Studio, identity, adapters, app preferences, updates, backup and advanced maintenance. Preserve old navigation links and search aliases; make shortcuts contextual rather than duplicating primary screens. On small screens show clear selected label; full hit targets and semantics remain available. Retain the three original glyphs; Routes uses the existing alt-route glyph. Reuse Material roles and theme tokens, no ornamental border. EN/RU/zh-CN.

## UI behavior
Use stable destination IDs, one action per accepted gesture, no background taps/haptics, and selected-page focus/tickers/semantics only. Maintain previously opened page state and scroll; Back from a primary tab returns Home, nested Back returns the invoking page. Native VPN status, running versus saved config, permission/revocation/error/unknown, actual source/import state and updates must remain truthful. Confirm destructive or security-sensitive edits exactly as before; no new network traffic from UI-only previews.

## Approaches considered
Three tabs with nested advanced settings keeps the current structure but hides frequent route operations. Full embedding of the current routing editor makes editing direct but risks write-on-dispose and stale staged state. Choose a fourth Routes workspace with canonical pushed editors, maintaining their lifecycle; provide the same stable dock to Theme Studio previews. This allows incremental migration instead of rewriting backend controllers. Other existing screens should adopt progressively shared presentation primitives without changing their business behavior.

## Implementation sequence
1. Generalize the shell/dock to four destinations, preserve three-tab fixtures, add portable theme label/feedback route ID, route workspace and real editor routing, and document the shell's Back/navigation semantics. Keep old settings shortcuts searchable.
2. Recompose Home and shared state presentation, use explicit pending/current/failed/stopping states and contextual shortcuts, remove secondary actions from the main flow only if still available.
3. Unify Servers/search/source actions and Settings hierarchy; bring onboarding, route editors and diagnostics into the same shared component vocabulary.
4. Review all reachable screens/forms, empty/loading/error/confirmation states, and accessibility; actual Flutter renders at compact/standard, light/dark/dynamic/AMOLED, large fonts and motion reduction; targeted plus full unmodified CI gates before release. No claim of on-device proof without testing. No main, OTA, or new public release without authorization.
