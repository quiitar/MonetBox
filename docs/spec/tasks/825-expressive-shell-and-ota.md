# 825 — Expressive shell and fork OTA updates

| Field | Value |
|-------|-------|
| Status | Functional checkpoint; visual refinement requested |
| Start date | 2026-12-27 |
| Related specs | [824](824-expressive-dashboard.md), [community payloads](../features/035-COMMUNITY-PAYLOADS/FEATURE.md) |

## Problem and boundaries
The VPN, Forward VPN, deep links, x-hwid overrides and urltest passed the operator's on-device checks. The presentation remains crowded, inconsistent and uses redundant navigation. Preserve the existing controllers, payload/source import, bundle format, runtime headers and sing-box core; replace the UI, not the transport.

## Solution
- Material 3 Expressive ColorScheme, Monet, system/light/dark/AMOLED, tonal title pills and circular controls, grouped 24/6 dp islands.
- One three-tab shell: Home (VPN control, status, traffic, route chooser), Servers (subscriptions and nodes), Settings (appearance, profile, adapters, connectivity, advanced destinations).
- Shared spatial spring and fast effects motion, interruption and reduced-motion behavior; no ticking idle animations. Accessible semantics and 320 dp/1.7x text layout.
- Retain engineering destinations and existing actions. Reuse existing controllers without new backend behavior, use existing English-source localization keys and translate new keys.
- GitHub OTA for the actual fork releases; select compatible APK, verify available integrity metadata, require user-confirmed Android installation, preserve existing update UI fallback; no auto-install, downgrade or publishing.

## Animation inventory

- Shared `app/lib/ui/motion/expressive_motion.dart`: spatial spring, bounded spatial geometry, fast color/opacity effects, 170 ms press response, 320 ms navigation, reduced-motion bypass and interruptible targets.
- VPN hero: 184 dp squircle → nine-lobe cookie contour; .94 press, medium haptic, active-connection rotation and breath, settle/confirmation pulse with light connection haptic, icon transition. Status and timer slide/fade; traffic capsule expands without leaving an idle ticker.
- Navigation: three retained tabs, horizontal moving pill/selected-icon pulse, directional fade/slide; nested pages use shared-axis transitions. Unread chat badge replaces the former drawer notification.
- Cards/islands: reusable press feedback with ripple and spring release, tonal selected-shape transition and check marker, shared header actions and section expansion.
- Servers: import sheet transitions, smooth refresh rotation to neutral orientation, latency pulse and animated tonal results, traffic and expiry progress. Quota uses compact localized units and raw byte counts for progress; expiry is an urgency cue when no billing start is known.
- Device profile: in-place copy/check feedback for 1.5 s, light haptic, HWID change glow, expandable actual headers; adapter details expand on demand.
- Notifications: floating tonal toasts, stateful success/error, reduced-motion system preference respected. Successful rule updates no longer remain as permanent banners.

## OTA and boundaries
The fork's GitHub Release endpoint is the only source of in-app binary metadata. No release exists on `quiitar/MonetBox` yet. The future stable release needs the same signing identity as the installed APK and a newer version code; platform confirmation is mandatory. Store installs keep store links. OTA uses independent services and an Android plugin; `sources.dart`, payload and HWID services, controllers, deep link parser, URLTest orchestration and sing-box core are not changed.

## Verification
Flutter 3.47.1 / Dart 3.13.1. Final analyzer: no issues. Both strict localization and hardcoded-literal checks: zero errors and warnings. Targeted UI regressions: 28/28, file repick 6/6, including 320 dp/1.7×, reduced motion, nav, HWID, adapter use, import and reachable toolbar actions. OTA identity tests: 6/6 standalone Kotlin JUnit; the bridge compiled separately against Android API 35 and the Flutter embedding. No device or full APK install verification.

Complete bundled Flutter test run (all 890 files): 11,638 passed, 62 skipped, 2 failed. The debug record-fields API test rejecting `payload_id` exactly reproduces on untouched baseline 04e56e5; deliberately unchanged. The seeded AI chat stress test hit its existing 30-second wall timeout in the parallel run; it passed during the earlier full run and on the exact isolated rerun (17s). No remaining UI or OTA regression failures in the final suite.

Protected config/controller/payload/subscription/HWID/deep-link/VPN/core paths and lockfiles unchanged relative to baseline. Four Flutter-rendered mock-data previews delivered. Operator requested a further aesthetic refinement after seeing them; preserve this verified functional checkpoint for that work. No push or PR.
