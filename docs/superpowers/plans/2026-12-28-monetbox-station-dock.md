# MonetBox Station dock implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: use superpowers:executing-plans or superpowers:subagent-driven-development task-by-task.

**Goal:** Replace floating travelling capsule with local Station shape.
**Architecture:** Keep ExpressiveHomeTabs and controller callbacks untouched; migrate shared ExpressiveBottomDock renderer and existing Studio labels only.
**Tech stack:** Flutter, existing expressive tokens, Dart.
**Spec:** docs/superpowers/specs/2026-12-28-monetbox-station-dock-design.md

## Constraints
Exact base 108b9a1; unchanged wire enums, feedback IDs, original icon pairs, 3/4 compatibility, fixed targets, adaptive labels, EN/RU/zh. User-approved visual, no publish.

## Tasks
- [ ] RED: revise superseded floating/travel/scale assertions to test selected local 44×42 shape, corners, immediate center after far/reverse taps, stable targets, no ticker/reduced motion. Add 4 destination RU/ZH/RTL 320dp/two-times text, safe area and contrast tests. Preserve unrelated page-state assertions.
- [ ] GREEN: render full-width Material with top-only shape and SafeArea inside; cap content-only padding for 48dp target minimum, preserve theme gap/padding. Selected plate is an independent fixed footprint, one bounded animation controller for directional radius only, no old mark in nonselected cells. Use primary/onPrimary accessible pair. Keep shared Studio renderer.
- [ ] RED/GREEN: existing full/compact options measure 44/36, live custom radius/spacing, Studio labels Station/Compact station, old enum values unmodified; localize changed keys.
- [ ] Run targeted shell/navigation/Studio/dashboard/preprod/visual cases; real light/dark/AMOLED/large text captures; analyzer, strict localization, contracts. Review exact diff and save private checkpoint; no remote updates absent separate authorization.
