# MonetBox Signal Implementation Plan

> For workers: use test-driven-development. Work through reversible blockers yourself. Test the change through the user's entry point and report anything unverified.

Goal: deliver the approved Signal option and simpler Appearance, preserving existing defaults and publishing a signed beta.
Architecture: two independent work packets: render Signal via an opt-in boolean on the shared existing hero/dashboard; remove Studio UI without destroying profile storage. Integrator adds per-workspace preference and connects it to Appearance and Home, then validates release.
Tech: Flutter/Dart, existing Material 3 palette/motion/gesture system, existing SettingsStorage, GitHub CI.
Spec: docs/superpowers/specs/2026-12-28-monetbox-signal-design.md

- [ ] A: Write failing widget/geometry tests in test/screens/expressive; add `signal: bool=false` option to `VpnDashboardView` and `ExpressiveVpnButton`; preserve core and legacy tree/semantics; verify both options, narrow layout, all states and lifecycle/reduced motion. Render actual screenshots.
- [ ] B: Write failing settings navigation tests; remove `settings-studio` and `open-theme-studio` product entry points, search and notes. Suspend Studio theme application safely without deleting saved data; preserve factory/runtime APIs if internal tests need them. Update affected tests to assert current product behavior; run targeted suite.
- [ ] C: Test unknown/missing preference -> default, set Signal persists/reloads, workspace change/rollback, toggle reactivity; extend existing appearance preference path and AppearanceTab; use dashboard `signal: ...`; add localization and search terms. Verify no reconnect or theme-mode changes.
- [ ] D: Integrate sibling changes from audited diffs; verify default screenshots/Signal actual app states, dock unchanged, strict localization/policy/contracts and analyzer; reviewed tests, exact RC2 notes in EN/RU/zh-CN, source audit, run CI beta release. Confirm signed APK and OTA feed before reporting.

Review focus: connected->stopping while pointer down; stale workspace preference writes; reduced motion+background; 320dp / RTL / 170% text; previously active Studio theme with saved data; no accessible Studio from search/appearance; current route/unknown-delay/empty onboarding; no changes to stable.
