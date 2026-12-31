import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/home_design.dart';
import '../../../models/theme_personalization.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/expressive_theme_extension.dart';

/// Layout of already-resolved dashboard content. This widget owns no state,
/// tap handlers, tunnel decisions or feedback. The legacy dashboard does not
/// use it; the same accepted VPN action is supplied to every new design.
class ClientHomeComposition extends StatelessWidget {
  const ClientHomeComposition({
    required this.design,
    required this.viewport,
    required this.status,
    required this.heroBuilder,
    required this.uptime,
    required this.setupHeading,
    required this.setupGuide,
    required this.notices,
    required this.recovery,
    required this.routeHeader,
    required this.route,
    required this.telemetry,
    required this.secondaryNotices,
    super.key,
  }) : assert(design != HomeDesign.standard && design != HomeDesign.signal);

  final HomeDesign design;
  final BoxConstraints viewport;
  final Widget status;
  final Widget Function(double diameter) heroBuilder;
  final Widget? uptime;
  final Widget? setupHeading;
  final Widget? setupGuide;
  final Widget? notices;
  final Widget? recovery;
  final Widget? routeHeader;
  final Widget? route;
  final Widget? telemetry;
  final Widget? secondaryNotices;

  static bool startAligned(HomeDesign design) => design != HomeDesign.obsidian;

  static TextStyle? statusStyle(
    ThemeData theme,
    HomeDesign design, {
    required bool largeText,
  }) {
    if (largeText) return theme.textTheme.titleLarge;
    return switch (design) {
      HomeDesign.editorial => theme.textTheme.displayMedium,
      HomeDesign.compact => theme.textTheme.titleLarge,
      HomeDesign.instrument => theme.textTheme.headlineMedium,
      HomeDesign.mosaic => theme.textTheme.headlineSmall,
      HomeDesign.prism => theme.textTheme.displaySmall,
      HomeDesign.obsidian => theme.textTheme.headlineLarge,
      _ => theme.textTheme.headlineMedium,
    };
  }

  static TextStyle? clockStyle(
    ThemeData theme,
    HomeDesign design, {
    required bool largeText,
  }) {
    if (largeText) return theme.textTheme.titleMedium;
    return design == HomeDesign.instrument
        ? theme.textTheme.headlineMedium
        : theme.textTheme.titleLarge;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = math.max(0.0, math.min(viewport.maxWidth, 520.0) - 32);
    final scaled = MediaQuery.textScalerOf(context).scale(16);
    final roomy = width >= 340 && scaled <= 19.2;
    // Reserve room against every accepted or pending localized action instead
    // of the current caption. A tunnel transition never changes this layout.
    final labels = [
      for (final key in [
        'Connect',
        'Disconnect',
        'Add server',
        'Cancel',
        'Wait',
        'Stopping…',
      ])
        getLocalText.s(key),
    ];
    final captionStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: ExpressiveThemeExtension.of(context).weight(FontWeight.w600),
    );
    // Match the Mosaic CTA's 10dp padding and Obsidian's 16dp padding
    // per side, plus a small rounding margin. Mosaic also has its 14dp
    // outer panel padding on each side.
    const mosaicCaptionInset = 22.0;
    const obsidianCaptionInset = 34.0;
    final mosaicLabelWidth = (width - 8) * 4 / 9 - 28 - mosaicCaptionInset;
    final horizontal =
        roomy &&
        (design == HomeDesign.compact ||
            (design == HomeDesign.mosaic &&
                labels.every(
                  (label) => ExpressiveThemeExtension.labelFits(
                    context,
                    label,
                    captionStyle,
                    mosaicLabelWidth,
                    maxLines: 1,
                  ),
                )));

    double obsidianDiameter() {
      var minimum = scaled > 22 ? 196.0 : 156.0;
      for (final label in labels) {
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: DefaultTextStyle.of(context).style.merge(captionStyle),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout();
        minimum = math.max(
          minimum,
          painter.minIntrinsicWidth.ceilToDouble() + obsidianCaptionInset,
        );
        painter.dispose();
      }
      return math.max(roomy ? 214.0 : 156.0, minimum).clamp(156.0, 224.0);
    }

