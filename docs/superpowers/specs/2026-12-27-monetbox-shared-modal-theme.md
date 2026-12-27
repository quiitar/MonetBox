# Theme Studio: shared modal sheet coverage

Existing standard and expressive modal routes have a single native entry point
for keyboard and safe-area handling. Theme Studio preferences should be applied
there, so entering a sheet through an older screen does not silently bypass its
sheet spacing or animation preferences.

- The default appearance retains existing native and expressive transitions,
  geometry, focus, scrim, drag, dismissibility, and safe-area behavior exactly.
- Apply `sheet.paddingDp` and `sheet.gapDp` once, to content throughout the app's
  common modal route; explicit shape/constraints are still owned by the caller.
  Narrow screens and large text may cap the outer inset for usable controls.
  These controls do not rewrite the internals of specialized widgets (such as
  a draggable scroll viewport), override their native gesture affordances, or
  restyle ordinary dialogs or non-modal surfaces.
- Treat a caller's supplied `AnimationStyle` as the base motion, not as a
  second scaling pass. Apply bounded group motion once; system reduced motion
  and global/group Off take priority. Actual route changes remain immediate
  and native drag/back affordances remain available.
- Test real native and expressive routes: unthemed baselines, exact geometry
  and duration changes, no double scaling, reduced motion, narrow layouts,
  keyboard and bottom insets, and explicit caller overrides. Keep the existing
  single native modal-helper contract, VPN/core/payload/OTA and persistence
  untouched.
