import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../../ui/motion/expressive_motion.dart';
import '../app_theme_seed.dart';

enum ExpressiveAppearance { system, light, dark, amoled }

typedef AndroidTonalPalettes = Map<String, Map<String, int>>;

const expressiveCardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(28)),
);

TextStyle? metricStyle(TextStyle? base) => base?.copyWith(
  fontFeatures: const [FontFeature.tabularFigures()],
  fontWeight: FontWeight.w700,
);

ThemeData expressiveTheme({
  required Brightness brightness,
  AndroidTonalPalettes? palettes,
  Color seed = kAppSeedColor,
  bool amoled = false,
}) {
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    // The fallback accents share one muted brand hue. The Expressive
    // appearance comes from shape, type and motion, not clashing accent hues.
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
  Color? tone(String palette, int value) {
    final argb = palettes?[palette]?['$value'];
    return argb == null ? null : Color(argb & 0xFFFFFFFF);
  }

  Color? mixed(String palette, int a, int b, double fraction) {
    final first = tone(palette, a);
    final second = tone(palette, b);
    return first == null || second == null
        ? null
        : Color.lerp(first, second, fraction);
  }

  final scheme = base.copyWith(
    primary: tone('accent1', dark ? 80 : 40),
    onPrimary: tone('accent1', dark ? 20 : 100),
    primaryContainer: tone('accent1', dark ? 30 : 90),
    onPrimaryContainer: tone('accent1', dark ? 90 : 10),
    inversePrimary: tone('accent1', dark ? 40 : 80),
    surfaceTint: tone('accent1', dark ? 80 : 40),
    primaryFixed: tone('accent1', 90),
    primaryFixedDim: tone('accent1', 80),
    onPrimaryFixed: tone('accent1', 10),
    onPrimaryFixedVariant: tone('accent1', 30),
    secondary: tone('accent2', dark ? 80 : 40),
    onSecondary: tone('accent2', dark ? 20 : 100),
    secondaryContainer: tone('accent2', dark ? 30 : 90),
    onSecondaryContainer: tone('accent2', dark ? 90 : 10),
    secondaryFixed: tone('accent2', 90),
    secondaryFixedDim: tone('accent2', 80),
    onSecondaryFixed: tone('accent2', 10),
    onSecondaryFixedVariant: tone('accent2', 30),
    tertiary: tone('accent3', dark ? 80 : 40),
    onTertiary: tone('accent3', dark ? 20 : 100),
    tertiaryContainer: tone('accent3', dark ? 30 : 90),
    onTertiaryContainer: tone('accent3', dark ? 90 : 10),
    tertiaryFixed: tone('accent3', 90),
    tertiaryFixedDim: tone('accent3', 80),
    onTertiaryFixed: tone('accent3', 10),
    onTertiaryFixedVariant: tone('accent3', 30),
    surface: dark && amoled
        ? Colors.black
        : dark
        ? mixed('neutral1', 0, 10, .6)
        : mixed('neutral1', 95, 99, .75),
    onSurface: tone('neutral1', dark ? 90 : 10),
    surfaceContainerLowest: dark && amoled
        ? Colors.black
        : dark
        ? mixed('neutral1', 0, 10, .4)
        : tone('neutral1', 100),
    surfaceContainerLow: dark
        ? tone('neutral1', 10)
        : mixed('neutral1', 95, 99, .25),
    surfaceContainer: dark
        ? mixed('neutral1', 10, 20, .2)
        : mixed('neutral1', 90, 95, .8),
    surfaceContainerHigh: dark
        ? mixed('neutral1', 10, 20, .7)
        : mixed('neutral1', 90, 95, .4),
    surfaceContainerHighest: dark
        ? mixed('neutral1', 20, 30, .2)
        : tone('neutral1', 90),
    onSurfaceVariant: tone('neutral2', dark ? 80 : 30),
    outline: tone('neutral2', dark ? 60 : 50),
    outlineVariant: tone('neutral2', dark ? 30 : 80),
    inverseSurface: tone('neutral1', dark ? 90 : 20),
    onInverseSurface: tone('neutral1', dark ? 20 : 95),
  );
  final theme = ThemeData(
    useMaterial3: true,
    splashFactory: InkRipple.splashFactory,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
  );
  return theme.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
      titleTextStyle: theme.textTheme.headlineSmall?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w800,
        letterSpacing: -.5,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      shape: expressiveCardShape,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ExpressivePageTransitionsBuilder(),
        TargetPlatform.fuchsia: ExpressivePageTransitionsBuilder(),
        TargetPlatform.linux: ExpressivePageTransitionsBuilder(),
        TargetPlatform.windows: ExpressivePageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
      ),
      actionTextColor: scheme.inversePrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      modalBackgroundColor: scheme.surfaceContainerLow,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: .55),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
    ),
  );
}
