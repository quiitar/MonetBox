import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../../models/theme_appearance.dart';
import '../../models/theme_personalization.dart';
import '../../services/android_tonal_palettes.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../ui/theme/expressive_theme_extension.dart';
import '../../ui/theme/resolved_theme_appearance.dart';
import '../app_theme_seed.dart';

export '../../services/android_tonal_palettes.dart' show AndroidTonalPalettes;

enum ExpressiveAppearance { system, light, dark, amoled }

const expressiveCardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(28)),
);

TextStyle? metricStyle(TextStyle? base) => base?.copyWith(
  fontFeatures: const [FontFeature.tabularFigures()],
  fontWeight: FontWeight.w500,
);

/// Native ListTile animates its inherited text color independently of the
/// surface. Supply just the current semantic ink to a child Text, retaining
/// the tile's native typography, scaling, focus and ripple.
TextStyle expressiveListTileInk(
  BuildContext context, {
  bool supporting = false,
  bool onSecondaryContainer = false,
}) {
  final colors = Theme.of(context).colorScheme;
  return TextStyle(
    color: onSecondaryContainer
        ? colors.onSecondaryContainer
        : supporting
        ? colors.onSurfaceVariant
        : colors.onSurface,
  );
}

/// Fixed Material role scale with one deliberately quiet, Cyrillic-complete
/// family. Device font scaling is applied normally by Flutter.
TextTheme _instrumentType(TextTheme base, ExpressiveThemeExtension tokens) {
  TextStyle? role(
    TextStyle? style,
    FontWeight weight,
    double height, {
    double spacing = 0,
  }) => style?.copyWith(
    fontWeight: tokens.weight(weight),
    height: height,
    letterSpacing: spacing,
  );
  return base.copyWith(
    displayLarge: role(base.displayLarge, FontWeight.w500, 1.10, spacing: -.8),
    displayMedium: role(
      base.displayMedium,
      FontWeight.w500,
      1.12,
      spacing: -.5,
    ),
    displaySmall: role(base.displaySmall, FontWeight.w600, 1.15, spacing: -.4),
    headlineLarge: role(
      base.headlineLarge,
      FontWeight.w600,
      1.18,
      spacing: -.4,
    ),
    headlineMedium: role(
      base.headlineMedium,
      FontWeight.w600,
      1.20,
      spacing: -.3,
    ),
    headlineSmall: role(
      base.headlineSmall,
      FontWeight.w600,
      1.20,
      spacing: -.2,
    ),
    titleLarge: role(base.titleLarge, FontWeight.w600, 1.20, spacing: -.15),
    titleMedium: role(base.titleMedium, FontWeight.w500, 1.35),
    titleSmall: role(base.titleSmall, FontWeight.w500, 1.35),
    bodyLarge: role(base.bodyLarge, FontWeight.w400, 1.38),
    bodyMedium: role(base.bodyMedium, FontWeight.w400, 1.40),
    bodySmall: role(base.bodySmall, FontWeight.w400, 1.40),
    labelLarge: role(base.labelLarge, FontWeight.w500, 1.25),
    labelMedium: role(base.labelMedium, FontWeight.w500, 1.30),
    labelSmall: role(base.labelSmall, FontWeight.w500, 1.30),
  );
}

