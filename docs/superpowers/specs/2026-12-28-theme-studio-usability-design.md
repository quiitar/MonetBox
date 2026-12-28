# Theme Studio: make the power approachable

MonetBox users should be able to customize the appearance quickly without needing Material token vocabulary, then discover advanced controls without losing the depth of the existing studio.

## Approaches
- Wizard-first: welcoming but forces steps and obscures direct access for returning users.
- Existing long inspector plus styling tweaks: cheaper, doesn't solve navigation, discovery or the Save/Apply mental model.
- **Progressive studio (chosen):** library as a clear entry point, short category navigation, always-accessible preview, plain-language common controls with advanced capabilities preserved. A single primary action for each phase clarifies what happens to the theme.

## Scope
1. Current theme status and Customize action; exact active ref only, otherwise safe copy. Import is discoverable; saved items expose Edit/Apply and truthful status. Cached/recovery states stay visible.
2. Compact editor keeps category and preview reachable after deep scroll. Starts from current light/dark/AMOLED mode; preview never changes active appearance; labels say which variant is edited. One obvious Save or Apply action, separate writes, safe Back behavior, one undo per gesture, wallpaper has clear visibility.
3. Visual accent swatches with named choices, current color, retained exact HEX and contrast validation. No silent palette role changes.
4. Sound/vibration browser starts with global search, explicit scope, accessible audition controls nearby; preserve advanced options. Device settings and applied-revision approval are distinct. Draft and preview remain silent unless explicitly auditioned.
5. Community browsing requires explicit requests, retains pinned list and review context; importing a theme never applies it.
6. English/Russian/Simplified Chinese, 320dp / 1.7×, keyboard, reduced motion and semantic state; test real user journeys, not merely widget presence.

## Non-goals
No profile schema/codec rewrite, no storage/lease weakening, no VPN engine, HWID, adapter/payload, OTA security changes, unsanctioned network calls or automatic permission. Preserve immutable revisions, explicit save/apply, exact revision-bound feedback consent, user settings and read-only previews. Scope source changes to studio UI and tests; stable 2.27.4 only after tests and secure signed publication.
