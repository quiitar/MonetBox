import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import 'theme_composition_safety.dart';

/// Immutable rendering input; no persistence, imports or platform calls.
/// Keeping this value separate avoids a cycle when expressiveTheme consumes
/// it and the resolver reuses expressiveTheme's legacy palette generation.
@immutable
final class ResolvedThemeAppearance {
  const ResolvedThemeAppearance({
    required this.colors,
    required this.appearance,
    this.background,
    this.personalization = ThemePersonalization.empty,
    this.devicePaletteUnavailable = false,
  });

  final ColorScheme colors;
  final ThemeAppearance appearance;

  /// The single conservative opacity policy shared with live rendering.
  /// Requested values stay portable; the Studio can disclose visual limits.
  ThemeCompositionSafety get composition =>
      ThemeCompositionSafety.assess(colors, appearance);

  bool get cardOpacityLimited => composition.cardOpacityLimited;
  bool get backdropLimited =>
      (background != null ||
          (colors.brightness == Brightness.dark &&
              colors.surface == Colors.black)) &&
      composition.backdropLimited;
  int get effectiveCardOpacityPermille =>
      composition.effectiveCardOpacityPermille;
  int get effectiveBackdropOpacityPermille =>
      background == null ? 0 : composition.effectiveBackdropOpacityPermille;

  /// Descriptor only. Never decode or paint unverified media; the future
  /// portable codec/cache verifies the content and stages it separately.
  final ThemeBackground? background;
  final ThemePersonalization personalization;

  /// True only when device colors were requested but the validated resolver
  /// used the portable seed instead. A usable single device accent is still
  /// available; this flag does not claim a complete native Monet palette.
  final bool devicePaletteUnavailable;

  @override
  bool operator ==(Object other) =>
      other is ResolvedThemeAppearance &&
      colors == other.colors &&
      appearance == other.appearance &&
      background == other.background &&
      personalization == other.personalization &&
      devicePaletteUnavailable == other.devicePaletteUnavailable;
  @override
  int get hashCode => Object.hash(
    colors,
    appearance,
    background,
    personalization,
    devicePaletteUnavailable,
  );
}
