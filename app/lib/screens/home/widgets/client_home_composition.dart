import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/home_design.dart';
import '../../../models/theme_personalization.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';

/// The alternate home designs compose the same live dashboard slots. Actions,
/// session state, route selection and telemetry stay with their original owners.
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
    this.statusPanelColor,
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
  final Color? statusPanelColor;

  static bool startAligned(HomeDesign design) => true;

  static TextStyle? statusStyle(
    ThemeData theme,
    HomeDesign design, {
    required bool largeText,
  }) {
    if (largeText) return theme.textTheme.titleLarge;
    return switch (design) {
      HomeDesign.editorial ||
      HomeDesign.compact => theme.textTheme.displayMedium?.copyWith(
        letterSpacing: -1,
        height: 1.08,
      ),
      HomeDesign.instrument ||
      HomeDesign.prism => theme.textTheme.headlineSmall,
      HomeDesign.mosaic || HomeDesign.obsidian =>
        theme.textTheme.headlineLarge?.copyWith(height: 1.10),
      _ => theme.textTheme.headlineMedium,
    };
  }

  static TextStyle? clockStyle(
    ThemeData theme,
    HomeDesign design, {
    required bool largeText,
  }) {
    if (largeText) return theme.textTheme.titleMedium;
    return switch (design) {
      HomeDesign.instrument ||
      HomeDesign.prism => theme.textTheme.headlineMedium,
      _ => theme.textTheme.titleLarge,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final short = viewport.maxHeight < 420;
    final width = math.max(0.0, math.min(viewport.maxWidth, 520.0) - 32);
    final instrument =
        design == HomeDesign.instrument || design == HomeDesign.prism;
    final forma = design == HomeDesign.mosaic || design == HomeDesign.obsidian;
    final hero = heroBuilder(
      math.min(width, instrument ? (short ? 126.0 : 180.0) : 164.0),
    );

    Widget sectionLabel(String text, {Color? ink}) => Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        color: ink ?? cs.onSurfaceVariant,
        letterSpacing: .5,
      ),
    );

    Widget statusStack({
      required bool showClock,
      Color? labelInk,
      Widget? accent,
    }) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (accent == null)
          sectionLabel(getLocalText.s('Status'), ink: labelInk)
        else
          Row(
            children: [
              Expanded(
                child: sectionLabel(getLocalText.s('Status'), ink: labelInk),
              ),
              const SizedBox(width: 8),
              ExcludeSemantics(child: accent),
            ],
          ),
        const SizedBox(height: 8),
        status,
        if (showClock && uptime != null) ...[
          const SizedBox(height: 8),
          uptime!,
        ],
      ],
    );

    Widget telemetrySection() {
      // Only the footprint animates, never an outgoing data snapshot.
      final child = telemetry == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: short ? 10 : 20),
                if (!instrument && !forma)
                  Divider(height: 1, color: cs.outlineVariant),
                if (!instrument && !forma) const SizedBox(height: 12),
                telemetry!,
              ],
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

    final Widget primary;
    if (instrument) {
      // A single console encloses the radial control and actual session
      // clock. The dial decoration carries no numeric or progress meaning.
      primary = DecoratedBox(
        key: const ValueKey('pult-console'),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Padding(
          padding: EdgeInsets.all(short ? 12 : 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              statusStack(showClock: false),
              SizedBox(height: short ? 6 : 14),
              hero,
              if (uptime != null) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: cs.outlineVariant),
                const SizedBox(height: 12),
                uptime!,
              ],
            ],
          ),
        ),
      );
    } else if (forma) {
      final slabColor = statusPanelColor ?? cs.secondaryContainer;
      final slabInk = slabColor == cs.errorContainer
          ? cs.onErrorContainer
          : cs.onSecondaryContainer;
      primary = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            key: const ValueKey('forma-status-surface'),
            decoration: BoxDecoration(
              color: slabColor,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(32),
                topEnd: Radius.circular(18),
                bottomStart: Radius.circular(26),
                bottomEnd: Radius.circular(8),
              ),
            ),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                20,
                short ? 15 : 22,
                20,
                short ? 15 : 24,
              ),
              child: statusStack(
                showClock: true,
                labelInk: slabInk,
                accent: SizedBox.square(
                  dimension: 32,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        slabInk.withValues(alpha: .16),
                        slabColor,
                      ),
                      borderRadius: const BorderRadiusDirectional.only(
                        topStart: Radius.circular(15),
                        topEnd: Radius.circular(7),
                        bottomStart: Radius.circular(15),
                        bottomEnd: Radius.circular(15),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          hero,
        ],
      );
    } else {
      // Atlas deliberately has no enclosing card. Its status and clock
      // create a typographic header, followed by one wide direct action.
      primary = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            key: const ValueKey('atlas-status-block'),
            padding: EdgeInsetsDirectional.only(
              top: short ? 4 : 12,
              bottom: short ? 12 : 20,
            ),
            child: statusStack(showClock: true),
          ),
          const SizedBox(height: 4),
          hero,
        ],
      );
    }
    return Align(
      key: ValueKey('client-home-layout-${design.name}'),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          key: PageStorageKey('vpn-dashboard-scroll-${design.name}'),
          padding: EdgeInsetsDirectional.fromSTEB(16, short ? 8 : 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (setupHeading != null) ...[
                setupHeading!,
                const SizedBox(height: 12),
              ],
              primary,
              if (setupGuide != null) ...[
                const SizedBox(height: 12),
                setupGuide!,
              ],
              SizedBox(height: short ? 16 : 24),
              if (!instrument && !forma) ...[
                Divider(height: 1, color: cs.outlineVariant),
                const SizedBox(height: 12),
              ],
              routeSection(),
            ],
          ),
        ),
      ),
    );
  }
}
