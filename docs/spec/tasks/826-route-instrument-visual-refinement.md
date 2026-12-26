# 826 — Route instrument visual refinement

| Field | Value |
|-------|-------|
| Status | Verified visual checkpoint |
| Functional reference | dc7c3e9547b00e741fc5dbf9c1c2eb4a8ccf46f3 (825) |

## Problem
The operator rejected the first rendered UI as generic AI-generated design, despite the functional and accessibility regressions being addressed. Rework the visual character rather than replacing the proven navigation, controllers, payload or OTA flows. Preserve the requested native Android M3 Expressive vocabulary, Dynamic Color and true AMOLED black.

## Design — Route Instrument
The real L×Box launcher is an orange routing cross with three connected nodes. The visual identity is a trustworthy network control, not a marketing dashboard. A single expressive, eight-lobed smoothed VPN control is the signature; the rest of the interface is familiar, quieter and legible. Use color for actual actions/state, not repetitive badges.
- Fallback scheme deliberately starts from the launcher orange, using a restrained Material tonal palette; Android system palettes retain priority. No purple/gray stock palette, fake charts, glowing effects, gradients or invented metrics. AMOLED remains exactly black.
- One Cyrillic-complete, legible sans family (Onest, OFL), the native M3 type scale and planned weights; strong title/connection state, medium row labels, normal secondary information. Real tabular numbers.
- Pill top bars align to common side gutters and action groups, navigation only has one selected pill on a native tonal surface. Keep controls accessible; header behavior from 825 stays intact.
- Home: stable hero/control + status/timer composition. Actual route anchored near the lower thumb zone, two balanced traffic values only while connected, no duplicated status or false disconnected route. Layout reflows and scrolls at large text; no clipped labels.
- Servers: compact hierarchy for feed name/switch, adapter and update status, two meaningful quota/time sections and discoverable refresh/menu. Auto-select gets the meaningful selected highlight; ordinary nodes have a stable trailing latency column, not an array of colored medallions. If subscription start time is unknown, remaining-time text must not claim a precise lifetime percentage.
- Settings: keep 3 islands (appearance/profile/adapters; split tunnel/routing; advanced). Add real values only when reliably known, use quiet row labels/icons and a compact unboxed release footer with the actual installed version and clear updates action without duplicating cards. Device profile emphasizes exact copyable ID and meaningful fields; no decorative duplicate fingerprint heading.
- Existing shared motion, haptics, OTA verification, deep links, reduced motion and error/recovery semantics persist. Use one expressive signature, not ambient decorative motion.

## Refinement after actual preview feedback
The operator said the new visual direction was better but still missing something. Six independent critiques suggested a launcher-derived routing-cross motif, which was implemented and visually tested. The operator rejected that identity experiment because the application will be renamed. Remove brand-specific artwork and the footer wordmark, keep the neutral state/action icon language, physical motion, layout and installed build/version OTA action. Keep the existing app name supplied by the central brand constant so renaming does not require redesign. No fabricated network topology or ambient motion.

## Acceptance
Six independent critiques, early honest widget renders of light/dark/AMOLED and all tabs with real typography before another expensive full run. Verify 320 dp/1.7×, system reduced motion, route selection and import/updates/profile flows; verify localization and analyzer; rerun the full suite, classifying any unchanged baseline failure without changing protected code. Local commit only, no push/PR. The first design's functional checkpoint is preserved.

## Verification result

- Flutter 3.47.1 / Dart 3.13.1: final logo-free analyzer zero issues (9.1s), 113 targeted passed, 3 intentionally skipped, exit 0.
- Actual widget screenshot fixture normal 400 dp and 320 dp/1.7×: 2/2 passed; ordinary route and hero positions unchanged across VPN states; nested Back, whole-word labels, horizontal exact HWID, equal copy/import controls, reduced motion and Stats narrow overflow regression verified. An actual mock-state sequence of the hero was rendered as a GIF, not generated visual art.
- Strict localization RU/ZH 3,376 keys each, no missing/orphan/arity errors; zero hardcoded literal sites.
- Complete CI-equivalent Flutter run of all 890 files: 11,648 passed, 62 skipped, 1 failed (475.962s). The only failure is the existing debug record-fields API rejecting `payload_id`; it was reproduced at untouched base 04e56e5. No UI/OTA regressions, previous AI-chat timeout did not recur.
- Diff against 825 contains no service/controller/model/Android/dependency-lock changes. No push or PR. Physical Android rendering/install was not performed.
- Operator requested a separate follow-up motion and dock refinement, captured independently without changing this verification checkpoint.
