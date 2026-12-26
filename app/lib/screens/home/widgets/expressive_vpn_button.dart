import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../services/haptic_service.dart';
import '../../../ui/motion/expressive_motion.dart';

/// The hero form is distinct; all its timings use the shared motion tokens.
abstract final class _VpnMotion {
  static const pressedScale = .94;
  static const lobes = 8;
}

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
  late final AnimationController _shape = AnimationController.unbounded(
    vsync: this,
    value: _scalloped ? 1 : 0,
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

  bool get _scalloped => widget.active || widget.transitioning;
  bool get _connecting => widget.transitioning && !widget.disconnecting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = ExpressiveMotion.reduce(context);
    if (_reduced == reduce) return;
    _reduced = reduce;
    if (reduce) {
      _shape.value = _scalloped ? 1 : 0;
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
    final wasConnecting = oldWidget.transitioning && !oldWidget.disconnecting;
    if ((oldWidget.active || oldWidget.transitioning) != _scalloped) {
      ExpressiveMotion.move(_shape, _scalloped ? 1 : 0, reduceMotion: reduced);
    }
    if (_connecting && !wasConnecting && !reduced) {
      _activity.repeat();
    } else if (!_connecting && wasConnecting && !reduced) {
      // A full cycle is exactly one lobe, so both endpoints are the same
      // outline. Settle to the closer one without a phase or scale jump.
      _activity.animateTo(
        _activity.value < .5 ? 0 : 1,
        duration: ExpressiveMotion.spatial,
        curve: ExpressiveMotion.effectsCurve,
      );
    }
    if (widget.active && !oldWidget.active && !reduced) {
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
    final targetBackground = widget.active
        ? colors.primary
        : _connecting
        ? colors.primaryContainer
        : widget.onPressed != null || widget.transitioning
        ? colors.secondaryContainer
        : colors.surfaceContainerHigh;
    final targetForeground = widget.active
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
                  final phase = _activity.value;
                  final breath = 1 + .024 * math.sin(phase * 2 * math.pi);
                  final geometry = _HeroOutline(
                    morph: _shape.value,
                    angle: phase * 2 * math.pi / _VpnMotion.lobes,
                  );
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
                                padding: const EdgeInsets.all(24),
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

/// Sample the squircle and radial cookie at the same angles, then interpolate
/// the radii. Linear interpolation of unrelated paths pops at shape switches.
class _HeroOutline {
  _HeroOutline({required this.morph, required this.angle});

  final double morph;
  final double angle;
  Size? _lastSize;
  Path? _lastPath;
  static const _sampleCount = 64;
  static const _step = 2 * math.pi / _sampleCount;
  static const _squirclePower = 3.4;
  static final _points = List.generate(_sampleCount, (i) {
    final theta = i * _step;
    final x = math.cos(theta);
    final y = math.sin(theta);
    final sum =
        math.pow(x.abs(), _squirclePower) + math.pow(y.abs(), _squirclePower);
    final radius = math.pow(sum, -1 / _squirclePower).toDouble();
    // d/dtheta of the polar superellipse. The endpoints' derivatives are
    // continuous, including at the four axes, so the outline is never faceted.
    final derivative =
        (-math.pow(sum, -1 / _squirclePower - 1) *
                (-y * x.sign * math.pow(x.abs(), _squirclePower - 1) +
                    x * y.sign * math.pow(y.abs(), _squirclePower - 1)))
            .toDouble();
    return (theta: theta, x: x, y: y, radius: radius, derivative: derivative);
  }, growable: false);

  Path path(Size size) {
    if (_lastSize == size && _lastPath != null) return _lastPath!;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final mix = morph.clamp(0.0, 1.0);
    final curve = [
      for (final p in _points)
        () {
          final phase = _VpnMotion.lobes * (p.theta - angle);
          final cookie = .926 + .055 * math.cos(phase);
          final cookieDerivative = -.055 * _VpnMotion.lobes * math.sin(phase);
          final r = p.radius + (cookie - p.radius) * mix;
          final dr = p.derivative + (cookieDerivative - p.derivative) * mix;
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

  bool differsFrom(_HeroOutline old) =>
      morph != old.morph || angle != old.angle;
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
