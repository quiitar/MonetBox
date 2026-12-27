import 'package:flutter/material.dart';

/// Original brand seed retained for existing installations and old backups.
const Color kAppSeedColor = Color(0xFFC6531B);

/// Stable names are persisted in appearance settings and workspace backups.
/// The seed generates Material accent roles; neutral surfaces use a shared
/// scale so changing the accent never paints the entire interface that hue.
enum AccentPreset {
  copper(kAppSeedColor),
  ocean(Color(0xFF2277A3)),
  forest(Color(0xFF3B8066)),
  iris(Color(0xFF6155BE)),
  rose(Color(0xFFA64C77)),
  slate(Color(0xFF62666E));

  const AccentPreset(this.seed);

  final Color seed;

  static AccentPreset fromWire(String? value) => AccentPreset.values.firstWhere(
    (preset) => preset.name == value,
    orElse: () => AccentPreset.copper,
  );
}

/// Wallpaper colors take precedence only when explicitly selected and valid.
/// An unavailable wallpaper keeps the chosen manual palette as the fallback.
Color appThemeSeed({
  required bool dynamicColor,
  Color? systemAccent,
  AccentPreset preset = AccentPreset.copper,
}) => dynamicColor && systemAccent != null && systemAccent.a == 1
    ? systemAccent
    : preset.seed;
