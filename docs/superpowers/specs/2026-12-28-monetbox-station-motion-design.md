# Station motion refinement

User's dev.14 recording makes the problem concrete: the active plate teleports to the next tab; its small corner-only tween is not perceptible. The goal is continuous expressive shape motion, preserving the user's chosen Station, original icons, accessibility and navigation behavior.

## Approaches
- Existing local corner movement is inexpensive but does not visually connect the selection.
- Sliding a constant capsule is legible but generic and does not change shape.
- Choose one shared moving shape that compresses/softens through transit then resolves to a subtle destination-specific contour. No second highlight, bounce, overshoot, icon or label displacement. Coordinate with measured cell centers and RTL. Fixed rest size 44×42 or compact 36×42. Use the actual nav motion tokens; never delay selected state, page activation, or accessibility.
- Glyphs remain legible on either surface when the shape crosses them: clip the primary-ink layer to the exact moving shape; do not duplicate semantics. Badge remains one, visible and readable. Rapid taps retarget from sampled pose; geometry/layout changes must not create stale positions. Reduced motion, zero intensity, or disabled nav movement snap.
- Preserve Theme Studio wire keys and custom radius settings, compact/full mode, labels, existing page motion, hit zones, single feedback, backend and package identity. No release or OTA.
