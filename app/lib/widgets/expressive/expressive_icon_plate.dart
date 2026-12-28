import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/theme_appearance.dart';
import '../../models/theme_personalization.dart';
import '../../ui/theme/expressive_theme_extension.dart';
import '../../ui/theme/theme_composition_safety.dart';

/// Stable semantic palette roles, not hardcoded individual icon colors.
enum ExpressiveIconTone { primary, secondary, tertiary, neutral }

enum ExpressiveIconShape { circle, softSquare, petals, diagonal }

/// Small Material Expressive icon backing with a logical, theme-derived
/// silhouette. It adds no tap target or accessibility announcement.
class ExpressiveIconPlate extends StatelessWidget {
  const ExpressiveIconPlate({
    super.key,
    required this.icon,
    required this.tone,
    required this.shape,
  });

  final IconData icon;
  final ExpressiveIconTone tone;
  final ExpressiveIconShape shape;

  ({Color background, Color foreground}) colors(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final pair = switch (tone) {
      ExpressiveIconTone.primary =>
        dark
            ? (background: scheme.primary, foreground: scheme.onPrimary)
            : (
                background: scheme.primaryContainer,
                foreground: scheme.onPrimaryContainer,
              ),
      ExpressiveIconTone.secondary =>
        dark
            ? (background: scheme.secondary, foreground: scheme.onSecondary)
            : (
                background: scheme.secondaryContainer,
                foreground: scheme.onSecondaryContainer,
              ),
      ExpressiveIconTone.tertiary =>
        dark
            ? (background: scheme.tertiary, foreground: scheme.onTertiary)
            : (
                background: scheme.tertiaryContainer,
                foreground: scheme.onTertiaryContainer,
              ),
      ExpressiveIconTone.neutral => (
        background: scheme.surfaceContainerHighest,
        foreground: scheme.onSurface,
      ),
    };
    return ThemeCompositionSafety.contrastRatio(
              pair.background,
              pair.foreground,
            ) >=
            3
        ? pair
        : (
            background: scheme.surfaceContainerHighest,
            foreground: scheme.onSurface,
          );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ExpressiveThemeExtension.of(context);
    final family =
        tokens.component(ThemeComponentId.island)?.shapeFamily ??
        tokens.appearance.shapeFamily;
    final silhouette = family == ThemeShapeFamily.expressive
        ? shape
        : ExpressiveIconShape.softSquare;
    final pair = colors(scheme);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 38,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: silhouette == ExpressiveIconShape.petals
                  ? CustomPaint(painter: _PetalPainter(pair.background))
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: pair.background,
                        shape: silhouette == ExpressiveIconShape.circle
                            ? BoxShape.circle
                            : BoxShape.rectangle,
                        borderRadius: silhouette == ExpressiveIconShape.circle
                            ? null
                            : tokens.radius(
                                silhouette == ExpressiveIconShape.diagonal
                                    ? const BorderRadiusDirectional.only(
                                        topStart: Radius.circular(15),
                                        topEnd: Radius.circular(6),
                                        bottomStart: Radius.circular(6),
                                        bottomEnd: Radius.circular(15),
                                      ).resolve(Directionality.of(context))
                                    : BorderRadius.circular(13),
                                component: ThemeComponentId.island,
                              ),
                      ),
                    ),
            ),
            Icon(icon, size: 21, color: pair.foreground),
          ],
        ),
      ),
    );
  }
}

/// Original six-lobed small badge; never used as an interactive border.
class _PetalPainter extends CustomPainter {
  const _PetalPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide * .46;
    final center = size.center(Offset.zero);
    final path = Path();
    for (var i = 0; i <= 96; i++) {
      final angle = math.pi * 2 * i / 96 - math.pi / 2;
      final r = radius * (1 + .085 * math.cos(6 * angle));
      final p = center + Offset(math.cos(angle) * r, math.sin(angle) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PetalPainter oldDelegate) =>
      oldDelegate.color != color;
}
