# 830 — Pre-production UX polish

## Intent
Refine the existing MonetBox three-tab Material 3 Expressive shell rather than replacing it with another theme. Treat actual widget-rendered previews as the starting point. The product should feel calm, deliberate, responsive and usable before a release.

## Constraints
- Keep the MonetBox public identity, Material You dynamic palette, light/dark/AMOLED themes and three primary destinations; avoid arbitrary gradients, decorative cards and invented network data.
- Home: connection remains dominant; status, traffic and current route are legible, with balanced spacing and reflow at large text or short height.
- Servers: scan-friendly subscription health, quota, expiration, refresh feedback, selection and latency. Preserve actual commands and error handling.
- Settings: functional grouped islands, useful contextual descriptions and accessible identity/adapter feedback. Localize additions.
- Shared motion: responsive and interruptible, reduced-motion support, no eternal idle tickers, correct semantics and touch targets.
- Preserve package ID, signing, payload engine, sources, HWID storage/wire behavior, deeplinks, protocol settings, urltest and sing-box-lx. Boundary conformance may centralize unchanged channel names.
- Local candidate only; no release, tag, publication or main merge without separate user direction.

## Verification
- Strict architecture, Flutter analyze, localization consistency, full Flutter test suite on exact pinned SDK. Separate inherited failures.
- Actual widget renders at 400 dp and 320 dp/1.7×; reduced and normal motion, light/dark/AMOLED. Distinguish simulated values from physical-device network measurements.
- Exercise navigation, repeated presses, connect/disconnect states, empty/loading/error, long names, server/subscription actions, device profile feedback and accessibility; check overflow, exceptions and animation settling.
- Verify OTA canonical address, deeplink/native channel contract, payload/HWID behavior and existing debug API test. No signed APK/device claims without actual evidence.
