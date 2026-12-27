# 831 — MonetBox pre-production technical gates

| Field | Value |
|---|---|
| Status | In progress |
| Start date | 2026-12-27 |
| Base | `7200982c`, MonetBox beta |
| Related specs | [Architecture](../features/022-ARCHITECTURE/FEATURE.md), [Debug API](../features/027-DEBUG_API/FEATURE.md), [Community Payloads](../features/035-COMMUNITY-PAYLOADS/FEATURE.md), [GitHub OTA](../../GITHUB_OTA.md) |

## Diagnosis

- The strict architecture gate on beta rejects two Dart channel literals. The
  UI launch literal was inherited from main; the new OTA installer literal was
  added on beta. Both mirror unchanged Kotlin names. Dart channel names
  belong in `PlatformChannels`.
- The debug record-fields suite assumes every new subscription disk key is
  editable through the generic PATCH. Community adapters added three keys
  without expanding its documented allowlist. Adapter choice belongs to the
  adapter flow, origin approvals to the confirmed fetch flow, and the latest
  blocked origin is transport state, not a setting.

## Scope

- Centralize both Dart channel names without changing their values, Android
  package, native counterparts, `pendingLink` event/queue, or OTA behavior.
- Keep the generic Debug API contract unchanged. Exercise all its existing
  writable fields and check that writing each adapter/redirect key is refused
  atomically. Do not expose a path for bypassing a user redirect decision.
- Exercise OTA and payload regression suites without using real subscriptions,
  credentials, or live update installs. No APK, tag, or publication in this task.

## Verification criteria

- Strict architecture, localization, and docs checks pass. An emulated native
  `pendingLink` still notifies the Dart stream, while unrelated events do not.
- Supported Debug API fields remain editable and the three adapter/transport
  fields are rejected with no partial update. Targeted launch-link, community
  payload and OTA tests pass.
- Android signing and install behavior still require a correctly signed CI
  artifact and a device. No local APK or device claim.
