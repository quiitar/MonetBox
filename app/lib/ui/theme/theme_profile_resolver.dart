import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../widgets/expressive/expressive_theme.dart';
import 'resolved_theme_appearance.dart';
import 'theme_composition_safety.dart';

export 'resolved_theme_appearance.dart';

Color _opaqueRgb(int rgb) => Color(0xff000000 | rgb);

double themeContrastRatio(Color a, Color b) =>
    ThemeCompositionSafety.contrastRatio(a, b);

void _requireContrast(Color background, Color foreground, double minimum) {
  ThemeWire.require(
    background.a == 1 &&
        foreground.a == 1 &&
        themeContrastRatio(background, foreground) >= minimum,
    'theme: resolved color contrast below required threshold',
  );
}

List<Color> _surfaces(ColorScheme colors) => [
  colors.surface,
  colors.surfaceDim,
  colors.surfaceBright,
  colors.surfaceContainerLowest,
  colors.surfaceContainerLow,
  colors.surfaceContainer,
  colors.surfaceContainerHigh,
  colors.surfaceContainerHighest,
];

List<Color> _surfaceInk(ColorScheme colors) => [
  colors.onSurface,
  colors.onSurfaceVariant,
  colors.primary,
  colors.secondary,
  colors.tertiary,
  colors.error,
];

/// Validate the final ColorScheme, including roles not explicitly supplied in
/// a profile. Stroke-only outline is a 3:1 role; the portable contract checks
/// explicit outline overrides at 4.5:1 against every supplied surface.
/// Do not apply this stricter new-profile gate to a user with no active
/// custom profile: preserve their existing appearance byte-for-byte.
void validateThemePalette(ColorScheme colors, {bool amoled = false}) {
  if (amoled) {
    ThemeWire.require(
      colors.brightness == Brightness.dark &&
          colors.surface == Colors.black &&
          colors.surfaceDim == Colors.black &&
          colors.surfaceContainerLowest == Colors.black,
      'theme: AMOLED must remain true black',
    );
  }
  for (final (background, foreground) in [
    (colors.primary, colors.onPrimary),
    (colors.primaryContainer, colors.onPrimaryContainer),
    (colors.secondary, colors.onSecondary),
    (colors.secondaryContainer, colors.onSecondaryContainer),
    (colors.tertiary, colors.onTertiary),
    (colors.tertiaryContainer, colors.onTertiaryContainer),
    (colors.error, colors.onError),
    (colors.errorContainer, colors.onErrorContainer),
    (colors.inverseSurface, colors.onInverseSurface),
    (colors.inverseSurface, colors.inversePrimary),
    (colors.primaryFixed, colors.onPrimaryFixed),
    (colors.primaryFixedDim, colors.onPrimaryFixed),
    (colors.primaryFixed, colors.onPrimaryFixedVariant),
    (colors.primaryFixedDim, colors.onPrimaryFixedVariant),
    (colors.secondaryFixed, colors.onSecondaryFixed),
    (colors.secondaryFixedDim, colors.onSecondaryFixed),
    (colors.secondaryFixed, colors.onSecondaryFixedVariant),
    (colors.secondaryFixedDim, colors.onSecondaryFixedVariant),
    (colors.tertiaryFixed, colors.onTertiaryFixed),
    (colors.tertiaryFixedDim, colors.onTertiaryFixed),
    (colors.tertiaryFixed, colors.onTertiaryFixedVariant),
    (colors.tertiaryFixedDim, colors.onTertiaryFixedVariant),
  ]) {
    _requireContrast(background, foreground, 4.5);
  }
  for (final surface in _surfaces(colors)) {
    for (final foreground in _surfaceInk(colors)) {
      _requireContrast(surface, foreground, 4.5);
    }
    _requireContrast(surface, colors.outline, 3);
  }
}

/// Composite a surface's *background only*, not the card or its glyphs.
/// The backing must be the actual opaque painted background after any scrim;
/// media/rendering owners must call this with the final palette when composing
/// a partially transparent surface, and recheck state layers separately.
Color composeThemeCardSurface({
  required Color card,
  required Color backing,
  required int opacityPermille,
  required Iterable<Color> foregrounds,
  double minimumContrast = 4.5,
}) {
  ThemeWire.bounded(opacityPermille, 900, 1000, 'cardOpacityPermille');
  ThemeWire.require(
    card.a == 1 && backing.a == 1,
    'theme: expected opaque backing',
  );
  ThemeWire.require(
    minimumContrast.isFinite && minimumContrast >= 3 && minimumContrast <= 21,
    'theme: invalid contrast threshold',
  );
  final result = Color.alphaBlend(
    card.withValues(alpha: opacityPermille / 1000),
    backing,
  );
  for (final ink in foregrounds) {
    _requireContrast(result, ink, minimumContrast);
  }
  return result;
}

