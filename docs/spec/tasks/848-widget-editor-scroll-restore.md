# 848 — Widget editor remembers its scroll position

## Problem

The native WidgetConfigureActivity is recreated for Android configuration changes. It saves the draft settings and sample VPN state, but its programmatically created ScrollView has no stable View ID. The Android view hierarchy does not save that scroll position, so a user editing accent, shape or status on a narrow/large-text screen loses their place when the Activity is recreated.

## Scope

- Give the editor's scroll container a stable resource ID, allowing native view state save/restore before the hierarchy lays out its replacement.
- Keep existing per-widget draft, sample state, layout, appearance, Apply/Cancel and launcher rendering unchanged.
- Allow Android to clamp an old position to the new scrollable bounds when the geometry changes; do not jump beyond content.
- Do not change widget command behavior, VPN/network/core, persistence or permissions.

## Verification

- Reproduce on the real Android framework ScrollView in the production editor view tree under an isolated framework test: scroll a compact large-text editor, recreate and check the new ScrollView retains the saved in-range position; draft and sample state remain intact, and no widget settings are persisted.
- Use the existing widget JVM regression tests as adjacent coverage. If a framework test cannot run, report that limitation and do not claim a tested fix.

### Device reproduction

1. Place a Station widget and open its appearance editor; use large system text and a compact window so the editor scrolls.
2. Scroll into Accent/Shape, change one setting without tapping Apply, then recreate the editor (for example via rotation or a configuration change). The draft and scroll position should survive. When the viewport changes, Android should clamp the saved pixel position to the new scrollable bounds; this is not a semantic anchor to a particular row.
3. Cancel and reopen: no un-applied setting should have been written. Repeat by tapping Apply to confirm the existing save behavior.

### Framework test evidence

A standalone Robolectric 4.15.1 fixture using API 28 executed the exact production Activity and WidgetDesign/VpnStatus Kotlin classes. The fixture used real Android framework Activity save/restore and ScrollView layout in a 320×640dp / 170% text editor. It replaced only launcher registration, preview rendering, localized resource lookup and the storage boundary with controlled fixture data. The existing per-widget draft and preview status were captured in the real Bundle; recreation changed scrollY 410 → 0 before the fix and retained 410 after it. No storage write occurred. Existing WidgetDesignTest and WidgetAffordanceTest passed 24/24 via scoped Kotlin/JUnit. This is not a physical-device or full APK verification.

The expanded fixture also saved a scrolled-to-end 320×400dp editor, recreated a 640×900dp editor and checked that a positive smaller scroll range clamps the old saved position instead of resetting to zero. The same two tests failed on the exact starting commit (expected 410 and 1298, actual 0) and passed 2/2 on the task revision.
