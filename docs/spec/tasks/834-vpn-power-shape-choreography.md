# 834 — Expressive power-button choreography

The user provided a silent screen recording of Zefir and subsequently linked the open-source project. The visual gesture is a simple, expressive shape transformation: round idle, rounded triangular transition, flower-like active badge, soft rounded-square transition to idle. MonetBox independently implements the geometry and timing using its existing Flutter button, motion tokens and ColorScheme. No Zefir assets or Kotlin source are included.

Visual inspiration: [Zefir by Rooni and contributors (GPL-3.0)](https://github.com/YouRooni/Zefir), source reference [HeroShapes.kt](https://github.com/YouRooni/Zefir/blob/4bf5f5a9f2211ee407fafd808e7fb41a7265988e/shared/src/commonMain/kotlin/dev/rooni/zefir/ui/HeroShapes.kt) and [Home.kt](https://github.com/YouRooni/Zefir/blob/4bf5f5a9f2211ee407fafd808e7fb41a7265988e/shared/src/commonMain/kotlin/dev/rooni/zefir/ui/screens/Home.kt).

- Real state drives shape, accessible status, color and action; pending is not connected.
- Geometry transitions continuously from the current contour; a fast result can still show a short expressive keyframe. A reverse or cancel retargets without jumping.
- Reduced motion snaps; the stable connected badge does not spin or breathe; there is no idle ticker.
- Existing native calls, haptics, and actual VPN state remain unchanged. Geometry and transition tests cover interruptions and reduced motion.
