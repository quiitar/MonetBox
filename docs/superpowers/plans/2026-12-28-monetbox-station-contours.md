# Station contours implementation plan

**Goal:** Distinct resting silhouettes and expressive but bounded shared-marker travel.
**Spec:** docs/superpowers/specs/2026-12-28-monetbox-station-contours-design.md

- [x] TDD: verify the previous corner-only shapes fail measurable silhouette divergence and arrival unfolding.
- [x] Implement equal-point smooth contours and a single paint/clip geometry; preserve the nominal footprint, retarget from sampled geometry, and keep accessibility/Theme Studio semantics.
- [x] Adapt old radius-only tests to actual path geometry; verify all relevant navigation, contrast, layout, and custom theme tests.
- [x] Render and inspect actual Flutter dark/light action at 60 fps. Confirm separate resting contours and visible shape change after movement.
- [x] Focused regression tests, analyzer, strict localization, docs, architecture, contract and beta-release policy gates passed. Exact final Flutter video inspected.
- [ ] Broad local regression and full mandatory beta CI checks; no publication without successful release gate.
- [ ] With user's explicit OTA approval, fast-forward beta only from verified ancestor, use signed v2.27.4-rc.1 workflow, verify release and artifact signer/version/hash. No stable release.
