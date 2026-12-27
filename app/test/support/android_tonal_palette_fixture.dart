import 'package:flutter/material.dart';

/// Synthetic but realistic wallpaper palettes formed from Material's tonal
/// role pairs. Tests do not depend on whatever wallpaper the device uses.
Map<String, Map<String, int>> androidTonalPaletteFixture(Color seed) {
  final light = ColorScheme.fromSeed(seedColor: seed);
  final dark = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.dark,
  );

  Map<String, int> accent(
    Color onLightContainer,
    Color onDark,
    Color darkContainer,
    Color lightAccent,
    Color darkAccent,
    Color lightContainer,
    Color onLight,
  ) => {
    '10': onLightContainer.toARGB32(),
    '20': onDark.toARGB32(),
    '30': darkContainer.toARGB32(),
    '40': lightAccent.toARGB32(),
    '80': darkAccent.toARGB32(),
    '90': lightContainer.toARGB32(),
    '100': onLight.toARGB32(),
  };

  return {
    'accent1': accent(
      light.onPrimaryContainer,
      dark.onPrimary,
      dark.primaryContainer,
      light.primary,
      dark.primary,
      light.primaryContainer,
      light.onPrimary,
    ),
    'accent2': accent(
      light.onSecondaryContainer,
      dark.onSecondary,
      dark.secondaryContainer,
      light.secondary,
      dark.secondary,
      light.secondaryContainer,
      light.onSecondary,
    ),
    'accent3': accent(
      light.onTertiaryContainer,
      dark.onTertiary,
      dark.tertiaryContainer,
      light.tertiary,
      dark.tertiary,
      light.tertiaryContainer,
      light.onTertiary,
    ),
    'neutral1': {
      '0': 0xff000000,
      '10': light.onSurface.toARGB32(),
      '20': light.inverseSurface.toARGB32(),
      '30': Color.lerp(light.inverseSurface, dark.onSurface, .15)!.toARGB32(),
      '80': Color.lerp(dark.onSurface, dark.onSurfaceVariant, .85)!.toARGB32(),
      '90': dark.onSurface.toARGB32(),
      '95': light.onInverseSurface.toARGB32(),
      '99': Color.lerp(light.surface, Colors.white, .5)!.toARGB32(),
      '100': 0xffffffff,
    },
    'neutral2': {
      '30': light.onSurfaceVariant.toARGB32(),
      '50': light.outline.toARGB32(),
      '60': dark.outline.toARGB32(),
      '80': dark.onSurfaceVariant.toARGB32(),
    },
  };
}
