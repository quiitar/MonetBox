import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/theme_appearance.dart';

/// The same composition proof for profile resolution, Studio and live
/// rendering. It never trusts a particular wallpaper pixel or backing tile.
/// The requested portable settings stay untouched; unsafe opacity falls
/// back uniformly to an opaque card or no wallpaper.
@immutable
final class ThemeCompositionSafety {
  const ThemeCompositionSafety._({
    required this.requestedCardOpacityPermille,
    required this.requestedBackdropOpacityPermille,
    required this.effectiveCardOpacityPermille,
    required this.effectiveBackdropOpacityPermille,
  });

  final int requestedCardOpacityPermille;
  final int requestedBackdropOpacityPermille;
  final int effectiveCardOpacityPermille;
  final int effectiveBackdropOpacityPermille;

  bool get cardOpacityLimited =>
      effectiveCardOpacityPermille != requestedCardOpacityPermille;
  bool get backdropLimited =>
      effectiveBackdropOpacityPermille < requestedBackdropOpacityPermille;

  static ThemeCompositionSafety assess(
    ColorScheme colors,
    ThemeAppearance appearance,
  ) {
    final card = appearance.cardOpacityPermille;
    final backdrop = appearance.backdropOpacityPermille;
    final cardAlpha = card / 1000;
    final backdropAlpha = backdrop / 1000;
    final safeCards =
        card == 1000 ||
        cardRoles(colors).every((role) {
          if (role.a != 1) return false;
          final candidate = role.withValues(alpha: cardAlpha);
          return _readable(
            Color.alphaBlend(candidate, Colors.black),
            Color.alphaBlend(candidate, Colors.white),
            colors,
          );
        });
    final safeBackdrop =
        backdrop == 0 ||
        (colors.surface.a == 1 &&
            !(colors.brightness == Brightness.dark &&
                colors.surface == Colors.black) &&
            _readable(
              Color.alphaBlend(
                Colors.black.withValues(alpha: backdropAlpha),
                colors.surface,
              ),
              Color.alphaBlend(
                Colors.white.withValues(alpha: backdropAlpha),
                colors.surface,
              ),
              colors,
            ));
    return ThemeCompositionSafety._(
      requestedCardOpacityPermille: card,
      requestedBackdropOpacityPermille: backdrop,
      effectiveCardOpacityPermille: safeCards ? card : 1000,
      effectiveBackdropOpacityPermille: safeBackdrop ? backdrop : 0,
    );
  }

  /// Only neutral backgrounds are translucent. Accent and state roles
  /// always keep their paired opaque foreground/background tokens.
  static Iterable<Color> cardRoles(ColorScheme colors) => [
    colors.surfaceContainerLowest,
    colors.surfaceContainerLow,
    colors.surfaceContainer,
    colors.surfaceContainerHigh,
    colors.surfaceContainerHighest,
  ];

  static double contrastRatio(Color first, Color second) {
    final a = first.computeLuminance();
    final b = second.computeLuminance();
    return (math.max(a, b) + .05) / (math.min(a, b) + .05);
  }

  /// Use the same ink proof for an opaque, locally tinted Material surface.
  static bool opaqueSurfaceReadable(Color background, ColorScheme colors) =>
      background.a == 1 && _readable(background, background, colors);

  static Iterable<(Color, double)> _surfaceInks(ColorScheme colors) => [
    (colors.onSurface, 4.5),
    (colors.onSurfaceVariant, 4.5),
    (colors.primary, 4.5),
    (colors.secondary, 4.5),
    (colors.tertiary, 4.5),
    (colors.error, 4.5),
    (colors.outline, 3),
  ];

  // Each sRGB channel of a composite lies between the black and white
  // endpoints. Luminance is monotone in those channels, so contrast is
  // bounded as long as both endpoints remain on the same side of all ink.
  static bool _readable(Color low, Color high, ColorScheme colors) {
    final lowLuminance = low.computeLuminance();
    final highLuminance = high.computeLuminance();
    for (final (ink, minimum) in _surfaceInks(colors)) {
      final inkLuminance = ink.computeLuminance();
      if (ink.a != 1 ||
          (lowLuminance > inkLuminance) != (highLuminance > inkLuminance) ||
          contrastRatio(low, ink) < minimum ||
          contrastRatio(high, ink) < minimum) {
        return false;
      }
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeCompositionSafety &&
      other.requestedCardOpacityPermille == requestedCardOpacityPermille &&
      other.requestedBackdropOpacityPermille ==
          requestedBackdropOpacityPermille &&
      other.effectiveCardOpacityPermille == effectiveCardOpacityPermille &&
      other.effectiveBackdropOpacityPermille ==
          effectiveBackdropOpacityPermille;

  @override
  int get hashCode => Object.hash(
    requestedCardOpacityPermille,
    requestedBackdropOpacityPermille,
    effectiveCardOpacityPermille,
    effectiveBackdropOpacityPermille,
  );
}
