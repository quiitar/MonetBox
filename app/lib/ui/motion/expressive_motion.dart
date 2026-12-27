import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../models/theme_appearance.dart';
import '../../models/theme_personalization.dart';
import '../theme/expressive_theme_extension.dart';

/// The two motion families used by the app. Spatial motion carries momentum;
/// opacity and color always use the faster, non-overshooting effects curve.
abstract final class ExpressiveMotion {
  // Immediate tactile feedback has a shorter budget than its return or a
  // container transition. Full routes/sheets keep their separate duration.
  static const pressDown = Duration(milliseconds: 95);
  static const pressSettle = Duration(milliseconds: 190);
  static const press = pressDown;
  static const effects = Duration(milliseconds: 170);
  static const quickSpatial = Duration(milliseconds: 250);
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
  static final quickSpring = SpringDescription.withDurationAndBounce(
    duration: quickSpatial,
    bounce: .12,
  );
  // Outlines morph between valid contours; bounce is reserved for scale and
  // position, not a geometry which must stay in its footprint.
  static final outlineSpring = SpringDescription.withDurationAndBounce(
    duration: quickSpatial,
    bounce: 0,
  );
  static final pressDownSpring = SpringDescription.withDurationAndBounce(
    duration: pressDown,
    bounce: 0,
  );
  static final pressSpring = SpringDescription.withDurationAndBounce(
    duration: pressSettle,
    bounce: .10,
  );

  static double contrastRatio(Color a, Color b) {
    return ExpressiveThemeExtension.contrastRatio(a, b);
  }

  /// Color and ink are one effect. A polarity change cannot be interpolated
  /// without the two luminances crossing; use an atomic role change instead.
  static bool canBlendTones(
    Color fromBackground,
    Color fromInk,
    Color toBackground,
    Color toInk,
  ) {
    final fromPolarity =
        fromBackground.computeLuminance() > fromInk.computeLuminance();
    final toPolarity =
        toBackground.computeLuminance() > toInk.computeLuminance();
    if (fromPolarity != toPolarity) return false;
    for (var i = 0; i <= 16; i++) {
      final t = i / 16;
      if (contrastRatio(
            Color.lerp(fromBackground, toBackground, t)!,
            Color.lerp(fromInk, toInk, t)!,
          ) <
          4.5) {
        return false;
      }
    }
    return true;
  }