/// Quiet, low-chroma fallback neutrals shared by all manual accent presets.
/// Wallpaper palettes instead use their actual Android neutral roles.
ColorScheme _neutralFallback(ColorScheme base, {required bool amoled}) {
  if (base.brightness == Brightness.light) {
    return base.copyWith(
      surface: const Color(0xFFFBFAF9),
      surfaceDim: const Color(0xFFDEDCD8),
      surfaceBright: Colors.white,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF5F4F2),
      surfaceContainer: const Color(0xFFEFEDEA),
      surfaceContainerHigh: const Color(0xFFE9E7E4),
      surfaceContainerHighest: const Color(0xFFE1DFDC),
      onSurface: const Color(0xFF1D1D1D),
      onSurfaceVariant: const Color(0xFF454745),
      outline: const Color(0xFF757773),
      outlineVariant: const Color(0xFFC8C8C3),
      inverseSurface: const Color(0xFF292B2B),
      onInverseSurface: const Color(0xFFF5F4F2),
    );
  }
  final surface = amoled ? Colors.black : const Color(0xFF131414);
  return base.copyWith(
    surface: surface,
    surfaceDim: surface,
    surfaceBright: const Color(0xFF363838),
    surfaceContainerLowest: amoled ? Colors.black : const Color(0xFF0D0E0E),
    surfaceContainerLow: amoled
        ? const Color(0xFF111212)
        : const Color(0xFF1B1C1C),
    surfaceContainer: amoled
        ? const Color(0xFF181919)
        : const Color(0xFF212323),
    surfaceContainerHigh: amoled
        ? const Color(0xFF222424)
        : const Color(0xFF292B2B),
    surfaceContainerHighest: amoled
        ? const Color(0xFF2B2D2D)
        : const Color(0xFF343636),
    onSurface: const Color(0xFFE8E8E4),
    onSurfaceVariant: const Color(0xFFC5C6C1),
    outline: const Color(0xFF939691),
    outlineVariant: const Color(0xFF474A47),
    inverseSurface: const Color(0xFFE8E8E4),
    onInverseSurface: const Color(0xFF292B2B),
  );
}

