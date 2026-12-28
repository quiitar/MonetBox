# Station motion refinement Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Replace dev.14's abrupt plate relocation with a polished continuous shape transition.
**Architecture:** Keep the existing shared dock renderer, fixed destination hit zones, and one bounded animation controller. Draw the marker once behind the measured row; use matching geometry to maintain ink contrast throughout the journey.
**Tech stack:** Flutter Material, existing ExpressiveMotion and Theme Studio.
**Spec:** docs/superpowers/specs/2026-12-28-monetbox-station-motion-design.md

## Constraints
44×42 / 36×42 rest footprint, same actual route, original glyphs, tab semantics and callback; unchanged wire keys; snap on reduce/off; no extra idle tick or stacked plates; RTL and narrow/high-scale layout retain 48 dp targets.

## Tasks
- [x] Integration red: in home_tabs_integration_test.dart sample motion at frame intervals; assert origin continuity, intermediate center and visible compression, destination settle, stationary target rectangles, retarget, no ghost and reduce snap.
- [x] Implement shared marker and measured geometry in expressive_home_tabs.dart; source edit after red. Preserve canonical keyed glyph at rest; contrast-safe clipped overlay only during transit.
- [x] Verify green integration tests, shell contrast/insets, Theme Studio runtime/personalization/journeys, Home route and navigation tests, analyzer; review geometry, accessibility, theme adaptation, motion, and integration with six collaborators.
- [x] Capture actual Flutter transition frames (not concept art); verify final source diff.
- [ ] Seek explicit permission before pushing a new test build.

Verification: 499 focused tests passed, zero failures or skips; analyzer clean; strict localization, docs parity, architecture (zero violations), and contract checks passed. Physical Android testing remains pending.
