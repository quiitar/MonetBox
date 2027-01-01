# 842 — Conditional subscription refresh

| Field | Value |
|---|---|
| Status | Done (local source candidate) |
| Start date | 2026-12-30 |
| End date | 2026-12-30 |

## Problem
Scheduled/manual refresh always transferred the body. The disk snapshot stores
its body and response headers separately, and compatibility copies can change
the cache key; existing ETags cannot safely be assumed to identify the current
request or accepted node list. Default profile edits during active requests
were not captured by the entry's source-identity guard. An unsolicited HTTP
206 response could also replace a working list with a partial response. The
existing failure protection for a response that decodes to zero nodes is
retained.

## Solution
Inspired by the conditional-refresh and stale-result handling ideas in
[Lumen](https://github.com/krambovic/Lumen) (GPL-3.0, independent Dart
implementation). Retain bounded, process-local provenance only after a
successful accepted refresh. Send a server's valid ETag only over HTTPS for
the same direct request with the exact resolved request identity and the
same accepted node snapshot and import rules. Never trust legacy disk cache
validators or forward a validator to a redirect target. Redirects also
invalidate the conditional candidate before a subsequent retry. Reparse
matched 304 responses using the accepted body, updating supplied metadata.
An unsolicited 304 or partial 206 cannot overwrite a working node list;
an inconsistent conditional 304 can retry unconditionally within the
existing attempt budget.

Reject refresh results superseded by a Default profile edit (including
change-and-restore), source edit, or newer successful refresh. Each 304 is
bound to its exact previously accepted entry state at application time and
cannot become a reusable body for other entries. Shared cache keys retain
ordinary full-fetch deduplication. No provider requests in tests; no new
network path, provider authentication, core, or release workflow changes.

## Risks and edges
File/inline sources, HTTP, redirects, own-proxy fallback, no-store, unknown
Vary headers, missing cache, shared default URLs, large documents, and process
restart use ordinary full requests when applicable. Bound retained responses
to eight entries, 512 Ki code units of body and 32 Ki code units of response
headers each. Valid mixed-format subscriptions are not rejected solely for
unsupported nodes. Nothing adds telemetry. The legacy offline body and raw
headers (including any response ETag) retain their existing disk format; the
new *trusted validation provenance* is not persisted or reconstructed from it.
The legacy two-file commit is still separate from this optimisation; no
atomic-pair migration is claimed. Persistent validation would require its
own crash-safe provenance design and tests.

## Verification
- Pinned Flutter 3.47.1 / Dart 3.13.1 (official archive hash verified).
- Initial regression run on unchanged beta ac8bfe62: 9 passed, 5 failed with
  the expected 304, redirect, stale-profile, and partial-206 discrepancies.
- Separate deterministic red tests reproduced delayed 304 overwriting a newer
  accepted 200 and a validator being retained on retry after a redirected hop.
- Final targeted set: 120 tests in 13 files passed, including 22 new
  conditional-refresh cases. Tests use MockClient, .invalid hostnames and
  the existing local fixture servers; no real providers were contacted.
- Final 22-case focused rerun and targeted analyzer: all tests passed; no issues.
- Independent read-only review of the request/response, profile and cache
  ownership, and auto-pass guards. No APK, device testing, full release CI or
  remote publication performed in this task.