/// The shared service has already checked that every required tone exists
/// and is opaque. Never take individual roles from an incomplete palette.
ColorScheme _monetScheme(
  ColorScheme base,
  AndroidTonalPalettes palettes, {
  required bool amoled,
}) {
  final dark = base.brightness == Brightness.dark;
  Color tone(String palette, int value) => Color(palettes[palette]!['$value']!);
  Color mixed(String palette, int a, int b, double fraction) =>
      Color.lerp(tone(palette, a), tone(palette, b), fraction)!;

  return base.copyWith(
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
    surfaceDim: dark
        ? amoled
              ? Colors.black
              : mixed('neutral1', 0, 10, .6)
        : mixed('neutral1', 80, 90, .7),
    surfaceBright: dark
        ? mixed('neutral1', 20, 30, .4)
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
}

/// Structure and opacity alone don't guarantee an accessible wallpaper
/// palette on every Android derivative. Validate the pairings in both modes
/// before accepting it: preserving all its native tones or none, not a hybrid
/// that could combine one palette's ink with another palette's surface.
bool _readableMonet(ColorScheme c) {
  bool readable(Color a, Color b, double minimum) {
    final first = a.computeLuminance();
    final second = b.computeLuminance();
    final ratio = first >= second
        ? (first + .05) / (second + .05)
        : (second + .05) / (first + .05);
    return ratio >= minimum;
  }

  for (final (background, foreground) in [
    (c.primary, c.onPrimary),
    (c.primaryContainer, c.onPrimaryContainer),
    (c.secondary, c.onSecondary),
    (c.secondaryContainer, c.onSecondaryContainer),
    (c.tertiary, c.onTertiary),
    (c.tertiaryContainer, c.onTertiaryContainer),
    (c.primaryFixed, c.onPrimaryFixed),
    (c.primaryFixedDim, c.onPrimaryFixed),
    (c.primaryFixed, c.onPrimaryFixedVariant),
    (c.primaryFixedDim, c.onPrimaryFixedVariant),
    (c.secondaryFixed, c.onSecondaryFixed),
    (c.secondaryFixedDim, c.onSecondaryFixed),
    (c.secondaryFixed, c.onSecondaryFixedVariant),
    (c.secondaryFixedDim, c.onSecondaryFixedVariant),
    (c.tertiaryFixed, c.onTertiaryFixed),
    (c.tertiaryFixedDim, c.onTertiaryFixed),
    (c.tertiaryFixed, c.onTertiaryFixedVariant),
    (c.tertiaryFixedDim, c.onTertiaryFixedVariant),
    (c.inverseSurface, c.onInverseSurface),
    (c.inverseSurface, c.inversePrimary),
  ]) {
    if (!readable(background, foreground, 4.5)) return false;
  }
  for (final surface in [
    c.surface,
    c.surfaceDim,
    c.surfaceBright,
    c.surfaceContainerLowest,
    c.surfaceContainerLow,
    c.surfaceContainer,
    c.surfaceContainerHigh,
    c.surfaceContainerHighest,
  ]) {
    if (!readable(surface, c.onSurface, 4.5) ||
        !readable(surface, c.onSurfaceVariant, 4.5) ||
        !readable(surface, c.primary, 3) ||
        !readable(surface, c.outline, 3)) {
      return false;
    }
  }
  return true;
}

/// A native palette is offered only when all its semantic pairs are
/// usable in light, dark and true-black modes. A valid independent system
/// accent is still available when a complete palette fails this check.
AndroidTonalPalettes? acceptedAndroidTonalPalettes(Object? payload) {
  final palettes = normalizeAndroidTonalPalettes(payload);
  if (palettes == null) return null;
  const light = ColorScheme.light();
  const dark = ColorScheme.dark();
  if (!_readableMonet(_monetScheme(light, palettes, amoled: false)) ||
      !_readableMonet(_monetScheme(dark, palettes, amoled: false)) ||
      !_readableMonet(_monetScheme(dark, palettes, amoled: true))) {
    return null;
  }
  return palettes;
}

ThemeData expressiveTheme({
  required Brightness brightness,
  AndroidTonalPalettes? palettes,
  Color seed = kAppSeedColor,
  bool amoled = false,
  ResolvedThemeAppearance? resolved,
}) {
  // The resolver calls this factory for the baseline palette. Import only
  // its data object; resolving a profile here would create a dependency cycle.
  final style = resolved == null
      ? ExpressiveThemeExtension.legacy
      : ExpressiveThemeExtension.forResolved(resolved);
  final ColorScheme scheme;
  if (resolved != null) {
    scheme = resolved.colors;
  } else {
    final base = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      // The fallback accents share one muted hue. Expressive geometry and
      // motion remain the personality, rather than a saturated screen.
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    final validPalettes = acceptedAndroidTonalPalettes(palettes);
    scheme = validPalettes == null
        ? _neutralFallback(base, amoled: amoled)
        : _monetScheme(base, validPalettes, amoled: amoled);
  }
  final theme = ThemeData(
    useMaterial3: true,
    fontFamily: style.appearance.font == ThemeFont.system ? null : 'Onest',
    extensions: resolved == null ? null : [style],
    fontFamilyFallback: const [
      'Roboto',
      'Noto Sans',
      'Noto Sans CJK SC',
      'Noto Color Emoji',
    ],
    splashFactory: InkRipple.splashFactory,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
  );
  final type = _instrumentType(theme.textTheme, style);
  final customDensity =
      style.appearance.density != ThemeDensity.comfortable ||
      style.appearance.spacingDp != ThemeAppearance.legacy.spacingDp;
  final customShape =
      style.appearance.shapeFamily != ThemeShapeFamily.expressive ||
      style.appearance.cornerRadiusDp != ThemeAppearance.legacy.cornerRadiusDp;
  final buttonStyle = customDensity || customShape
      ? ButtonStyle(
          minimumSize: customDensity
              ? WidgetStatePropertyAll(Size(48, style.rowMinHeight(48)))
              : null,
          shape: customShape
              ? WidgetStatePropertyAll(style.shape(BorderRadius.circular(24)))
              : null,
        )
      : null;
  return theme.copyWith(
    filledButtonTheme: buttonStyle == null
        ? null
        : FilledButtonThemeData(style: buttonStyle),
    outlinedButtonTheme: buttonStyle == null
        ? null
        : OutlinedButtonThemeData(style: buttonStyle),
    textButtonTheme: buttonStyle == null
        ? null
        : TextButtonThemeData(style: buttonStyle),
    textTheme: type,
    primaryTextTheme: _instrumentType(theme.primaryTextTheme, style),
    listTileTheme: ListTileThemeData(
      minTileHeight: customDensity ? style.rowMinHeight(56) : null,
      minVerticalPadding: customDensity ? style.verticalPadding(4) : null,
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: type.titleMedium,
      subtitleTextStyle: type.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    // A shared tonal field applies to full-screen editors and inline forms.
    // Field-level decorations, validation and native focus state keep their
    // own authority; Material resolves the focus/error outline from roles.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: style.radius(BorderRadius.circular(18)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
      titleTextStyle: type.titleLarge?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: style.cardSurface(scheme, scheme.surfaceContainerLow),
      elevation: 0,
      shape: style.shape(
        expressiveCardShape.borderRadius as BorderRadius,
        component: ThemeComponentId.card,
      ),
      margin: style.component(ThemeComponentId.card)?.gapDp == null
          ? null
          : EdgeInsets.all(style.spacing(4, component: ThemeComponentId.card)),
    ),
    pageTransitionsTheme:
        style.appearance.motion == ThemeMotion.normal &&
            style.motion(ThemeMotionGroup.nav) == null
        ? const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: _AccessiblePredictiveBackTransitions(),
              TargetPlatform.fuchsia: ExpressivePageTransitionsBuilder(),
              TargetPlatform.linux: ExpressivePageTransitionsBuilder(),
              TargetPlatform.windows: ExpressivePageTransitionsBuilder(),
              TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
              TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
            },
          )
        : PageTransitionsTheme(
            builders: {
              TargetPlatform.android: _AccessiblePredictiveBackTransitions(
                motion: style.appearance.motion,
                customization: style.motion(ThemeMotionGroup.nav),
              ),
              for (final platform in [
                TargetPlatform.fuchsia,
                TargetPlatform.linux,
                TargetPlatform.windows,
              ])
                platform: ExpressivePageTransitionsBuilder(
                  motion: style.appearance.motion,
                  customization: style.motion(ThemeMotionGroup.nav),
                ),
              TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
              TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
            },
          ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: type.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
      ),
      actionTextColor: scheme.inversePrimary,
      shape: style.shape(
        const BorderRadius.all(Radius.circular(24)),
        component: ThemeComponentId.snack,
      ),
    ),
    // Stock Material controls used by deeper editors share the same palette
    // and shape vocabulary as the new primary shell.
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: style.shape(BorderRadius.circular(28)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: style.shape(BorderRadius.circular(18)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      modalBackgroundColor: scheme.surfaceContainerLow,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: .55),
      shape: style.shape(
        const BorderRadius.vertical(top: Radius.circular(28)),
        component: ThemeComponentId.sheet,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
    ),
  );
}

/// Preserve the Android platform's back gesture detector rather than imitating
/// predictive back with an ordinary slide. Reduced motion still changes the
/// route, without adding a visual transition to the system gesture.
class _AccessiblePredictiveBackTransitions
    extends PredictiveBackPageTransitionsBuilder {
  const _AccessiblePredictiveBackTransitions({
    this.motion = ThemeMotion.normal,
    this.customization,
  });

  final ThemeMotion motion;
  final ThemeMotionCustomization? customization;

  @override
  Duration get transitionDuration => ExpressiveMotion.scaleDuration(
    motion,
    super.transitionDuration,
    customization: customization,
    group: ThemeMotionGroup.nav,
  );

  @override
  Duration get reverseTransitionDuration => ExpressiveMotion.scaleDuration(
    motion,
    super.reverseTransitionDuration,
    customization: customization,
    group: ThemeMotionGroup.nav,
  );

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (ExpressiveMotion.reduce(context, group: ThemeMotionGroup.nav)) {
      return child;
    }
    return super.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
