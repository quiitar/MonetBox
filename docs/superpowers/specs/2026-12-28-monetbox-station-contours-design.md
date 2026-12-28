# Station: four expressive silhouettes

Feedback on the first motion recording: each destination must visibly have its own shape after the marker finishes travelling, rather than merely moving one rounded rectangle or changing a corner.

## Design
- Home: soft rounded square, stable and approachable.
- Servers: wide, low capsule, visibly horizontal.
- Routes: smooth rounded lozenge/diamond, directional without pointed corners.
- Settings: restrained, smooth expressive flower, clearly distinct from a circle.
- Depart from the visible contour, contract toward a rounded travelling form, glide between measured anchors, then unfold into the destination silhouette. Arrival should show the contour changing even after position has substantially settled. Interrupted transitions rebase from the presented contour. No bounce or duplicate marker.
- Keep nominal 44×42 / compact 36×42 bounds, original glyphs, fixed 48dp touch targets, text/RTL layout, immediate selected semantics, original navigation owner and single feedback cue. Use actual painted path for both contrasting glyph layers, including concave shapes. Retain the Theme Studio wire modes and custom radius control; honor nav duration/intensity, system reduced-motion/off, and stable live-token changes. No extra idle ticks.
- Four families must be materially different by silhouette and be demonstrated in actual dark/light Flutter frames. Test closure, overlap, rapid retarget, tiny layouts, badges, semantics and custom tokens.
- User requested GitHub OTA; publish the verified candidate as signed beta only. No stable/main/Play release or stable metadata mutation.
