import 'package:flutter/material.dart';

import '../models/node_warning.dart';

/// §206 — единый источник theme-aware цветов для всех плашек/предупреждений
/// в приложении. Раньше каждая плашка хардкодила `Colors.amber.shadeXXX`, что
/// ломалось в тёмной теме (светлый текст на светлом amber-фоне нечитаем). Здесь
/// цвета деривятся из семантических токенов `ColorScheme` — Material сам держит
/// контраст в light/dark. Любая новая плашка должна брать цвета отсюда, а не
/// заводить свои `Colors.*`.
///
/// `app_banner.dart` (home) использует тот же принцип через `ColorScheme`
/// напрямую — этот модуль выносит его в переиспользуемый helper для остальных
/// экранов (DNS settings, resolver picker, stats и т.д.).
enum BannerSeverity { info, warning, error, success }

/// Набор согласованных цветов одной плашки: фон, рамка, основной текст/иконка,
/// и цвет для action-кнопок (чуть ярче на тёмном фоне).
class BannerColors {
  const BannerColors({
    required this.background,
    required this.border,
    required this.foreground,
    required this.action,
  });

  final Color background;
  final Color border;
  final Color foreground;
  final Color action;
}

/// Возвращает theme-aware цвета для заданной severity.
///
/// Semantic colors stay inside the current Material palette (including Monet).
/// Error retains the error role; warnings have an explicit warning icon and
/// use the tertiary role, and success uses the primary role. Status is never
/// communicated by hue alone.
BannerColors bannerColors(BuildContext context, BannerSeverity severity) {
  final cs = Theme.of(context).colorScheme;
  final (background, foreground) = switch (severity) {
    BannerSeverity.info => (cs.secondaryContainer, cs.onSecondaryContainer),
    BannerSeverity.error => (cs.errorContainer, cs.onErrorContainer),
    BannerSeverity.warning => (cs.tertiaryContainer, cs.onTertiaryContainer),
    BannerSeverity.success => (cs.primaryContainer, cs.onPrimaryContainer),
  };
  return BannerColors(
    background: background,
    border: foreground.withValues(alpha: .35),
    foreground: foreground,
    action: foreground,
  );
}

/// Icon on a normal surface: use the matching semantic accent.
Color bannerIconColor(BuildContext context, BannerSeverity severity) {
  final cs = Theme.of(context).colorScheme;
  return switch (severity) {
    BannerSeverity.info => cs.secondary,
    BannerSeverity.error => cs.error,
    BannerSeverity.warning => cs.tertiary,
    BannerSeverity.success => cs.primary,
  };
}

Color hintTextColor(BuildContext context) =>
    Theme.of(context).colorScheme.tertiary;

(Color, IconData) warningSeverityStyle(BuildContext context,
    WarningSeverity severity) {
  final cs = Theme.of(context).colorScheme;
  return switch (severity) {
    WarningSeverity.error => (cs.error, Icons.error_outline),
    WarningSeverity.warning => (cs.tertiary, Icons.warning_amber),
    WarningSeverity.info => (cs.secondary, Icons.info_outline),
  };
}

/// Цвет значка ⓘ info-пометки узла в списках ([NodeInfoBadge]) и точки на
/// вкладке Diagnostics при одних info (задача 791 ч. 4): приглушённый, не
/// цвет уровня — info не требует действия.
Color nodeInfoMarkColor(BuildContext context) =>
    Theme.of(context).colorScheme.onSurfaceVariant;

/// Цвет уровня без значка — для мест, где иконка своя (шапка подписки).
Color warningSeverityColor(BuildContext context, WarningSeverity severity) =>
    warningSeverityStyle(context, severity).$1;