ColorScheme _applyRoles(
  ColorScheme base,
  ThemeVariant variant, {
  required bool amoled,
}) {
  final roles = variant.roles;
  Color? role(String name) =>
      roles.containsKey(name) ? _opaqueRgb(roles[name]!) : null;
  final surfaceGroup = roles.containsKey('surface');
  final dark = base.brightness == Brightness.dark;
  // The surface group does not expose surfaceDim/surfaceBright on the wire.
  // Derive these from the chosen scale, not unrelated old fallback neutrals.
  final dim = amoled
      ? Colors.black
      : surfaceGroup
      ? role(dark ? 'surfaceContainerLowest' : 'surfaceContainerHighest')
      : null;
  final bright = surfaceGroup
      ? role(dark ? 'surfaceContainerHighest' : 'surfaceContainerLowest')
      : null;
  return base.copyWith(
    primary: role('primary'),
    onPrimary: role('onPrimary'),
    primaryContainer: role('primaryContainer'),
    onPrimaryContainer: role('onPrimaryContainer'),
    secondary: role('secondary'),
    onSecondary: role('onSecondary'),
    secondaryContainer: role('secondaryContainer'),
    onSecondaryContainer: role('onSecondaryContainer'),
    tertiary: role('tertiary'),
    onTertiary: role('onTertiary'),
    tertiaryContainer: role('tertiaryContainer'),
    onTertiaryContainer: role('onTertiaryContainer'),
    surface: amoled ? Colors.black : role('surface'),
    surfaceContainerLowest: amoled
        ? Colors.black
        : role('surfaceContainerLowest'),
    surfaceContainerLow: role('surfaceContainerLow'),
    surfaceContainer: role('surfaceContainer'),
    surfaceContainerHigh: role('surfaceContainerHigh'),
    surfaceContainerHighest: role('surfaceContainerHighest'),
    surfaceDim: dim,
    surfaceBright: bright,
    onSurface: role('onSurface'),
    onSurfaceVariant: role('onSurfaceVariant'),
    outline: role('outline'),
  );
}

/// Resolve one brightness mode without reading or mutating preferences,
/// requesting platform data, fetching media or applying a profile. The caller
/// chooses the effective brightness and supplies already available device
/// palette data. If a dynamic palette is unavailable/unsuitable, try its
/// valid single accent, then the profile's own stored fallback seed.
///
/// A missing AMOLED variant derives from dark, forces true black and never
/// exposes dark's backdrop. Explicit incompatible roles are rejected, not
/// silently changed. The result only carries a background descriptor; import
/// integrity/decode is still the separate portable media owner's responsibility.
ResolvedThemeAppearance resolveThemeProfile(
  ThemeProfile profile, {
  required Brightness brightness,
  bool amoled = false,
  AndroidTonalPalettes? devicePalettes,
  Color? deviceAccent,
}) {
  ThemeWire.require(
    !amoled || brightness == Brightness.dark,
    'theme: AMOLED requires dark brightness',
  );
  final variant = brightness == Brightness.light
      ? profile.light
      : amoled
      ? profile.amoled ?? profile.dark
      : profile.dark;
  final background = amoled ? null : variant.background;
  final fallback = _opaqueRgb(variant.seed);

  ResolvedThemeAppearance resolve(
    Color seed,
    AndroidTonalPalettes? palette, {
    bool devicePaletteUnavailable = false,
  }) {
    final base = expressiveTheme(
      brightness: brightness,
      seed: seed,
      palettes: palette,
      amoled: amoled,
    ).colorScheme;
    final resolved = _applyRoles(base, variant, amoled: amoled);
    validateThemePalette(resolved, amoled: amoled);
    // Transparency may be limited by the actual palette, rather than
    // invalidating an otherwise readable appearance. The immutable result
    // reports this exact limit to both Studio and the rendering factory.
    return ResolvedThemeAppearance(
      colors: resolved,
      appearance: profile.appearance,
      background: background,
      personalization: profile.personalization,
      devicePaletteUnavailable: devicePaletteUnavailable,
    );
  }

  if (variant.source == ThemeColorSource.device) {
    final validAccent = deviceAccent != null && deviceAccent.a == 1
        ? deviceAccent
        : null;
    final accepted = acceptedAndroidTonalPalettes(devicePalettes);
    if (accepted != null) {
      try {
        return resolve(validAccent ?? fallback, accepted);
      } on ThemeProfileFormatException {
        // The stricter Studio opaque semantic-role gate may reject a palette
        // from the device. Try a coherent seed.
      }
    }
    if (validAccent != null) {
      try {
        return resolve(validAccent, null);
      } on ThemeProfileFormatException {
        // Use the portable fallback, never a partial dynamic palette.
      }
    }
  }
  return resolve(
    fallback,
    null,
    devicePaletteUnavailable: variant.source == ThemeColorSource.device,
  );
}
