import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../services/haptic_service.dart';
import '../../../ui/motion/expressive_motion.dart';

/// The hero form is distinct; all its timings use the shared motion tokens.
abstract final class _VpnMotion {
  static const pressedScale = .94;
  static const lobes = 8;
  static const waypointAt = .55;
}

enum _HeroStage { idle, starting, connected, stopping }

typedef _ShapeMix = ({double triangle, double flower, double square});

_ShapeMix _poseFor(_HeroStage stage) => (
  triangle: stage == _HeroStage.starting ? 1.0 : 0.0,
  flower: stage == _HeroStage.connected ? 1.0 : 0.0,
  square: stage == _HeroStage.stopping ? 1.0 : 0.0,
);

_ShapeMix _mixPoses(_ShapeMix a, _ShapeMix b, double t) => (
  triangle: a.triangle + (b.triangle - a.triangle) * t,
  flower: a.flower + (b.flower - a.flower) * t,
  square: a.square + (b.square - a.square) * t,
);

class ExpressiveVpnButton extends StatefulWidget {
  const ExpressiveVpnButton({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.transitioning,
    required this.onPressed,
    this.disconnecting = false,
  });

  final String label;
  final IconData icon;
  final bool active;
  final bool transitioning;
  final bool disconnecting;
  final VoidCallback? onPressed;

  @override
  State<ExpressiveVpnButton> createState() => _ExpressiveVpnButtonState();
}

