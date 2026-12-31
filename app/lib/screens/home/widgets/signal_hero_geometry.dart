import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Six authored knots with matching incoming/outgoing tangents. The boundary
/// has no sharp joins; all poses share topology, so an interrupted connection
/// animates from its actual contour rather than jumping to a preset.
typedef _Knot = ({Offset point, Offset tangent});

const List<_Knot> _idle = [
  (point: Offset(.026, .51), tangent: Offset(.0, -.19)),
  (point: Offset(.245, .12), tangent: Offset(.13, -.014)),
  (point: Offset(.745, .085), tangent: Offset(.145, .01)),
  (point: Offset(.974, .45), tangent: Offset(.0, .20)),
  (point: Offset(.76, .895), tangent: Offset(-.13, .008)),
  (point: Offset(.245, .875), tangent: Offset(-.14, -.008)),
];
const List<_Knot> _starting = [
  (point: Offset(.034, .58), tangent: Offset(.0, -.18)),
  (point: Offset(.255, .17), tangent: Offset(.145, -.025)),
  (point: Offset(.78, .075), tangent: Offset(.14, -.005)),
  (point: Offset(.975, .385), tangent: Offset(.0, .20)),
  (point: Offset(.75, .925), tangent: Offset(-.14, .0)),
  (point: Offset(.24, .855), tangent: Offset(-.145, -.03)),
];
const List<_Knot> _connected = [
  (point: Offset(.026, .54), tangent: Offset(.0, -.205)),
  (point: Offset(.235, .18), tangent: Offset(.142, .004)),
  (point: Offset(.79, .062), tangent: Offset(.14, -.006)),
  (point: Offset(.976, .36), tangent: Offset(.0, .21)),
  (point: Offset(.765, .94), tangent: Offset(-.145, -.003)),
  (point: Offset(.235, .825), tangent: Offset(-.136, -.018)),
];
const List<_Knot> _stopping = [
  (point: Offset(.035, .46), tangent: Offset(.0, -.205)),
  (point: Offset(.24, .08), tangent: Offset(.145, -.007)),
  (point: Offset(.745, .14), tangent: Offset(.14, .015)),
  (point: Offset(.966, .525), tangent: Offset(.0, .195)),
  (point: Offset(.745, .885), tangent: Offset(-.13, .004)),
  (point: Offset(.245, .925), tangent: Offset(-.14, -.006)),
];

/// Geometry only; it knows nothing about VPN actions or native state. The
/// caller supplies the same re-targetable stage mix as the original hero.
class SignalHeroGeometry {
  const SignalHeroGeometry({
    required this.starting,
    required this.connected,
    required this.stopping,
    required this.energy,
    required this.direction,
  });

  final double starting;
  final double connected;
  final double stopping;
  final double energy;
  final TextDirection direction;

  Path path(Size size, double phase, {double scale = 1}) {
    final angle = phase * 2 * math.pi;
    // Phase-shifted shoulders make a smooth, organic wave. Only the contour
    // moves: the accessible hit rectangle, glyph and label stay fixed.
    final amplitude = energy.clamp(0, 1);
    final wave =
        (.80 * math.sin(angle) + .20 * math.sin(2 * angle)) * amplitude;
    final second =
        (.84 * math.cos(angle) + .16 * math.cos(2 * angle)) * amplitude;
    final counter =
        (.80 * math.sin(angle + math.pi / 3) +
            .20 * math.sin(2 * angle + math.pi / 3)) *
        amplitude;
    final breath = [
      Offset(.003 * second, .018 * wave),
      Offset(.012 * second, .058 * wave),
      Offset(.012 * wave, -.042 * counter),
      Offset(.004 * second, -.030 * wave),
      Offset(-.014 * second, -.045 * wave),
      Offset(-.010 * counter, .055 * counter),
    ];
    Offset mix(Offset a, Offset b, Offset c, Offset d) =>
        a + (b - a) * starting + (c - a) * connected + (d - a) * stopping;

    Offset transform(Offset value, {bool tangent = false}) {
      final rtl = direction == TextDirection.rtl;
      if (tangent) {
        return Offset(
          (rtl ? -value.dx : value.dx) * size.width * scale,
          value.dy * size.height * scale,
        );
      }
      final x = rtl ? 1 - value.dx : value.dx;
      return Offset(
        (.5 + (x - .5) * scale) * size.width,
        (.5 + (value.dy - .5) * scale) * size.height,
      );
    }

    final knots = [
      for (var i = 0; i < _idle.length; i++)
        (
          point: transform(
            mix(
                  _idle[i].point,
                  _starting[i].point,
                  _connected[i].point,
                  _stopping[i].point,
                ) +
                breath[i],
          ),
          tangent: transform(
            mix(
              _idle[i].tangent,
              _starting[i].tangent,
              _connected[i].tangent,
              _stopping[i].tangent,
            ),
            tangent: true,
          ),
        ),
    ];
    final path = Path()..moveTo(knots.first.point.dx, knots.first.point.dy);
    for (var i = 0; i < knots.length; i++) {
      final current = knots[i];
      final next = knots[(i + 1) % knots.length];
      final c1 = current.point + current.tangent;
      final c2 = next.point - next.tangent;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, next.point.dx, next.point.dy);
    }
    return path..close();
  }

  bool differsFrom(SignalHeroGeometry old) =>
      starting != old.starting ||
      connected != old.connected ||
      stopping != old.stopping ||
      energy != old.energy ||
      direction != old.direction;
}

/// Animation ticks invalidate only this painter, not the whole widget tree.
/// Short native-stage morphs still use the common hero's animation controller.
class SignalHeroPainter extends CustomPainter {
  SignalHeroPainter({
    required this.geometry,
    required this.phase,
    required this.background,
    required this.ink,
    required this.scale,
  }) : super(repaint: phase);

  final SignalHeroGeometry geometry;
  final ValueListenable<double> phase;
  final Color background;
  final Color ink;
  final double scale;

  Path outline(Size size) => geometry.path(size, phase.value, scale: scale);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(outline(size), Paint()..color = background);
  }

  @override
  bool shouldRepaint(SignalHeroPainter oldDelegate) =>
      geometry.differsFrom(oldDelegate.geometry) ||
      !identical(phase, oldDelegate.phase) ||
      background != oldDelegate.background ||
      scale != oldDelegate.scale;
}

/// Contour-matched ink state layer with an invariant rectangular action
/// target. The path is sampled from the same current phase as the paint.
class SignalHeroInkBorder extends ShapeBorder {
  const SignalHeroInkBorder(this.painter);
  final SignalHeroPainter painter;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      painter.outline(rect.size).shift(rect.topLeft);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}
