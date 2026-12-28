# MonetBox UI Rearchitecture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans or superpowers:subagent-driven-development to implement task-by-task. Steps use checkbox syntax.

**Goal:** Build coherent task-oriented four-destination shell, followed by screen and component redesign.
**Architecture:** Keep HomeScreen as the sole controller owner, generalize ExpressiveHomeTabs and ExpressiveBottomDock, introduce Routes workspace that pushes the existing editors. Stable wire IDs extend theme customization without invalidating old profiles. Screen stages use real controller state and existing business actions.
**Tech Stack:** Flutter, Dart, current Material/Expressive theme, existing app services.
**Spec:** docs/superpowers/specs/2026-12-28-monetbox-ui-rearchitecture-design.md

## Global Constraints
No backend/core/source/HWID/deep-link/urltest or signer changes. No destructive changes to storage; existing labels/feedback wire IDs stable. EN/RU/zh-CN. Use original three icons, fourth route icon, no decorative frame. Existing 3-tab fixture compatibility. No official release/OTA without explicit approval.

## Review Focus
Four destinations at 320dp / 1.7x and RTL, semantics and tap target; Back from Routes and nested editor; return to Home triggers existing rebuild; real source state and no duplicate controller; old theme wire IDs roundtrip and new route action discoverable.

### Stage 1: four destinations and Routes workspace
**Files:** expressive_home_tabs.dart, home_screen.dart, routes_workspace_screen.dart, theme models/labels/editor/preview, localization dictionaries, home_tabs_integration and preprod tests.
- [ ] Add failing widget test of 4-tab shell, icon labels, selected-page state, Back, RTL/large text.
- [ ] Generalize dock and shell length 3/4; preview 4 destinations; settings badge on last; under large labels use selected caption computed with actual count.
- [ ] Add route workspace tests for distinct Mode/Directions/Presets/Rules/DNS/Apps entry points, one accepted navigation and editor back.
- [ ] Implement RoutesWorkspaceScreen (callback routing tab & mode), wire into single HomeScreen controller ownership. Update real journey expected settings index 3 while existing 3-tab harness remains intact.
- [ ] Add theme wire `nav.routes` label and feedback action, RU/ZH translations and editor sample; verify strict l10n and theme codec tests. Keep all old IDs stable.
- [ ] Run targeted analysis, screen/route/feedback tests and capture actual Flutter frames. Save reproducible checkpoint patch.

### Stage 2: main and interaction states
- [ ] Add real state transition tests for disconnected/no nodes, connecting, connected, stopping, revoked, unknown, errors, stale/saved vs running state.
- [ ] Recompose dashboard and contextual diagnostics, keep source-of-truth commands and status. Retain brand mark and make primary action clear; verify genuine controller events, motion reduced, accessibility.

### Stage 3: servers and settings
- [ ] Audit one canonical add/refresh/link path, search and selected node/source filters. Preserve all import consent and provider adapter logic. Improve layout and clarity with explicit state and shortcuts.
- [ ] Remove visual duplicate settings destinations while retaining search aliases and old route behavior; prioritize Appearance, Studio, identity, adapters, updates and advanced maintenance. Add tests for source picker, search closure, back and retry.

### Stage 4: shared design system and remaining screen journeys
- [ ] Map every visible root and nested screen to common top bar, list, buttons, sheets, forms, and explicit error/retry states. Migrate by feature cluster with no functionality removals. Validate large font, contrast, keyboard, touch and semantics. Real visual captures, full analyzer, strict localization, full test gate and device feedback before release.
