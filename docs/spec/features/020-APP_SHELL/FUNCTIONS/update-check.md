[English](update-check.md) · [Русский](update-check.ru.md)

# Update check — a daily release check with consent and a link to the install source

With the user's consent LxBox checks GitHub for a new release at most once a day
and announces it on the next launch with a link to where the app was installed
from.

| Field | Value |
|-------|-------|
| Feature | [020-APP_SHELL](../FEATURE.md) |
| Promises | P12, P13, P14, P15, P16, P17 |
| State | ✅ written from code, 2026-09-28 |

## What it does

Once a day (with consent) asks GitHub for the latest release number and, on the
next launch, unobtrusively announces a new version with a link to where the app
was installed from. GitHub installations can explicitly request an OTA download and confirm installation with Android.

## Parameters

| Setting | Where | Values | Default |
|---------|-------|--------|---------|
| Check for updates on launch | App Settings → General → Updates | on/off | off until the first-launch question is answered |
| Check now | Settings → Updates, App Settings → General, and About | button | — |

Fixed: the first auto-attempt — 5 s after home opens; at most once per 24 h
since the last successful check; request timeout 10 s; the popup stays for
6 s.

Source for GitHub installations: the latest stable release of `quiitar/MonetBox`. The fork manifest can supply checked release information, but never substitutes an upstream APK for OTA. Store channels retain their upstream version check and store links. OTA requires a compatible APK with verified SHA-256 metadata. Requests use the existing generic client name.

## Inputs / Outputs

**Inputs:** consent; the app version; the install channel (GitHub, Google Play,
F-Droid; an unknown installer — GitHub); the sources' responses.
**Outputs:** the "vX available" popup on home; the block in About (the known
new version, the release date or "(cached info)", the "View release" / "Open
in <store>" button); the result line under "Check now"; the
`UPDATE_AVAILABLE` automation event (if enabled in 014).

## Rules and invariants

- The auto-check is skipped silently: turned off; a dev build; less than a day
  since the last successful one; both sources unreachable (a failure does not
  move the threshold).
- "Check now" always works, even on a dev build; one check runs at a time.
  Result: "%s available", "You're up to date" or "Check failed: …" — "Couldn't
  reach GitHub — check network or try later".
- A successful check remembers the time and the latest known version,
  regardless of whether it is newer.
- Comparison: GitHub accepts only stable `vX.Y.Z` and stable hotfix tags; native validation also requires a strictly greater installed version code. Store comparisons retain their existing behavior.
- The popup is shown only at launch and only from the remembered version: a
  network response in the same session does not raise it — the version pops
  up on the next launch.
- Popup actions:

  | Action | Effect |
  |--------|--------|
  | Tap on the text | open the update page of its channel; nothing is remembered |
  | Later | hide; remind on the next launch |
  | Ignore | do not remind about this version; a newer one will be shown again |

- Address by channel: GitHub — this version's release page; Google Play — the
  store listing with a web fallback address; F-Droid — the package page.
- On a narrow screen (up to 320 dp) the popup buttons move below the text
  instead of being cut off.
- An ignored version is still visible in About. An empty fork release list explicitly reports that no stable release exists.

## Boundaries

- There is no silent or forced update. OTA verifies the APK package, version, signing identity and integrity before opening the Android installer; cancellation and errors leave the installed app intact.
- There is no beta channel — stable releases only.
- There is no background check while the app is minimized.
- For stores, updates are managed by their client; the app only leads to the
  page.
- Depends on OS capabilities: opening a store or browser link.

## Revisions

| # | Revision | Status | Summary |
|---|----------|--------|---------|
| 1 | [036F](../../../tasks/036F-update-check/spec.md) | Released (v1.5.0) | Polling GitHub once a day, popup, About block, own manifest when the API refuses |
| 2 | [092](../../../tasks/092-update-dismiss-wire.md) | DONE | The user can dismiss a release (remembered version) |
| 3 | [390](../../../tasks/390-install-source-aware-update-notice.md) | Done | The link leads to the install channel; Later without remembering, Ignore per version; shown only from the cache at launch |
| 4 | [395](../../../tasks/395-update-check-consent.md) | — | Auto-check off until explicit consent |
| 5 | [426](../../../tasks/426-install-sources-always-in-about.md) | Done | Install channels always visible in About |
| 6 | [825](../../../tasks/825-expressive-shell-and-ota.md) | Implemented | Expressive shell and fork OTA |
