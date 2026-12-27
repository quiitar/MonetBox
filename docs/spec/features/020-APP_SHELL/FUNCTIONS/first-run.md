[English](first-run.md) · [Русский](first-run.ru.md)

# First launch — personal setup and permission prompts

On a fresh installation MonetBox offers an optional welcome, appearance
preview and first subscription setup. The user can reach the home screen
without importing a subscription, changing appearance or connecting the VPN.
Existing installations go straight to their familiar interface.

| Field | Value |
|-------|-------|
| Feature | [020-APP_SHELL](../FEATURE.md) |
| Promises | P1, P11, P12 |
| State | ✍ Revision 835 — in implementation |

## What it does

The welcome introduces the client and offers a short, skippable setup. The
appearance mode and independent accent palette are previewed before the user confirms them. Subscription setup reuses
the ordinary import workflow, including provider-specific adapters and
device-profile controls. Platform permission and consent questions remain
separate and appear one at a time, never on top of the welcome or import flow.

## Parameters

| Step | When shown | What it offers |
|------|------------|----------------|
| Welcome | first launch of a fresh installation, or interrupted setup | Begin / Skip |
| Appearance | optional setup | System / Light / Dark / AMOLED; system colors where supported; live draft preview; confirm or skip |
| First subscription | optional setup | Open the ordinary shared import flow through paste, manual link, QR, file or adapter; review device identity and a masked address before explicit import, or skip |
| Provider adapter | response metadata explicitly identifies Happ-only support | review and apply the corresponding adapter; retry the existing subscription explicitly |
| Notifications | permission absent and not asked yet | explanation, then system request; Skip / Allow |
| Background activity | battery optimization exemption absent and not asked yet | Later / Allow → system settings → vendor-specific advice if applicable |
| Quick Settings tile | not asked yet | system add-tile dialog (Android 13+); silently skipped on older versions |
| Update check | not asked yet, not a dev build | Skip / Enable update auto-check |
| Usage statistics | when the ordinary consent prompt is eligible | review and choose; independent of setup |

## Inputs / Outputs

**Inputs:** local installation state; saved settings and their recovery state;
supported appearance options; explicitly supplied subscription input and provider
response; device-profile choices; queued native links; system permission and
battery state; install channel.

**Outputs:** saved appearance only after confirmation; any subscription
explicitly imported through the ordinary workflow; a device-local setup
completion marker; independent permission requests, choices and prompt flags.

## Rules and invariants

- Existing settings, backups or legacy-install evidence suppress the new
  welcome, including installations with zero subscriptions. Uncertain
  detection must not treat a returning user as new. Interrupted fresh setup can
  resume without repeating an already completed setup.
- The versioned setup marker stays local to the installation and contains no
  URLs, credentials or device identifiers. A restored backup or switch of
  settings set does not cause the welcome to reappear.
- Appearance changes are local draft previews until confirmed; Back retains
  the draft within the session. Skip discards an unconfirmed draft rather
  than overwriting a saved theme. Finalization must not mark setup complete
  before any selected appearance persistence succeeds.
- Typing a subscription link or previewing a theme does not fetch it. Clipboard
  or QR actions occur only when explicitly selected. The ordinary parser,
  import, redirect review and subscription controller remain authoritative.
  A shared in-memory input draft survives returning to the welcome step; the
  welcome does not duplicate the import field. Address previews mask sensitive
  data by default; the full address is revealed only by explicit action.
- Before a subscription request, the user can review whether HWID and device
  profile metadata will be sent and use the existing controls. The setup does
  not silently change a saved device identity or bypass redirect approval.
- The Happ adapter is suggested only when the actual provider response
  explicitly identifies Happ-only support, not on generic network, HTTP or
  parsing failures. The user reviews and applies it explicitly; no automatic
  adapter retry. Any retry uses the already saved subscription record rather
  than adding a duplicate. An unreachable, but saved, subscription is not
  described as connected or ready.
- Native links received while setup is active remain queued for the normal
  link flow when it can be shown, preserving the existing latest-link-wins
  behavior. Setup neither silently imports them nor stores another copy of
  their contents.
- Each eligible permission or consent question runs only after the previous
  question and its system interaction are closed. Existing "already asked"
  flags are set before showing and survive a settings replacement from backup.
  Denying or canceling an optional request does not block the home screen.
- Update-check consent and usage-statistics consent stay independent; skipping
  personal setup is not consent. The pre-existing update-check question has
  its own choices: Enable — on, Skip — off; dismissal with system Back is
  handled by install channel (store — off, otherwise on). Until the update
  check is enabled, no background release or support-feed check is made.
- Notification permission, battery optimization and the tile remain available
  manually in settings, including when a prompt was skipped or permission was
  later revoked. New version notices and nudges are not part of personal setup.
- Neither importing, applying an adapter, nor finishing/skipping setup starts
  the tunnel. VPN permission is requested for an actual connection, not to
  complete the welcome. Existing connection and user-configured auto-start
  behavior outside this flow is unchanged.

## Boundaries

- The welcome is not a new network configuration system or account signup.
  Subscription and device-identity behavior belong to
  [001-SUBSCRIPTIONS](../../001-SUBSCRIPTIONS/FEATURE.md) and
  [035-COMMUNITY-PAYLOADS](../../035-COMMUNITY-PAYLOADS/FEATURE.md);
  adding nodes remains [008-NODE_EDITOR](../../008-NODE_EDITOR/FEATURE.md).
  The ordinary empty-home Add server action remains available.
- It is not a guarantee of VPN connectivity or a claim that the entire app
  makes no network requests. Existing core, payload, protocol, subscription,
  permission, backup and updater contracts remain unchanged.
- Availability of dynamic colors, notification permission, battery exemption,
  OEM restrictions and Quick Settings tile depends on the system.
- Release acceptance covers clean/returning/interrupted installations and
  restoration, draft confirm/skip and persistence errors, localizations and
  320 dp / 1.7× text without clipped actions, reduced motion, explicit import
  and HWID/redirect controls, offline and Happ-only versus generic failures,
  queued links, denial/cancellation, no accidental connection and no overlap
  of dialogs. Verify by widget/integration tests and physical Android
  first-launch and upgrade checks before declaring device behavior verified.

## Revisions

| # | Revision | Status | Summary |
|---|----------|--------|---------|
| 1 | [126F](../../../tasks/126F-first-run-wizard/spec.md) | In implementation | One sequential engine for first-launch questions, the tile as the third step |
| 2 | [395](../../../tasks/395-update-check-consent.md) | — | The update check question; off by default; "back" — by channel |
| 3 | [422](../../../tasks/422-support-feed-gated-by-update-consent.md) | implemented | The same consent opens the network to the nudges feed |
| 4 | [605](../../../tasks/605-service-live-automation-workspaces-bugs.md) | Implemented | The question uses the update checker's dev-build rule |
| 5 | [835](../../../tasks/835-personalized-first-launch.md) | In implementation | Optional welcome, appearance and subscription setup before the existing sequential permission flow |
