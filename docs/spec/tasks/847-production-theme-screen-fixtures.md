# 847 — Verify approved screens under the production theme

| Field | Value |
|-------|-------|
| Status | Done |
| End date | 2027-01-01 |
| Start date | 2027-01-01 |
| Base | `6bdafdfd5ca106a96d214c65a10ebe4b63ee5186` |

## Problem

Atlas, Control panel and Form change the shared typography, component dimensions and expressive tokens in the production `ThemeController.standardThemeFor` projection. Several screen-specific visual/interaction fixtures paint the stock Material theme and attach only a `ClientDesign` marker. Their assertions and optional PNG captures therefore do not cover the same combination shown to a real user.

## Diagnosis and plan

- The production theme path in `app/lib/main.dart` calls `projectClientDesign(theme, homeDesign)`; five screen harnesses call `theme.copyWith(extensions: [...theme.extensions.values, ClientDesign(design)])` instead.
- Keep all existing tests, data and assertions, including legacy Default/Signal. Project the same exact base with `projectClientDesign` in the five harnesses (Home interaction, Home capture, Servers, Routes, Settings). Legacy projections do not change the base beyond attaching the same design extension.
- Add extra Home and Servers full-screen cases using `ExpressiveHomeTabs` with actual four-destination dock, the real selected page and inert other tabs. Keep existing body-only cases and capture names; label extra captures `-full`. All snapshots and native IO remain synthetic.
- Add a targeted counter readability case using the real `TrafficBar`, the production projection, real bundled font, 366dp (334dp after the Home horizontal gutters), 137.5% font scale, and a synthetic 1000 GiB accumulated download. At this width Atlas and Forma can still choose two tiles even though their actual value text (tabular figures, larger projected headline) no longer fits. Assert that an entire number is not split, rather than assuming Flutter reports a RenderFlex exception.
- Execute the impacted test files, retaining the original viewport and locale/text scale matrices; identify any actual projection-induced visual failure. Compare with the untouched base fixture to separate an actual regression from an overly rigid test. Only then make a scoped, regression-tested production fix if necessary.
- Make any newly captured evidence identify itself as Flutter widgets rendered with synthetic session/subscription state under the production projection, not a physical phone screenshot.

### Confirmed counter failure

Targeted RED run on Flutter 3.47.1 with the production projection and real bundled Onest:

- Atlas: formatted `1000.00 GB` needs 159.447 dp for the longest unbroken text; the two-column value is allocated 143 dp (FAIL).
- Forma: the same number needs 153.476 dp, but is allocated 129 dp (FAIL).
- Control panel: its existing compact stacked layout remains readable (PASS). Compact short values stay paired in Atlas and Forma before introducing this larger snapshot.
- After the first fit-based correction, a real Forma speed test at 366dp / 137.5% reproduced layout alternation when the samples crossed the 1 MiB/s format boundary: `[false, true, true, false, true, false]` (stacked flags, FAIL). Reserve space for the actual formatter’s longest ordinary one-decimal speed (`formatSpeed(1024 * 1024 * 1024 - 1)`) in speed mode, also checking current values. This deliberately does not reserve the maximum representable integer or reduce scale; the normal readable 400dp / 100% grid remains a control.

## Solution

Retain the existing layout threshold and full type scale. In the alternate-design traffic readout, compute the value style once and use the exact candidate tile inner width to check the actual formatted value with the existing shared label-fit measurement. If either number no longer fits, use the existing stacked metrics layout, instead of breaking digits in a too-small tile. In speed mode also fit the ordinary maximum rounded speed immediately below the next unit to prevent repeated reflow across live formatter boundaries. Default and Signal still use their original readout. No format, action or storage changes.

## Risk boundaries

Test code first. No changes to networking, routing, adapters, storage, app identity, update/release channels or permission behavior. Keep the approved Default and Signal appearance and behavior unchanged. No outward publication.

## Verification

- All five affected test files remain green under the production projection, with their original accessibility and interaction checks.
- Projected traffic counter numbers have enough horizontal space at the compact two-column threshold; no text-scale reduction, value modification, or action changes. Check whether live speed samples around 1 MiB/s are stable across the natural formatting boundary (999.0, 1000.0, 1024.0 KB/s, 1.0 MB/s) and compare against an ordinary 400dp / 100% layout.
- All four dock targets remain reachable in the added full-screen cases, while the existing Home action and Servers list controls remain reachable. Explicitly scroll to the Home action caption and tap its visual center at 840×360 dp / 170% with the real dock present; assert one accepted disconnect callback rather than relying on widget size alone. Optional capture paths remain functional. Capture evidence and actual device validation are separate.


### Results

- Targeted counter RED: 1 passed, 2 failed; GREEN: 3 passed. The assertions use the actual render paragraph’s intrinsic width and selection boxes for the numeric text, not just overflow exceptions. Short counters retain their existing two-column layout.
- Six affected test files passed 80 tests before the additional speed/landscape interaction checks. Targeted real speed layout and landscape CTA tests then passed 2/2; final Home/traffic adjacent run passed 49 tests. The remaining three per-screen suites were unchanged by that last Home-only correction. The root integration will run the final combined analyzer/full CI.
- Optional real-theme capture run passed 4/4; 93 source-rendered frames with a full four-destination dock, with 3 extra landscape action frames from the final Home run demonstrating the caption above the dock and one accepted disconnect. All data is synthetic and native channels are mocked. These are not physical Android screenshots. The visible crop at the short landscape viewport is scrollable; the actual caption is reached and tapped. Independent peer review did not identify a P1/P2 issue and flagged the speed geometry risk, which was subsequently reproduced and fixed.
- No UI text, storage, network behavior, permissions, package, signing or release logic changed. No push or physical-device result.

## Follow-up

Landscape Home deliberately still uses its existing centered max-width composition and scroll. A separate two-column landscape design could use its horizontal area more efficiently, but this task verifies actual CTA reachability without replacing the approved layouts.
