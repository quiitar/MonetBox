# 846 — Readable settings editors and discoverable Appearance controls

| Field | Value |
|-------|-------|
| Status | Done (scoped verification) |
| End date | 2027-01-01 |
| Start date | 2027-01-01 |
| Related specs | 836 (personalized color palettes) |

## Problem and diagnosis
`GeneralTab` displays two numeric settings in ListTiles with a fixed-width field and reset in the trailing area. At 320 dp and enlarged type this consumes most of the text column. Flutter measures 28 dp of common content padding plus 8 dp of input gaps, leaving 36 dp in the 72 dp field and 20 dp in the 56 dp field. The default Node budget `1000` needs 64.11 dp at 170% and 75.46 dp at 200%; Ping `10` needs 27.95/32.90 dp. Even a five-digit saved budget needs 44.43 dp at stock text size. The Russian warning is squeezed beside those controls. Existing compact settings tests exercise the layout toggles but not these editors. The hub's Appearance search aliases omit exact localized control titles and palette names, so searching for a visible control such as Allow rotation yields no Appearance destination.

## Plan and acceptance criteria
1. Add widget regressions first using the real shared theme, Onest and Russian locale: 320 dp at 170–200%, LTR/RTL. Require the complete numeric value to fit in the editor, full meaningful label/warning words readable, reset accessible, keyboard draft and callbacks preserved through responsive layout. Keep the existing inline arrangement at wide normal-scale sizes.
2. Adapt only the two numeric tiles' presentation using actual layout constraints and scaled typography; on cramped rows move the input/reset below the labels. Do not change numeric interpretation, defaults, min/max, persistence, actions or any VPN behavior. Preserve an in-progress edit when size changes. Test the real widgets before/after.
3. Extend the existing hub's en/ru/zh regression to search each visible localized Appearance control and palette choice, including the legacy aliases. Add only already-existing localized terms; retain the exact Appearance route and existing result behavior. No new settings or routes.
4. Execute the targeted Flutter tests and analyzer; CI/full-suite and emulated/physical APK checks belong to the orchestrator. No network/core/config/OTA changes; no local APK build or remote publication.

## Solution
The editors share a presentation-only `LayoutBuilder`: measure the committed number with the actual scaled input style, measure the longest unbroken localized label or warning, and retain the leading icon/inline editor on sufficiently wide rows. When space cannot fit them, show the full label and explanatory text above a full-width editor and 48 dp reset target. The field key, controller, focus node, commit and reset handlers retain their existing owners across reflow. The Appearance index includes the existing localized brightness choices, palette names, rotation/layout controls and language endonyms without replacing the existing route or older aliases.

## Verification
- RED: 15 existing passing, 14 failing regressions. The three locales each lacked 16 exact labels; all compact number fixtures reproduced their clipped numeric viewport. The two Enter tests also exposed the separate pre-existing duplicate submission described below.
- Intermediate: 20 passed, 9 failed only on the compact reset control's 40 dp rendered extent; all 18 settings shell cases and both wide inline/active resize cases passed.
- Final GREEN: `flutter test --no-pub --concurrency=1 -r expanded test/screens/expressive/compact_settings_editors_test.dart test/screens/expressive/settings_shell_test.dart` exit 0, 29/29 passing, on Flutter 3.47.1 / Dart 3.13.1 with the unchanged locked dependencies. This includes 320 dp at 170–200%, LTR/RTL, a longer saved number, 48 dp reset, full word geometry, wide inline placement, focus/draft preservation through width change and search in all three localized dictionaries (including prior aliases).
- No physical Android/emulator, full application suite, APK or OTA test claims; integrated analyzer, strict localization and full CI remain the orchestrator's verification gates.

## Follow-up
On base and intermediate Flutter, Enter plus focus-loss can call the same commit twice before the parent rebuilds; that pre-existing behavior is intentionally unchanged in this presentation-only task. Regression checks forbid a new submission on resize and extra/wrong submission or reset.
