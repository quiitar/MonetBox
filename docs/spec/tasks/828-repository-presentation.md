# 828 — Beta repository presentation

## Context

The fork now has a revised Material 3 Expressive shell and a separate GitHub OTA feed. Its old READMEs describe the upstream interface and distribution. The operator requested a concise, modern GitHub presentation and chose the name MonetBox. The repository has subsequently been renamed to quiitar/MonetBox. The operator subsequently requested a new launcher identity and the MonetBox public name.

## Scope

- Rewrite the English, Russian and Simplified Chinese root READMEs with equivalent claims, a clear fork attribution and GPL-3.0 licensing.
- Use actual Flutter-rendered UI screenshots and motion GIFs under `docs/screenshots/beta/`. Disclose that session, server, quota and latency values are simulated fixture data, not a physical-device recording. All published preview frames are from the fresh MonetBox widget-renderer run.
- Link to this fork's Releases page for a future APK. State that beta is source-only at this checkpoint and distinguish inherited upstream tags, APKs and store listings from this fork's release feed.
- Keep the original detailed descriptions accessible via the versioned README at `04e56e5128663e58bb2d1d1ceb51c95a303e147a`, and keep links to build, user, architecture, development, protocol and security documentation.
- Add bilingual contribution and security reporting guidance with redaction-safe bug/feature forms; do not claim GitHub Issues or private reporting are enabled.
- Report verification limits accurately: the one unchanged baseline test failure and absence of physical-device APK/performance verification for the final motion checkpoint.

The presentation task is documentation-only; the separate visible brand and launcher-icon changes keep package, core, payload, signing, licenses and release routes intact. The new icon is documented separately in [branding](../../branding/README.md); the root README uses its actual preview. No upstream store badges, APK or claim of release is part of this presentation task.

## Acceptance

- All three READMEs have matching language switches, screenshots and animation paths, release status, documentation, test status, attribution and license.
- Image paths exist in the repository and links distinguish current fork distribution from referenced upstream documentation.
- Visual evidence and status are sourced from the completed motion checkpoint in [827](827-motion-dock-refinement.md).
- Presentation files consist of READMEs, screenshot assets, CONTRIBUTING, SECURITY and issue form configuration; launcher identity is documented in docs/branding.
