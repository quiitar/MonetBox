# 849 — Retain server search while status headers change

| Field | Value |
|-------|-------|
| Status | Done |
| Start date | 2027-01-01 |
| End date | 2027-01-01 |
| Related specs | [Node list](../features/007-NODE_LIST/FEATURE.md) |

## Problem

A changing live direction can insert or remove a status header above an open search field. The established filter must not appear as an empty search box while it is still hiding servers. Closing or clearing search must keep its existing behavior.

## Diagnosis

`DashboardRouteSlivers` retains `_query` in its state. `_RouteSearchField` owns a separate controller. The workspace omits its unkeyed direction-subtitle sliver when connected without a selected group; the existing search sliver can then be matched by position rather than identity, remounting its input. The original widget test reproduces this: expected ` Amsterdam `, actual empty text. The analogous picker direction-notice control already passes; picker production code needs no modification.

## Solution

Give the workspace search sliver a stable key so its widget identity survives direction-header changes. Preserve the normal clearing/reset behavior when the search is closed or the workspace has no nodes. Do not change the supplied server list, selection guards, callbacks, network operations, or status state.

## Risks and edge cases

The key must belong to the sliver in the sibling list, not only to its nested text field. Retaining it is appropriate only while search stays open; the no-nodes branch and the user's Close search action must still dispose the visible input and clear the parent filter. The picker must retain its pre-existing direction-change refusal.

## Verification

Flutter widget regressions first enter a nonempty filter, then change the synthetic state while the list still contains matching nodes. The same field retains text/selection, the filter still applies, and the existing clear or close action returns to the unfiltered list. Test both server views; confirm the picker still displays the direction-change notice. The first cold compiler run failed to load tests under concurrent host memory pressure; it was not counted as RED. With a serial compile slot, `flutter test --no-pub --concurrency=1 -r expanded test/screens/home/dashboard_route_picker_test.dart` had 15 passing tests and one expected failing test on the unmodified production code (blank search input). The same command passed all 16 tests after the single key change. The picker control was already green before the fix. The workspace also checks that a genuinely empty nodes list closes search, and repopulating it reveals all nodes. Full analysis, broader suites, and device checks remain separate integration work.
