# 850 — Offline changelog retry shows loading until the attempt settles

## Problem

When the offline release-history loader fails, its `FutureBuilder` retains the error in `AsyncSnapshot` while a replacement Future is waiting. The changelog currently checks `hasError` before checking the connection state, so tapping Try again may leave the old failure and an enabled retry button onscreen. Once rebuilt, the captured-Future guard permits another load despite an attempt still pending.

## Scope

- A single accepted retry starts a new offline history load and immediately presents the existing static Loading state until that attempt completes.
- While loading, previous failure/data is not rendered as the result of the current attempt; the retry action cannot be accepted again.
- A successful retry presents the same offline release document; a failed retry restores the existing failure message and enables another attempt.
- Keep existing localization, feedback guard, acknowledgment footer, initial load and release selection. No network, updater, OTA, release data or channel changes.

## Test

Use `ChangelogScreen`'s existing injected `loadHistory` with controlled `Completer<ReleaseHistory>` attempts. Observe initial pending → failure → retry pending (only Loading; old failure/button absent; attempts=2), then success. In another case, the second failure must restore the retry action and a third attempt must succeed. Tests operate the visible Flutter screen, not an extracted state helper.

The initial focused Flutter RED also exposed an assertion on the real retry gesture: the expression-bodied `setState(() => _history = widget.loadHistory())` returns the assigned `Future`. Flutter asserts that a setState callback not return a Future. Start the new load and assign the Future in a synchronous block callback, while checking the current snapshot's connection state before presenting any retained data/error.

## Verification results

- Exact starting revision: 2 new widget tests failed on the actual retry gesture (`setState() callback argument returned a Future`, then Loading missing).
- Task revision: both pass through visible screen actions and controlled Completers, including two taps on the stale rendered button before rebuilding. No extra load was accepted, failure returns only after the current attempt failed, success displays the exact installed release.
- Scoped Flutter run: 23/23, including `changelog_retry_state_test.dart`, existing `changelog_screen_test.dart`, `changelog_history_test.dart`, `changelog_entry_test.dart`, and `device_catalog_changelog_feedback_test.dart`.
- No physical-device/APK verification in this task.
