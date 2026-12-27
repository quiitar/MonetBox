# 833 — Home connection and session polish

## Problem

The connection state and measurements feel disconnected. The byte strip silently
toggles total/speed; latency crowds large route text; the status animation briefly
hides the next status from a screen reader.

## Scope

- Pull the connection instrument closer to its header while retaining a stable
  action across tunnel states and a thumb-zone current route. Keep one
  expressively shaped primary action and no extra decorative layers.
- Give the compact traffic toggle a visible mode label and swap mark, a distinct
  statistics target, readable byte units and one accessible control with upload
  and download values. Keep persisted mode, long press and the detailed bar.
- Let the route header keep whole names at the requested text scale. Move the
  measurement onto its own row if it crowds the label; mark a foreign
  measurement approximate. Make the first-use state explain what to import.
- Announce the new tunnel state before visual motion settles. Do not modify
  tunnel operations, routing, providers, kernel, native signing, OTA, or the
  navigation shell. No APK, push, or remote edit.

## Acceptance

- Connected, pending, first-use, disconnect, error and reduced-motion states
  retain the correct action and semantic status; idle has no perpetual ticker.
- At 320 dp / 1.7× app text, a long unbroken route name keeps full system scale;
  directionality is respected, route and quick ping (where provided) still work.
- Compact mode and Statistics remain separate at 320 dp / 1.7×; text exposes
  what is measured and how to switch. Existing detailed-strip gestures remain.
- Verify with focused widget tests, locale checks and actual Flutter widget
  renders. No claim of Android device or live VPN verification.
