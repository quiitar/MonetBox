import 'package:flutter/material.dart';

import '../../../ui/motion/expressive_motion.dart';

/// A short, finite value reveal. Only the current snapshot contributes layout,
/// hit testing and semantics; a departing value remains briefly paint-only.
/// In particular, quota labels never interpolate inventing intermediate data.
class SubscriptionValueTransition extends StatelessWidget {
  const SubscriptionValueTransition({
    super.key,
    required this.value,
    required this.child,
    this.animateSize = false,
  });

  final Object? value;
  final Widget child;
  final bool animateSize;

  @override
  Widget build(BuildContext context) {
    // Bypass AnimatedSize entirely with reduced motion: a synchronous zero
    // duration retarget during layout is not supported on every Flutter SDK.
    if (ExpressiveMotion.reduce(context)) return child;
    final switched = AnimatedSwitcher(
      duration: ExpressiveMotion.duration(context, ExpressiveMotion.effects),
      switchInCurve: const Interval(
        .24,
        1,
        curve: ExpressiveMotion.effectsCurve,
      ),
      switchOutCurve: const Interval(
        .50,
        1,
        curve: ExpressiveMotion.effectsCurve,
      ),
      layoutBuilder: (active, outgoing) => Stack(
        alignment: AlignmentDirectional.topStart,
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          for (final previous in outgoing)
            Positioned(
              key: previous.key,
              top: 0,
              left: 0,
              right: 0,
              child: ExcludeSemantics(
                child: ExcludeFocus(child: IgnorePointer(child: previous)),
              ),
            ),
          ?active,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        // Real values and errors are announced immediately, even before the
        // very short incoming fade begins.
        alwaysIncludeSemantics: true,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: ExpressiveMotion.decorative(context)
                ? const Offset(0, .08)
                : Offset.zero,
            end: Offset.zero,
          ).animate(animation),
          transformHitTests: false,
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(value), child: child),
    );
    return ClipRect(
      child: animateSize
          ? AnimatedSize(
              duration: ExpressiveMotion.duration(
                context,
                ExpressiveMotion.quickSpatial,
              ),
              curve: ExpressiveMotion.spatialCurve,
              alignment: AlignmentDirectional.topStart,
              child: switched,
            )
          : switched,
    );
  }
}
