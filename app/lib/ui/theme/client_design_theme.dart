import 'package:flutter/material.dart';

import '../../models/home_design.dart';
import '../../models/theme_appearance.dart';
import 'client_design.dart';
import 'expressive_theme_extension.dart';

/// The built-in visual systems are projections of the already accepted
/// ColorScheme. No new palette, private theme profile or networking state is
/// involved. Default and Signal keep the original Material roles verbatim.
ThemeData projectClientDesign(ThemeData base, HomeDesign rawDesign) {
  final design = rawDesign.canonical;
  if (design.isLegacy) {
    return base.copyWith(
      extensions: [...base.extensions.values, ClientDesign(design)],
    );
  }
  final colors = base.colorScheme;
  final atlas = design == HomeDesign.editorial;
  final panel = design == HomeDesign.instrument;
  final appearance = ThemeAppearance.legacy.copyWith(
    shapeFamily: panel || atlas
        ? ThemeShapeFamily.soft
        : ThemeShapeFamily.expressive,
    cornerRadiusDp: atlas
        ? 16
        : panel
        ? 20
        : 32,
    density: panel ? ThemeDensity.compact : ThemeDensity.comfortable,
    spacingDp: atlas
        ? 12
        : panel
        ? 10
        : 14,
  );
  final glyphs = ExpressiveThemeExtension(appearance: appearance);

  const formRadius = BorderRadiusDirectional.only(
    topStart: Radius.circular(28),
    topEnd: Radius.circular(12),
    bottomStart: Radius.circular(12),
    bottomEnd: Radius.circular(28),
  );
  const formButtonRadius = BorderRadiusDirectional.only(
    topStart: Radius.circular(14),
    topEnd: Radius.circular(26),
    bottomStart: Radius.circular(26),
    bottomEnd: Radius.circular(26),
  );
  final cardShape = RoundedRectangleBorder(
    borderRadius: atlas
        ? BorderRadius.zero
        : panel
        ? BorderRadius.circular(14)
        : formRadius,
    side: panel ? BorderSide(color: colors.outlineVariant) : BorderSide.none,
  );
  final fieldRadius = BorderRadius.circular(
    atlas
        ? 8
        : panel
        ? 12
        : 22,
  );
  final fieldBorder = OutlineInputBorder(borderRadius: fieldRadius);
  final controlShape = RoundedRectangleBorder(
    borderRadius: atlas
        ? BorderRadius.circular(8)
        : panel
        ? BorderRadius.circular(12)
        : formButtonRadius,
  );
  final iconShape = atlas
      ? CircleBorder(side: BorderSide(color: colors.outlineVariant))
      : RoundedRectangleBorder(
          borderRadius: panel ? BorderRadius.circular(12) : formRadius,
          side: panel
              ? BorderSide(color: colors.outlineVariant)
              : BorderSide.none,
        );
  final dialogShape = RoundedRectangleBorder(
    borderRadius: atlas
        ? BorderRadius.circular(8)
        : panel
        ? BorderRadius.circular(16)
        : formRadius,
    side: panel ? BorderSide(color: colors.outlineVariant) : BorderSide.none,
  );
  final sheetShape = RoundedRectangleBorder(
    borderRadius: atlas || panel
        ? BorderRadius.vertical(top: Radius.circular(atlas ? 8 : 16))
        : const BorderRadiusDirectional.only(
            topStart: Radius.circular(32),
            topEnd: Radius.circular(14),
          ),
  );
  TextTheme typeFor(TextTheme source) {
    TextStyle? role(
      TextStyle? style,
      double size,
      FontWeight weight,
      double tracking, {
      bool numbers = false,
    }) => style?.copyWith(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: tracking,
      fontFeatures: numbers && panel
          ? const [FontFeature.tabularFigures()]
          : null,
    );
    // Stay on the bundled Cyrillic-complete type family. Hierarchy and
    // spacing, not a second font download, give each board its own rhythm.
    return source.copyWith(
      displayLarge: role(
        source.displayLarge,
        atlas
            ? 56
            : panel
            ? 48
            : 52,
        FontWeight.w700,
        atlas ? -1.3 : -.8,
        numbers: true,
      ),
      displayMedium: role(
        source.displayMedium,
        atlas
            ? 46
            : panel
            ? 40
            : 44,
        FontWeight.w700,
        atlas ? -1 : -.6,
        numbers: true,
      ),
      headlineLarge: role(
        source.headlineLarge,
        atlas
            ? 34
            : panel
            ? 28
            : 32,
        FontWeight.w700,
        -.4,
        numbers: true,
      ),
      headlineMedium: role(
        source.headlineMedium,
        atlas
            ? 30
            : panel
            ? 24
            : 28,
        FontWeight.w600,
        -.3,
        numbers: true,
      ),
      headlineSmall: role(
        source.headlineSmall,
        atlas
            ? 27
            : panel
            ? 22
            : 26,
        FontWeight.w700,
        -.25,
      ),
      titleLarge: role(
        source.titleLarge,
        atlas
            ? 24
            : panel
            ? 20
            : 23,
        FontWeight.w700,
        -.2,
      ),
      titleMedium: role(
        source.titleMedium,
        16,
        panel ? FontWeight.w600 : FontWeight.w500,
        0,
      ),
      labelLarge: role(
        source.labelLarge,
        14,
        FontWeight.w600,
        panel ? .35 : 0,
        numbers: true,
      ),
      labelMedium: role(
        source.labelMedium,
        12,
        FontWeight.w600,
        panel ? .25 : 0,
        numbers: true,
      ),
    );
  }

  final type = typeFor(base.textTheme);
  final minimum = Size(
    48,
    panel
        ? 48
        : atlas
        ? 50
        : 56,
  );
  ButtonStyle buttons(ButtonStyle? previous) =>
      (previous ?? const ButtonStyle()).copyWith(
        shape: WidgetStatePropertyAll(controlShape),
        minimumSize: WidgetStatePropertyAll(minimum),
      );
  return base.copyWith(
    extensions: [
      ...base.extensions.values.where(
        (extension) =>
            extension is! ExpressiveThemeExtension &&
            extension is! ClientDesign,
      ),
      glyphs,
      ClientDesign(design),
    ],
    textTheme: type,
    primaryTextTheme: typeFor(base.primaryTextTheme),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: type.titleLarge?.copyWith(color: colors.onSurface),
      shape: atlas || panel
          ? Border(bottom: BorderSide(color: colors.outlineVariant))
          : const RoundedRectangleBorder(),
    ),
    cardTheme: base.cardTheme.copyWith(
      color: atlas ? colors.surface : colors.surfaceContainerLow,
      shape: cardShape,
      elevation: 0,
    ),
    listTileTheme: base.listTileTheme.copyWith(
      minTileHeight: atlas
          ? 56
          : panel
          ? 52
          : 60,
      minVerticalPadding: panel ? 4 : 8,
      shape: cardShape,
      titleTextStyle: type.titleMedium?.copyWith(color: colors.onSurface),
      subtitleTextStyle: type.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      border: fieldBorder,
      fillColor: atlas ? colors.surface : colors.surfaceContainerLow,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: buttons(base.filledButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttons(base.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: buttons(base.textButtonTheme.style),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: (base.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
        shape: WidgetStatePropertyAll(iconShape),
        minimumSize: const WidgetStatePropertyAll(Size.square(48)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(shape: controlShape),
    searchBarTheme: base.searchBarTheme.copyWith(
      backgroundColor: WidgetStatePropertyAll(
        atlas ? colors.surface : colors.surfaceContainerLow,
      ),
      shape: WidgetStatePropertyAll(controlShape),
    ),
    dialogTheme: base.dialogTheme.copyWith(shape: dialogShape),
    popupMenuTheme: base.popupMenuTheme.copyWith(shape: controlShape),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(shape: sheetShape),
    snackBarTheme: base.snackBarTheme.copyWith(shape: controlShape),
    navigationBarTheme: base.navigationBarTheme.copyWith(
      indicatorShape: controlShape,
    ),
  );
}
