# 835 — Personalized first launch

## Intent
A clean, impressive first experience that helps someone make MonetBox their own and get connected using an existing subscription, without making advanced networking knowledge or external accounts a prerequisite. Inspired by the Zefir onboarding experience, but built from MonetBox's own Flutter components and branding.

## Experience
1. A welcome screen introduces the actual client, with one dominant action to begin. Skip is always available without changing saved preferences or connecting.
2. Appearance offers system/light/dark/AMOLED, and system palette if supported. The actual draft theme is visible before saving. Changing a preview does not persist anything. Back retains local draft within this session.
3. Subscription setup opens the existing shared import flow directly for paste, manual link, QR, file and adapter, retains a session draft rather than duplicating the link field, and requires explicit import confirmation. Do not fetch while typing. The user can leave without a subscription. If a provider explicitly identifies Happ-only support through the actual existing response metadata, present the corresponding adapter with a deliberate review/Apply step. Generic errors are not evidence of Happ-only support. A source may be saved but not yet reachable; don't claim connection. The existing HWID/privacy settings must be reachable before import and header/redirect choices remain explicit.

## Boundaries
- One device-local pending/completed marker before initial settings writes, after workspace and snapshot recovery. Existing data or legacy setting evidence suppresses the new welcome; unknown or failed detection fails closed. Pending setup survives app restart without putting a subscription URL, HWID, or credentials into the marker. Finish/Skip completes only after any selected theme persistence succeeds; restore/workspace changes do not force re-onboarding.
- Reuse the actual controllers, parser, adapter catalog, fetch workflow, redirect confirmation and subscription source model. No automatic VPN connection, clipboard reads, QR camera, identity change or duplicate subscription on preview/skip.
- Serialize welcome and platform prompts, preserve the native pending-link handoff and existing last-link-wins behavior. Don't consume a pending link before a route can actually be presented, or add storage of secret link contents.
- Respect existing optional analytics/update consent and native permissions. No new marketing privacy claim beyond actual behavior. No core/payload/wire/signing/package or upstream backend replacement. No local APK or release.

## Visual and acceptance
Use genuine Material3 expressive color roles, native contrast, clear type hierarchy, a recognizable MonetBox mark and a short, interruption-safe transition. At 320dp / 1.7× the content and actions must remain reachable through scroll; reduced-motion mode snaps; no idle tickers. Test current, fresh and resumed setup, draft persistence on navigation, explicit finish/skip, errors and cancellation, existing subscription import and no accidental auto-connect, confirmed adapter selection and retry on the existing record. Test the actual Flutter entry-point gate, analyzer/localization/architecture, and render real widgets.

Design reference: [Zefir by Rooni and contributors (GPL-3.0)](https://github.com/YouRooni/Zefir), pinned source at 4bf5f5a9f2211ee407fafd808e7fb41a7265988e. Use visual inspiration only; no copying source or artwork.