    // Keep the action in the same placement and size as native state changes.
    // On a very short viewport, Prism uses an inline action before the route
    // instead of a fixed footer which could obscure the scrollable content.
    final lowerPrism = design == HomeDesign.prism && viewport.maxHeight >= 420;
    final diameter = switch (design) {
      HomeDesign.editorial => roomy ? 160.0 : 132.0,
      HomeDesign.compact => horizontal ? 108.0 : 116.0,
      HomeDesign.instrument => roomy ? 150.0 : 124.0,
      HomeDesign.mosaic => horizontal ? 100.0 : 116.0,
      HomeDesign.prism => lowerPrism ? 104.0 : 120.0,
      HomeDesign.obsidian => obsidianDiameter(),
      _ => 148.0,
    };
    final hero = heroBuilder(math.min(diameter, width));
    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (setupHeading != null) ...[setupHeading!, const SizedBox(height: 8)],
        status,
        if (uptime != null) ...[const SizedBox(height: 4), uptime!],
      ],
    );
    Widget panel(Widget child, {bool secondary = false, double radius = 20}) =>
        DecoratedBox(
          decoration: BoxDecoration(
            color: secondary
                ? colors.surfaceContainerHigh
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Padding(padding: const EdgeInsets.all(14), child: child),
        );

    Widget telemetrySection() {
      // The contents are always the current resolved session, never an outgoing
      // snapshot. Animate only the space beneath the route and before notices.
      final child = telemetry == null
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.only(
                top: design == HomeDesign.compact ? 8 : 16,
              ),
              child: telemetry!,
            );
      final duration = ExpressiveMotion.duration(
        context,
        ExpressiveMotion.quickSpatial,
        group: ThemeMotionGroup.expand,
      );
      if (duration == Duration.zero) return child;
      return AnimatedSize(
        duration: duration,
        curve: ExpressiveMotion.spatialCurveFor(
          context,
          ThemeMotionGroup.expand,
        ),
        alignment: Alignment.topCenter,
        child: child,
      );
    }

    Widget routeSection() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ?notices,
        ?recovery,
        ?routeHeader,
        ?route,
        if (route != null || telemetry != null) telemetrySection(),
        ?secondaryNotices,
      ],
    );

    final routeContent = routeSection();
    Widget centered(Widget child) =>
        Align(alignment: Alignment.topCenter, child: child);

    final Widget primary = switch (design) {
      HomeDesign.editorial => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          summary,
          const SizedBox(height: 12),
          Divider(color: colors.outlineVariant, height: 1),
          const SizedBox(height: 16),
          centered(hero),
        ],
      ),
      HomeDesign.compact =>
        horizontal
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 5, child: summary),
                  const SizedBox(width: 8),
                  Expanded(flex: 4, child: hero),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [summary, const SizedBox(height: 8), centered(hero)],
              ),
      HomeDesign.instrument => panel(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            summary,
            const SizedBox(height: 12),
            Divider(color: colors.outlineVariant, height: 1),
            const SizedBox(height: 14),
            centered(hero),
          ],
        ),
        radius: 16,
      ),
      HomeDesign.mosaic =>
        horizontal
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 5,
                    child: panel(
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 150),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: summary,
                        ),
                      ),
                      secondary: true,
                      radius: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: panel(
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 150),
                        child: centered(hero),
                      ),
                      radius: 14,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  panel(summary, secondary: true, radius: 14),
                  const SizedBox(height: 8),
                  panel(centered(hero), radius: 14),
                ],
              ),
      HomeDesign.prism =>
        lowerPrism
            ? summary
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [summary, const SizedBox(height: 12), centered(hero)],
              ),
      HomeDesign.obsidian => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [centered(hero), const SizedBox(height: 16), summary],
      ),
      _ => throw StateError('Legacy dashboard must use its existing layout'),
    };

    Widget scrolling({required List<Widget> children}) => SingleChildScrollView(
      key: PageStorageKey('vpn-dashboard-scroll-${design.name}'),
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        design == HomeDesign.compact ? 8 : 16,
        16,
        12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );

    final content = <Widget>[
      primary,
      if (setupGuide != null) ...[const SizedBox(height: 12), setupGuide!],
      SizedBox(height: design == HomeDesign.compact ? 10 : 24),
      if (design == HomeDesign.obsidian)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Divider(height: 1, color: colors.outlineVariant),
        ),
      routeContent,
    ];

    return Align(
      key: ValueKey('client-home-layout-${design.name}'),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: lowerPrism
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: scrolling(children: content)),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 8),
                    child: panel(centered(hero), radius: 24),
                  ),
                ],
              )
            : scrolling(children: content),
      ),
    );
  }
}
