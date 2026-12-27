# 837 — Beta OTA delivery on GitHub

## Problem and diagnosis

The operator could not see usable OTA updates in the beta APK. The previous
OTA implementation (§825) deliberately only discovered stable fork releases.
`quiitar/MonetBox` has no published release; workflow run 52085878814 published
only an Actions artifact, version `2.27.2-dev.13` (arm64 versionCode 22702502),
using a transient debug signing identity. Such an artifact is neither a
published release nor a reliable in-place upgrade source. The upstream
manifest is intentionally not accepted as a fork update.

## Design

- Use the existing `vX.Y.Z-rc.N` version scheme with RC 1–49 and strictly newer
  numeric version order; reserve stable/hotfix and store flows as before.
- GitHub RC installs query only the canonical fork's prerelease list.
  Select a published, non-draft RC containing verified APK metadata; never
  mix stable/development/store caches or trust upstream releases. No silent
  install: use the existing verified transfer and Android confirmation.
- A dedicated explicit `beta-release` CI dispatch on `beta` creates a signed,
  monotonically versioned GitHub prerelease with checksums and the exact
  source commit, never a stable release, Google Play publication or stable
  fallback-manifest update. Ordinary build-fast remains an artifact-only
  development build. Do not silently mint or replace signing credentials.
- An update notification on a GitHub install opens the same in-app updater as
  Settings → Updates; store installs retain their store destinations.
- APK file names retain the established `LxBox-v...-ABI.apk` release protocol.
  Check that the archive's package, signing certificate, exact release name,
  ABI selection and increasing Android versionCode are still enforced.

## Verification and release gate

Regression coverage: canonical repository/RC parsing, ordering, cache separation,
manual and consented automatic checks, unverified/invalid/draft rejection,
verified APK name/version matching, in-app alert navigation and intact store
links. Verify CI's beta-only permissions, full checks, version monotonicity and
release isolation. Do not publish a release or create signing secrets without
operator authorization. A debug-signed APK may need one manual transition to the
first consistently signed RC, with a backup first; the next RC must genuinely
install over it on a device before claiming end-to-end OTA validation.

No edits to VPN, parser, subscription transport, HWID, core or distribution
application ID; no local APK build.

## Local evidence

- Integrated targeted Flutter test run: 82 passed, zero failed/skipped. Includes
  the RC release feed and status row, download/controller/platform tests,
  notification button and Settings shell. Full app analyzer: no issues.
- Native Kotlin regression tests cover RC grammar and immutable APK identity;
  185 JVM regex boundary checks and all four ABI version-code progressions
  passed. The Kotlin JUnit suite requires CI (no local Gradle/Android SDK).
- Offline beta workflow policy and mocked publication tests passed, including
  duplicate refs, wrong SHA, filters, nonmonotone tags, error/partial uploads,
  wrong size/hash and exact release-ID upload receipts. Workflow YAML parsed;
  no actual APK or GitHub prerelease has been produced by this candidate yet.
