import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/theme_appearance.dart';
import '../../models/theme_personalization.dart';
import 'resolved_theme_appearance.dart';
import 'theme_composition_safety.dart';

/// Presentation-only role tokens. No resolver, storage, media or controller
/// dependency. A missing extension is the original MonetBox appearance.
@immutable
final class ExpressiveThemeExtension
    extends ThemeExtension<ExpressiveThemeExtension> {
  const ExpressiveThemeExtension({
    required this.appearance,
    this.personalization = ThemePersonalization.empty,
  }) : _resolvedColors = null,
       _composition = null;

  ExpressiveThemeExtension.forResolved(ResolvedThemeAppearance resolved)
    : appearance = resolved.appearance,
      personalization = resolved.personalization,
      _resolvedColors = resolved.colors,
      _composition = resolved.composition;

  final ColorScheme? _resolvedColors;
  final ThemeCompositionSafety? _composition;

  static const legacy = ExpressiveThemeExtension(
    appearance: ThemeAppearance.legacy,
  );

  static ExpressiveThemeExtension of(BuildContext context) =>
      Theme.of(context).extension<ExpressiveThemeExtension>() ?? legacy;

  final ThemeAppearance appearance;
  final ThemePersonalization personalization;

  ThemeComponentCustomization? component(ThemeComponentId? id) =>
      id == null ? null : personalization.components[id];

  ThemeMotionCustomization? motion(ThemeMotionGroup? group) =>
      group == null ? null : personalization.motion[group];

  @override
  ExpressiveThemeExtension copyWith({
    ThemeAppearance? appearance,
    ThemePersonalization? personalization,
  }) => ExpressiveThemeExtension(
    appearance: appearance ?? this.appearance,
    personalization: personalization ?? this.personalization,
  );

  // Discrete shape, font, density and motion preferences are a single atomic
  // role change; intermediate combinations have not passed layout/contrast.
  @override
  ExpressiveThemeExtension lerp(
    covariant ExpressiveThemeExtension? other,
    double t,
  ) => other == null || t < .5 ? this : other;

  @override
  bool operator ==(Object other) =>
      other is ExpressiveThemeExtension &&
      other.appearance == appearance &&
      other.personalization == personalization;

  @override
  int get hashCode => Object.hash(appearance, personalization);

  /// The old 28dp card, 24dp tile and 6dp seams are the baseline,
  /// not a new global radius imposed on every control.
  BorderRadius radius(BorderRadius baseline, {ThemeComponentId? component}) {
    final override = this.component(component);
    final family = override?.shapeFamily ?? appearance.shapeFamily;
    final requestedRadius = override?.cornerRadiusDp;
    final seam = override?.seamDp;
    if (requestedRadius == null &&
        seam == null &&
        family == ThemeShapeFamily.expressive &&
        appearance.cornerRadiusDp == ThemeAppearance.legacy.cornerRadiusDp) {
      return baseline;
    }

    final delta =
        (appearance.cornerRadiusDp - ThemeAppearance.legacy.cornerRadiusDp)
            .toDouble();
    final tileRadius =
        requestedRadius?.toDouble() ??
        (24 + delta).clamp(12.0, 28.0).toDouble();
    double edge(double value) {
      // A straight edge is still straight; short title/progress capsules
      // retain their identity. Only multiline title radius is configurable.
      if (value == 0 || value >= 100) return value;
      if (value <= 8) {
        if (seam != null) return seam.toDouble();
        return switch (family) {
          ThemeShapeFamily.expressive =>
            (value + delta / 4).clamp(4.0, 12.0).toDouble(),
          ThemeShapeFamily.soft =>
            (tileRadius * .5).clamp(value, tileRadius).toDouble(),
          ThemeShapeFamily.rounded => tileRadius,
        };
      }
      final familyDelta = switch (family) {
        ThemeShapeFamily.expressive => 0.0,
        ThemeShapeFamily.soft => -3.0,
        ThemeShapeFamily.rounded => 4.0,
      };
      return requestedRadius?.toDouble() ??
          (value + delta + familyDelta).clamp(8.0, 32.0).toDouble();
    }

    Radius corner(Radius value) =>
        Radius.elliptical(edge(value.x), edge(value.y));
    return BorderRadius.only(
      topLeft: corner(baseline.topLeft),
      topRight: corner(baseline.topRight),
      bottomLeft: corner(baseline.bottomLeft),
      bottomRight: corner(baseline.bottomRight),
    );
  }

  RoundedRectangleBorder shape(
    BorderRadius baseline, {
    ThemeComponentId? component,
  }) => RoundedRectangleBorder(
    borderRadius: radius(baseline, component: component),
  );

  /// Density adjusts intentional row rhythm, never font scale/hit-test width.
  double rowMinHeight(double baseline, {ThemeComponentId? component}) =>
      math.max(
        48,
        this.component(component)?.minRowHeightDp?.toDouble() ??
            (baseline +
                switch (appearance.density) {
                  ThemeDensity.compact => -8,
                  ThemeDensity.comfortable => 0,
                  ThemeDensity.spacious => 8,
                }),
      );

  double spacing(double baseline, {double? max, ThemeComponentId? component}) {
    if (baseline <= 0) return baseline;
    final override = this.component(component)?.gapDp?.toDouble();
    return (override ??
            baseline * appearance.spacingDp / ThemeAppearance.legacy.spacingDp)
        .clamp(0.0, max ?? (override ?? baseline * 2))
        .toDouble();
  }

  double padding(double baseline, {double? max, ThemeComponentId? component}) {
    final override = this.component(component)?.paddingDp?.toDouble();
    if (override == null && baseline <= 0) return baseline;
    return (override ?? spacing(baseline))
        .clamp(0.0, max ?? (override ?? baseline * 2))
        .toDouble();
  }

  double verticalPadding(
    double baseline, {
    double? max,
    ThemeComponentId? component,
  }) {
    final override = this.component(component)?.paddingDp?.toDouble();
    final adjustment = switch (appearance.density) {
      ThemeDensity.compact => -2.0,
      ThemeDensity.comfortable => 0.0,
      ThemeDensity.spacious => 4.0,
    };
    final scaled = override ?? (spacing(baseline) + adjustment);
    return scaled.clamp(2.0, max ?? (override ?? baseline * 2 + 4)).toDouble();
  }

  String? labelOverride(BuildContext context, ThemeLabelId id) {
    final locale = switch (Localizations.maybeLocaleOf(context)?.languageCode) {
      'en' => ThemeLabelLocale.en,
      'ru' => ThemeLabelLocale.ru,
      'zh' => ThemeLabelLocale.zh,
      _ => null,
    };
    return locale == null ? null : personalization.labelOverride(id, locale);
  }

  /// Preserve whole words and the requested system type scale. If a cosmetic
  /// caption cannot fit in a particular responsive control, retain its
  /// canonical visible text instead of clipping or splitting its long word.
  static bool labelFits(
    BuildContext context,
    String label,
    TextStyle? style,
    double width, {
    int maxLines = 3,
  }) {
    if (width <= 0) return false;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: maxLines,
    )..layout(maxWidth: width);
    final fits =
        !painter.didExceedMaxLines && painter.minIntrinsicWidth <= width + .5;
    painter.dispose();
    return fits;
  }

  String labelForWidth(
    BuildContext context,
    ThemeLabelId id,
    String canonical,
    TextStyle? style,
    double width, {
    int maxLines = 3,
  }) {
    if (id.requiresVisibleCanonical) return canonical;
    final alias = labelOverride(context, id);
    return alias != null &&
            labelFits(context, alias, style, width, maxLines: maxLines)
        ? alias
        : canonical;
  }

  FontWeight weight(FontWeight baseline) =>
      appearance.emphasis == ThemeEmphasis.strong &&
          baseline.value < FontWeight.w700.value
      ? FontWeight(math.min(baseline.value + 100, FontWeight.w700.value))
      : baseline;

  double get requestedBackdropOpacity =>
      appearance.backdropOpacityPermille / 1000;

  double get requestedCardOpacity => appearance.cardOpacityPermille / 1000;

  static double contrastRatio(Color first, Color second) =>
      ThemeCompositionSafety.contrastRatio(first, second);

  /// Usually computed once by the factory from the atomically resolved
  /// palette. If a widget overrides its local colors, recheck those actual
  /// colors rather than reusing a proof for a different background.
  ThemeCompositionSafety compositionFor(ColorScheme colors) =>
      _composition != null && colors == _resolvedColors
      ? _composition
      : ThemeCompositionSafety.assess(colors, appearance);

  Color cardSurface(ColorScheme colors, Color role) {
    if (requestedCardOpacity == 1 ||
        role.a != 1 ||
        !ThemeCompositionSafety.cardRoles(colors).contains(role)) {
      return role;
    }
    final alpha = compositionFor(colors).effectiveCardOpacityPermille / 1000;
    return alpha == 1 ? role : role.withValues(alpha: alpha);
  }

  /// Materialless-inspired semantic tint, applied only to opaque neutral
  /// surfaces. User-selected transparency and the resolved text contrast win.
  Color tintedCardSurface(ColorScheme colors, Color role, Color? accent) {
    final base = cardSurface(colors, role);
    if (accent == null ||
        requestedCardOpacity != 1 ||
        !ThemeCompositionSafety.cardRoles(colors).contains(role)) {
      return base;
    }
    final strength = colors.brightness == Brightness.dark ? .11 : .14;
    for (final amount in [strength, strength / 2, strength / 4]) {
      final blended = Color.lerp(role, accent, amount)!;
      if (ThemeCompositionSafety.opaqueSurfaceReadable(blended, colors)) {
        return blended;
      }
    }
    return base;
  }

  double safeBackdropOpacity(ColorScheme colors) =>
      compositionFor(colors).effectiveBackdropOpacityPermille / 1000;
}
