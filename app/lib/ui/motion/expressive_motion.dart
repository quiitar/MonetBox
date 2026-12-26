import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// The two motion families used by the app. Spatial motion carries momentum;
/// opacity and color always use the faster, non-overshooting effects curve.
abstract final class ExpressiveMotion {
  static const press = Duration(milliseconds: 170);
  static const effects = Duration(milliseconds: 190);
  static const spatial = Duration(milliseconds: 320);
  static const reverse = Duration(milliseconds: 260);
  static const refreshTurn = Duration(milliseconds: 950);
  static const activity = Duration(milliseconds: 2400);

  static const effectsCurve = Curves.easeOutCubic;

  /// Spring-like but bounded: route positions, sizes and opacity must not
  /// render beyond their layout bounds (for example above a sheet's scrim).
  static const spatialCurve = Cubic(.20, .79, .24, 1);

  static final spring = SpringDescription.withDurationAndBounce(
    duration: spatial,
    bounce: .12,
  );
  static final pressSpring = SpringDescription.withDurationAndBounce(
    duration: press,
    bounce: .10,
  );

  static bool reduce(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration duration(BuildContext context, Duration value) =>
      reduce(context) ? Duration.zero : value;

  /// Retarget from the current position *and* velocity, without waiting for
  /// another animation to finish. Use an unbounded controller for bounce.
  static void move(
    AnimationController controller,
    double target, {
    required bool reduceMotion,
    SpringDescription? profile,
  }) {
    if (reduceMotion ||
        (controller.value == target && !controller.isAnimating)) {
      controller.value = target;
      return;
    }
    controller.animateWith(
      SpringSimulation(
        profile ?? spring,
        controller.value,
        target,
        controller.velocity,
        snapToEnd: true,
      ),
    );
  }
}

/// Horizontal shared-axis navigation on Material platforms. Keeps Material
/// routes intact, so route observers, results and back handling are unchanged.
class ExpressivePageTransitionsBuilder extends PageTransitionsBuilder {
  const ExpressivePageTransitionsBuilder();

  @override
  Duration get transitionDuration => ExpressiveMotion.spatial;

  @override
  Duration get reverseTransitionDuration => ExpressiveMotion.reverse;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (ExpressiveMotion.reduce(context)) return child;
    final sign = Directionality.of(context) == TextDirection.ltr ? 1.0 : -1.0;
    final spatial = CurveTween(
      curve: route.popGestureInProgress
          ? Curves.linear
          : ExpressiveMotion.spatialCurve,
    );
    return SlideTransition(
      position: secondaryAnimation.drive(
        Tween(begin: Offset.zero, end: Offset(-.045 * sign, 0)).chain(spatial),
      ),
      child: SlideTransition(
        position: animation.drive(
          Tween(begin: Offset(.07 * sign, 0), end: Offset.zero).chain(spatial),
        ),
        child: FadeTransition(
          opacity: animation.drive(
            CurveTween(
              curve: const Interval(
                0,
                .8,
                curve: ExpressiveMotion.effectsCurve,
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