  static ThemeMotion modeOf(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
      ? ThemeMotion.off
      : ExpressiveThemeExtension.of(context).appearance.motion;

  static bool reduce(BuildContext context, {ThemeMotionGroup? group}) =>
      modeOf(context) == ThemeMotion.off ||
      ExpressiveThemeExtension.of(context).motion(group)?.enabled == false;

  static double intensity(BuildContext context, ThemeMotionGroup group) {
    if (reduce(context, group: group)) return 0;
    final custom = ExpressiveThemeExtension.of(context).motion(group);
    final value = (custom?.intensityPermille ?? 1000) / 1000;
    return modeOf(context) == ThemeMotion.subtle ? value * .5 : value;
  }

  /// Decorative (not state-bearing) movement is absent in subtle and off.
  static bool decorative(BuildContext context, {ThemeMotionGroup? group}) =>
      modeOf(context) == ThemeMotion.normal &&
      !reduce(context, group: group) &&
      (group == null || intensity(context, group) > 0);

  /// Bounded spatial transitions cannot overshoot their parent or scrim.
  /// Match the adjustable damping of spring controllers with a softer
  /// timing curve when the platform owns the route/drag animation.
  static Curve spatialCurveFor(
    BuildContext context,
    ThemeMotionGroup group, {
    Curve baseline = spatialCurve,
  }) {
    final custom = ExpressiveThemeExtension.of(context).motion(group);
    if (custom == null) return baseline;
    final energy = custom.spatialStyle == ThemeSpatialStyle.settle
        ? 0.0
        : intensity(context, group);
    return energy >= 1 ? baseline : _BoundedSpatialCurve(baseline, energy);
  }

  static Duration scaleDuration(
    ThemeMotion mode,
    Duration value, {
    ThemeMotionCustomization? customization,
    ThemeMotionGroup? group,
    Duration? maxDuration,
  }) {
    if (mode == ThemeMotion.off || customization?.enabled == false) {
      return Duration.zero;
    }
    if (mode == ThemeMotion.normal && customization == null) return value;
    final factor =
        (mode == ThemeMotion.subtle ? .75 : 1.0) *
        (customization?.durationPermille ?? 1000) /
        1000;
    final limit =
        maxDuration?.inMilliseconds ??
        switch (group) {
          ThemeMotionGroup.press => 250,
          ThemeMotionGroup.nav ||
          ThemeMotionGroup.sheets ||
          ThemeMotionGroup.expand ||
          ThemeMotionGroup.reorder => 350,
          ThemeMotionGroup.hero => 2400,
          ThemeMotionGroup.refresh => value.inMilliseconds > 350 ? 1200 : 350,
          null => 1000000,
        };
    return Duration(
      milliseconds: (value.inMilliseconds * factor).round().clamp(0, limit),
    );
  }

  static Duration duration(
    BuildContext context,
    Duration value, {
    ThemeMotionGroup? group,
    Duration? maxDuration,
  }) => scaleDuration(
    modeOf(context),
    value,
    customization: ExpressiveThemeExtension.of(context).motion(group),
    group: group,
    maxDuration: maxDuration,
  );

  /// Adjust stiffness to the finite timing budget. Spatial settle and reduced
  /// intensity approach critical damping; semantic state updates never wait.
  static SpringDescription profileFor(
    BuildContext context,
    SpringDescription normal, {
    ThemeMotionGroup? group,
  }) {
    final mode = modeOf(context);
    final custom = ExpressiveThemeExtension.of(context).motion(group);
    if (mode != ThemeMotion.subtle && custom == null) return normal;
    final factor =
        (mode == ThemeMotion.subtle ? .75 : 1.0) *
        (custom?.durationPermille ?? 1000) /
        1000;
    final stiffness = normal.stiffness / (factor * factor);
    final critical = 2 * math.sqrt(normal.mass * stiffness);
    final originalRatio =
        (normal.damping / (2 * math.sqrt(normal.mass * normal.stiffness)))
            .clamp(0.0, 1.0);
    final amount = (custom?.intensityPermille ?? 1000) / 1000;
    final ratio =
        mode == ThemeMotion.subtle ||
            custom?.spatialStyle == ThemeSpatialStyle.settle
        ? 1.0
        : 1 - (1 - originalRatio) * amount;
    return SpringDescription(
      mass: normal.mass,
      stiffness: stiffness,
      damping: critical * ratio,
    );
  }

  /// Retarget from the current position *and* velocity, without waiting for
  /// another animation to finish. Use an unbounded controller for bounce.
  static void move(
    AnimationController controller,
    double target, {
    required bool reduceMotion,
    BuildContext? motionContext,
    ThemeMotionGroup? group,
    SpringDescription? profile,
    // Optional additional velocity at the *current* position, for a short
    // confirmation impulse without teleporting the scale or shape.
    double velocityImpulse = 0,
  }) {
    assert(target.isFinite);
    if (!target.isFinite) return;
    final position = controller.value;
    final combined =
        controller.velocity +
        velocityImpulse *
            (motionContext != null && group != null
                ? intensity(motionContext, group)
                : 1);
    final velocity = combined.isFinite ? combined : 0.0;
    if (reduceMotion ||
        (motionContext != null && reduce(motionContext, group: group)) ||
        !position.isFinite ||
        (position == target && !controller.isAnimating && velocity == 0)) {
      controller.value = target;
      return;
    }
    controller.animateWith(
      SpringSimulation(
        motionContext == null
            ? profile ?? spring
            : profileFor(motionContext, profile ?? spring, group: group),
        position,
        target,
        velocity,
        snapToEnd: true,
      ),
    );
  }
}

class _BoundedSpatialCurve extends Curve {
  const _BoundedSpatialCurve(this.baseline, this.energy);

  final Curve baseline;
  final double energy;

  @override
  double transformInternal(double t) {
    final quiet = Curves.easeInOutCubic.transform(t);
    return quiet + (baseline.transform(t) - quiet) * energy;
  }
}

/// Horizontal shared-axis navigation on Material platforms. Keeps Material
/// routes intact, so route observers, results and back handling are unchanged.
class ExpressivePageTransitionsBuilder extends PageTransitionsBuilder {
  const ExpressivePageTransitionsBuilder({
    this.motion = ThemeMotion.normal,
    this.customization,
  });

  final ThemeMotion motion;
  final ThemeMotionCustomization? customization;

  @override
  Duration get transitionDuration => ExpressiveMotion.scaleDuration(
    motion,
    ExpressiveMotion.spatial,
    customization: customization,
    group: ThemeMotionGroup.nav,
  );

  @override
  Duration get reverseTransitionDuration => ExpressiveMotion.scaleDuration(
    motion,
    ExpressiveMotion.reverse,
    customization: customization,
    group: ThemeMotionGroup.nav,
  );

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (ExpressiveMotion.reduce(context, group: ThemeMotionGroup.nav)) {
      return child;
    }
    final intensity = ExpressiveMotion.intensity(context, ThemeMotionGroup.nav);
    final sign = Directionality.of(context) == TextDirection.ltr ? 1.0 : -1.0;
    final spatial = CurveTween(
      curve: route.popGestureInProgress
          ? Curves.linear
          : ExpressiveMotion.spatialCurveFor(context, ThemeMotionGroup.nav),
    );
    return SlideTransition(
      position: secondaryAnimation.drive(
        Tween(
          begin: Offset.zero,
          end: Offset(-.045 * sign * intensity, 0),
        ).chain(spatial),
      ),
      child: SlideTransition(
        position: animation.drive(
          Tween(
            begin: Offset(.07 * sign * intensity, 0),
            end: Offset.zero,
          ).chain(spatial),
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