class _ExpressiveVpnButtonState extends State<ExpressiveVpnButton>
    with TickerProviderStateMixin {
  late _HeroStage _targetStage = _stageFor(widget);
  late _ShapeMix _from = _poseFor(_targetStage);
  _ShapeMix? _waypoint;
  late final AnimationController _shape = AnimationController(
    vsync: this,
    value: 1,
    duration: ExpressiveMotion.quickSpatial,
  );
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final AnimationController _activity = AnimationController(
    vsync: this,
    duration: ExpressiveMotion.activity,
  );
  late final AnimationController _confirmation = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final Listenable _motion = Listenable.merge([
    _shape,
    _press,
    _activity,
    _confirmation,
  ]);
  bool? _reduced;
  bool _pressed = false;
  int? _pointer;
  Offset? _pointerOrigin;

  _HeroStage _stageFor(ExpressiveVpnButton button) {
    if (button.transitioning && button.disconnecting) {
      return _HeroStage.stopping;
    }
    if (button.active) return _HeroStage.connected;
    return button.transitioning ? _HeroStage.starting : _HeroStage.idle;
  }

  bool get _connecting => _stageFor(widget) == _HeroStage.starting;

  _ShapeMix get _currentMix {
    final target = _poseFor(_targetStage);
    final t = _shape.value;
    if (t >= 1) return target;
    final via = _waypoint;
    final curve = ExpressiveMotion.spatialCurve;
    if (via == null) return _mixPoses(_from, target, curve.transform(t));
    const split = _VpnMotion.waypointAt;
    if (t <= split) {
      return _mixPoses(_from, via, curve.transform(t / split));
    }
    return _mixPoses(via, target, curve.transform((t - split) / (1 - split)));
  }

  void _retarget(_HeroStage next, {required bool reduced}) {
    // Sample the painted contour before changing the destination. A native
    // status can interrupt either leg, including before its first frame.
    final current = _currentMix;
    final previous = _targetStage;
    _targetStage = next;
    _from = current;
    _waypoint = null;
    if (reduced) {
      _shape.value = 1;
      return;
    }
    if (next == _HeroStage.connected &&
        (previous == _HeroStage.idle || previous == _HeroStage.starting) &&
        current.triangle < .97 &&
        current.flower < .5) {
      _waypoint = _poseFor(_HeroStage.starting);
    } else if (next == _HeroStage.idle &&
        (previous == _HeroStage.connected || previous == _HeroStage.stopping) &&
        current.square < .97) {
      _waypoint = _poseFor(_HeroStage.stopping);
    }
    _shape.duration = _waypoint == null
        ? ExpressiveMotion.quickSpatial
        : ExpressiveMotion.spatial;
    _shape.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = ExpressiveMotion.reduce(context);
    if (_reduced == reduce) return;
    _reduced = reduce;
    if (reduce) {
      _retarget(_stageFor(widget), reduced: true);
      _press.value = 1;
      _confirmation.value = 1;
      _activity.reset();
    } else if (_connecting) {
      _activity.repeat();
    }
  }

  @override
  void didUpdateWidget(ExpressiveVpnButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduced = _reduced ?? false;
    final wasConnecting = _stageFor(oldWidget) == _HeroStage.starting;
    final next = _stageFor(widget);
    if (_targetStage != next) _retarget(next, reduced: reduced);
    if (_connecting && !wasConnecting && !reduced) {
      _activity.repeat();
    } else if (!_connecting && wasConnecting && !reduced) {
      // Both endpoints are the same breath. Finish without a phase jump;
      // the connected and stopped outlines themselves never rotate.
      _activity.animateTo(
        _activity.value < .5 ? 0 : 1,
        duration: ExpressiveMotion.spatial,
        curve: ExpressiveMotion.effectsCurve,
      );
    }
    if (next == _HeroStage.connected && !oldWidget.active && !reduced) {
      // Deliver a small confirmation impulse into the existing physical
      // position rather than assigning a visible overshoot on one frame.
      ExpressiveMotion.move(
        _confirmation,
        1,
        reduceMotion: false,
        profile: ExpressiveMotion.quickSpring,
        velocityImpulse: 1.25,
      );
    }
    if (widget.onPressed == null && _pressed) {
      _pointer = null;
      _pointerOrigin = null;
      _setPressed(false);
    }
  }

  void _pointerDown(PointerDownEvent event) {
    if (widget.onPressed == null ||
        _pointer != null ||
        event.buttons & kPrimaryButton == 0) {
      return;
    }
    _pointer = event.pointer;
    _pointerOrigin = event.position;
    _setPressed(true);
  }

  void _pointerMove(PointerMoveEvent event) {
    if (_pointer == event.pointer &&
        (event.position - _pointerOrigin!).distance > kTouchSlop) {
      _pointerEnd(event);
    }
  }

  void _pointerEnd(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    _pointerOrigin = null;
    _setPressed(false);
  }

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    _pressed = pressed;
    if (pressed) {
      HapticService.I.onVpnHeroPress();
    }
    if (pressed && !(_reduced ?? false)) {
      ExpressiveMotion.move(
        _press,
        _VpnMotion.pressedScale,
        reduceMotion: false,
        profile: ExpressiveMotion.pressDownSpring,
      );
    } else {
      ExpressiveMotion.move(
        _press,
        1,
        reduceMotion: _reduced ?? false,
        profile: ExpressiveMotion.pressSpring,
      );
    }
  }

  @override
  void dispose() {
    _shape.dispose();
    _press.dispose();
    _activity.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final connected = _stageFor(widget) == _HeroStage.connected;
    final targetBackground = connected
        ? colors.primary
        : _connecting
        ? colors.primaryContainer
        : widget.onPressed != null || widget.transitioning
        ? colors.secondaryContainer
        : colors.surfaceContainerHigh;
    final targetForeground = connected
        ? colors.onPrimary
        : _connecting
        ? colors.onPrimaryContainer
        : widget.onPressed != null || widget.transitioning
        ? colors.onSecondaryContainer
        : colors.onSurfaceVariant;
    final time = ExpressiveMotion.duration(context, ExpressiveMotion.effects);
    final reduced = ExpressiveMotion.reduce(context);
    final content = TweenAnimationBuilder<Color?>(
      key: ValueKey(reduced),
      duration: time,
      tween: ColorTween(end: targetForeground),
      curve: ExpressiveMotion.effectsCurve,
      builder: (context, foreground, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: time,
            child: Icon(
              widget.icon,
              key: ValueKey(widget.icon),
              color: foreground,
              size: 48,
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: _HeroLabel(
              value: widget.label,
              style: (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
                color: foreground,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    return SizedBox.square(
      key: const ValueKey('expressive-vpn-button'),
      dimension: 180,
      child: Semantics(
        label: widget.label,
        button: true,
        enabled: widget.onPressed != null,
        child: RepaintBoundary(
          child: Listener(
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerEnd,
            onPointerCancel: _pointerEnd,
            child: TweenAnimationBuilder<Color?>(
              key: ValueKey(reduced),
              tween: ColorTween(end: targetBackground),
              curve: ExpressiveMotion.effectsCurve,
              duration: time,
              child: content,
              builder: (context, background, content) => AnimatedBuilder(
                animation: _motion,
                child: content,
                builder: (context, content) {
                  final mix = _currentMix;
                  // Low-amplitude anticipation is tied to the pending shape,
                  // not a fake connected or progress animation.
                  final breath =
                      1 +
                      .016 *
                          mix.triangle *
                          math.sin(_activity.value * 2 * math.pi);
                  final geometry = _HeroOutline(mix: mix);
                  return Transform.scale(
                    key: const ValueKey('vpn-hero-motion-transform'),
                    scale: _press.value * breath * _confirmation.value,
                    transformHitTests: false,
                    child: CustomPaint(
                      painter: _VpnShapePainter(geometry, background!),
                      child: ClipPath(
                        clipper: _VpnClipper(geometry),
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            onTap: widget.onPressed,
                            enableFeedback: false,
                            child: Center(
                              child: Padding(
                                // Keep content inside the triangle's straight
                                // sides at the largest normal system scales.
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                  vertical: 24,
                                ),
                                child: ExcludeSemantics(child: content),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Use the system scale whenever it fits. On very large fonts, keep words
/// intact and fit the whole label into its space below the icon rather than
/// letting a wrapping paragraph overflow the fixed-size shape.
class _HeroLabel extends StatelessWidget {
  const _HeroLabel({required this.value, required this.style});

  final String value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final direction = Directionality.of(context);
      final scaler = MediaQuery.textScalerOf(context);
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: direction,
        textScaler: scaler,
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      final width = math.max(limits.maxWidth, painter.minIntrinsicWidth + 1);
      painter.dispose();
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Text(value, textAlign: TextAlign.center, style: style),
        ),
      );
    },
  );
}

/// All four original geometric silhouettes share the same polar sampling and
/// derivatives. This makes path interpolation continuous (even if native
/// statuses interrupt it) and keeps each contour smooth instead of faceted.
typedef _Polar = ({double radius, double derivative});

class _HeroOutline {
  _HeroOutline({required this.mix});

  final _ShapeMix mix;
  Size? _lastSize;
  Path? _lastPath;
  static const _sampleCount = 96;
  static const _step = 2 * math.pi / _sampleCount;
  static const _circle = .98;

  /// A convex equilateral triangle rounded by a circular offset: three true
  /// straight sides joining smooth circular corners. Unlike a three-lobe sine
  /// wave the sides never pinch inward. Compute the outermost intersection of
  /// a radial ray with a corner disk or offset side and its derivative.
  static _Polar _triangle(double theta) {
    const vertex = .46;
    const rounding = .52;
    var outer = 0.0;
    var derivative = 0.0;
    for (var i = 0; i < 3; i++) {
      final angle = theta - i * 2 * math.pi / 3;
      final along = vertex * math.cos(angle);
      final root = math.sqrt(
        rounding * rounding - vertex * vertex + along * along,
      );
      final candidate = along + root;
      if (candidate > outer) {
        outer = candidate;
        derivative = -vertex * math.sin(angle) * (1 + along / root);
      }

      // Outward side normal halfway between neighboring vertex directions.
      final normalAngle = angle - math.pi / 3;
      final normal = math.cos(normalAngle);
      if (normal <= 0) continue;
      final side = (vertex / 2 + rounding) / normal;
      final projection = side * math.sin(normalAngle);
      if (projection.abs() <= vertex * math.sqrt(3) / 2 && side > outer) {
        outer = side;
        derivative = side * math.tan(normalAngle);
      }
    }
    return (radius: outer, derivative: derivative);
  }

  /// A soft, nearly square superellipse with broad, flat sides for release.
  static _Polar _square(double x, double y) {
    const power = 4.2;
    const extent = .91;
    final sum = math.pow(x.abs(), power) + math.pow(y.abs(), power);
    final radius = math.pow(sum, -1 / power).toDouble() * extent;
    final derivative =
        (-math.pow(sum, -1 / power - 1) *
                (-y * x.sign * math.pow(x.abs(), power - 1) +
                    x * y.sign * math.pow(y.abs(), power - 1)))
            .toDouble() *
        extent;
    return (radius: radius, derivative: derivative);
  }

  static final _points = List.generate(_sampleCount, (i) {
    final theta = i * _step;
    final x = math.cos(theta);
    final y = math.sin(theta);
    final phase = _VpnMotion.lobes * theta;
    return (
      x: x,
      y: y,
      triangle: _triangle(theta),
      flower: (
        radius: .926 + .055 * math.cos(phase),
        derivative: -.055 * _VpnMotion.lobes * math.sin(phase),
      ),
      square: _square(x, y),
    );
  }, growable: false);

  Path path(Size size) {
    if (_lastSize == size && _lastPath != null) return _lastPath!;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final curve = [
      for (final p in _points)
        () {
          final r =
              _circle +
              mix.triangle * (p.triangle.radius - _circle) +
              mix.flower * (p.flower.radius - _circle) +
              mix.square * (p.square.radius - _circle);
          final dr =
              mix.triangle * p.triangle.derivative +
              mix.flower * p.flower.derivative +
              mix.square * p.square.derivative;
          return (
            point: center + Offset(r * p.x, r * p.y) * radius,
            tangent:
                Offset(dr * p.x - r * p.y, dr * p.y + r * p.x) *
                (radius * _step / 3),
          );
        }(),
    ];
    final path = Path()..moveTo(curve.first.point.dx, curve.first.point.dy);
    for (var i = 0; i < curve.length; i++) {
      final current = curve[i];
      final next = curve[(i + 1) % curve.length];
      final control1 = current.point + current.tangent;
      final control2 = next.point - next.tangent;
      path.cubicTo(
        control1.dx,
        control1.dy,
        control2.dx,
        control2.dy,
        next.point.dx,
        next.point.dy,
      );
    }
    _lastSize = size;
    return _lastPath = path..close();
  }

  bool differsFrom(_HeroOutline old) => mix != old.mix;
}

class _VpnShapePainter extends CustomPainter {
  const _VpnShapePainter(this.geometry, this.background);

  final _HeroOutline geometry;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPath(geometry.path(size), Paint()..color = background);

  @override
  bool shouldRepaint(_VpnShapePainter oldDelegate) =>
      background != oldDelegate.background ||
      geometry.differsFrom(oldDelegate.geometry);
}

class _VpnClipper extends CustomClipper<Path> {
  const _VpnClipper(this.geometry);
  final _HeroOutline geometry;

  @override
  Path getClip(Size size) => geometry.path(size);

  @override
  bool shouldReclip(_VpnClipper oldClipper) =>
      geometry.differsFrom(oldClipper.geometry);
}
