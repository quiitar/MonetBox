# Theme Studio usability implementation plan

**Goal:** A first-time user can safely customize and apply a theme from the mobile UI without knowing technical terms; advanced users retain full controls.
**Architecture:** Keep studio services and models unchanged; change isolated UI components, review and integrate with regression tests.
**Spec:** docs/superpowers/specs/2026-12-28-theme-studio-usability-design.md

## Global constraints
- Prior exact beta b8a2349, no force/reverts, no public release until completed checks. Stable v2.27.4 authorized after studio UX.
- No VPN/OTA trust profile schema/permission behavior changes. Translations EN/RU/zh; 320dp at 1.7×; reduced motion.
- Use separated local worktrees; tests first; agents return SHA + evidence and translation keys, root merges and checks all.

## Work items
- [ ] Library: theme_studio_screen.dart; visible Customize, import, saved theme affordances, recovery; test default/active/older/stale.
- [ ] Editor: theme_studio_editor.dart and controls; persistent category + preview; current variant, contextual action, save/leave safety, coalesced undo, wallpaper. Test navigation/deep scroll and separate operations.
- [ ] Color: theme_studio_colors.dart; named swatches, precision HEX and selection semantics. Test default, exact, cancel, accessible.
- [ ] Feedback: theme_feedback_workbench/review; global discoverability, explicit filter, nearby audition, consent distinction. Test search/cancel/approval/quiet.
- [ ] Catalog: theme_studio_community.dart; explicit requests and returning to pinned listing. Test no auto-load/commit, detail error.
- [ ] Integrate and localization: full UI tests and accessibility, docs parity, analyzer, Flutter test, six reviews; then prepare exact stable notes, main fast-forward/merge preserving user changes, validate version/signer, publish only the approved v2.27.4 from verified source and verify OTA metadata.
