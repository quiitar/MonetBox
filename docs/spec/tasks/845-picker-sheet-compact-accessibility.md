# 845 — Compact picker sheet accessibility

| Field | Value |
|-------|-------|
| Status | Done (local regression checks) |
| Start date | 2027-01-01 |
| End date | 2027-01-01 |
| Related specs | [Node picker search](793-node-picker-search.md) |

## Problem

On a short window or with large text, the emoji palette can have rows outside
the modal's hit region. There is no vertical scroll to reach those rows.
The shared searchable pickers also lose most of their visible height when the
system keyboard opens in landscape or a small window. In the first case a
late result can call the callback after the originating form stops existing.

## Diagnosis

- `emoji_picker_button.dart`: a non-scroll-controlled modal supplies its
  default 9/16 height limit to a scaled, fixed-padding Wrap. The Wrap does not
  provide scrolling, and the callback does not check the originating context.
- `picker_search.dart`: the modal receives a fixed cap of 75% of total screen
  height before `showAppBottomSheet` subtracts the IME inset. A 360dp canvas
  with a 210dp keyboard leaves just 60dp inside the original cap, not enough
  for both a search field and a selectable result.

## Solution

- `emoji_picker_button.dart`: a scroll-controlled, system-safe modal uses
  a vertical scroll view with the original palette and spacing. Every emoji
  preserves a 48dp minimum target even when text is scaled down. A result is
  delivered only while the originating button's context is mounted.
- `app_bottom_sheet.dart`, `picker_search.dart`: an opt-in dynamic 75%
  **visible** height cap includes the native drag handle and system inset
  geometry, but excludes keyboard padding. The picker route respects the
  top system inset and retains its explicit full-width behavior. The list,
  search, selection, and other sheets' default sizing are unchanged.

## Risks and edge cases

- Retain the normal portrait palette geometry and one callback for a valid
  selected item. Dismissal has no callback.
- Do not duplicate the navigation/IME insets; those remain owned by the
  shared modal helper. Keep a safe status-bar boundary and the closed
  keyboard's 75% cap after rotation.
- No changes to data models, localization keys, network or platform behavior.

## Verification

On Flutter 3.47.1 (Dart 3.13.1), tests exercise actual modal routes with
synthetic viewport/IME insets:

- Before the emoji fix, the compact 320×360dp / 2x palette's last emoji
  was not hit-testable; a scaled-down touch target measured 42.75dp
  (<48dp); the disposed originating button still received a result.
  The normal palette selection/dismissal control passed. All four passed
  after the fix, including reaching the last emoji by actual swipes.
- Before the picker fix, the 640×360dp search with a 210dp keyboard and
  1.7x text produced an 8px bottom RenderFlex overflow. A rotated
  360dp-height route measured 294dp instead of the 270dp cap. The
  portrait keyboard, normal cap, themed drag handle cap and wide-width
  controls passed. All six passed after the fix; the filtered row and
  search actions are hit-testable above the keyboard and selecting the
  row delivers the expected result.
- Final scoped command, exit 0: **25 passed, 0 failed**.

```sh
cd app
flutter test --no-pub --concurrency=1 \
  test/widgets/emoji_picker_button_test.dart \
  test/widgets/picker_sheet_ime_test.dart \
  test/widgets/picker_search_test.dart \
  test/widgets/theme_shared_modal_sheet_test.dart \
  test/contract/bottom_sheet_helper_test.dart \
  test/contract/bottom_inset_contract_test.dart
```

The focused text field fixture uses reduced motion and finite frame pumps
instead of waiting for repeating caret animation to settle. The shared
modal motion and geometry control suite still runs normally. Integrated
analysis/full suite are separate gates; no APK or native IME check was
performed in this worktree.

## Unresolved / follow-up

Native Android IME and TalkBack behavior require a device check separately.
