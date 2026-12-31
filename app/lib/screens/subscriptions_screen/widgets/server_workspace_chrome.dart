import 'package:flutter/material.dart';

import '../../../models/home_design.dart';
import '../../../models/theme_feedback.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_widgets.dart';

bool hasServerWorkspaceDesign(HomeDesign design) =>
    design == HomeDesign.editorial ||
    design == HomeDesign.instrument ||
    design == HomeDesign.mosaic;

BorderRadius serverRecordRadius(BuildContext context, HomeDesign design) =>
    switch (design) {
      HomeDesign.editorial => BorderRadius.zero,
      HomeDesign.instrument => BorderRadius.circular(12),
      HomeDesign.mosaic => const BorderRadiusDirectional.only(
        topStart: Radius.circular(28),
        topEnd: Radius.circular(12),
        bottomStart: Radius.circular(20),
        bottomEnd: Radius.circular(28),
      ).resolve(Directionality.of(context)),
      _ => BorderRadius.circular(24),
    };

/// The existing source/node symbol remains recognizable in every design.
Widget serverRecordMark(
  BuildContext context,
  IconData icon,
  HomeDesign design, {
  bool featured = false,
}) {
  if (!hasServerWorkspaceDesign(design)) return Icon(icon);
  final colors = Theme.of(context).colorScheme;
  final (surface, ink) = switch (design) {
    HomeDesign.editorial => (colors.surfaceContainer, colors.onSurface),
    HomeDesign.instrument => (colors.surfaceContainerHigh, colors.onSurface),
    _ => (colors.secondaryContainer, colors.onSecondaryContainer),
  };
  return ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(
          design == HomeDesign.editorial
              ? 8
              : design == HomeDesign.instrument
              ? 10
              : 18,
        ),
      ),
      child: SizedBox.square(
        dimension: featured ? 48 : 36,
        child: Icon(icon, size: featured ? 27 : 21, color: ink),
      ),
    ),
  );
}

/// Read-only totals; the caller supplies the real snapshot and labels. These
/// panels never query a provider or enable new controls.
class ServerWorkspaceMetrics extends StatelessWidget {
  const ServerWorkspaceMetrics({
    super.key,
    required this.firstLabel,
    required this.firstCount,
    required this.secondLabel,
    required this.secondCount,
  });

  final String firstLabel;
  final int firstCount;
  final String secondLabel;
  final int secondCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = theme.textTheme.labelMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final number = theme.textTheme.headlineMedium?.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w700,
    );
    double width(String value, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: 1,
      )..layout();
      final result = painter.width.ceilToDouble();
      painter.dispose();
      return result;
    }

    Widget metric(String caption, int count) => MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(caption, style: label),
              const SizedBox(height: 4),
              Text('$count', style: number),
            ],
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        final first = metric(firstLabel, firstCount);
        final second = metric(secondLabel, secondCount);
        final requiredWidth =
            [
              width(firstLabel, label),
              width(secondLabel, label),
              width('$firstCount', number),
              width('$secondCount', number),
            ].reduce((a, b) => a > b ? a : b) +
            26;
        final narrow = bounds.maxWidth < requiredWidth * 2 + 8;
        final short = MediaQuery.sizeOf(context).height < 420;
        if (narrow || short) {
          // Compact readouts preserve room for the actual list. Wide and short
          // windows show the two values on a single line of controls.
          Widget compact(String caption, int count) => MergeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: Text(caption, style: label)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '$count',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          );
          return DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        compact(firstLabel, firstCount),
                        Divider(height: 8, color: colors.outlineVariant),
                        compact(secondLabel, secondCount),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: compact(firstLabel, firstCount)),
                        const SizedBox(width: 24),
                        Expanded(child: compact(secondLabel, secondCount)),
                      ],
                    ),
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 8),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

/// A real list heading with the actual displayed item count and the original
/// toolbar actions. It wraps actions onto a separate row when labels need room.
class ServerWorkspaceHeading extends StatelessWidget {
  const ServerWorkspaceHeading({
    super.key,
    required this.design,
    required this.title,
    required this.count,
    required this.actions,
  });

  final HomeDesign design;
  final String title;
  final int count;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final editorial = design == HomeDesign.editorial;
    final forma = design == HomeDesign.mosaic;
    final headline =
        (editorial || forma
                ? theme.textTheme.titleLarge
                : theme.textTheme.titleMedium)
            ?.copyWith(fontWeight: FontWeight.w700, color: colors.onSurface);
    final countStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: colors.onSurfaceVariant,
    );
    final heading = Semantics(
      header: true,
      child: Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(title, style: headline),
          Text('$count', style: countStyle),
        ],
      ),
    );
    final interior = LayoutBuilder(
      builder: (context, bounds) {
        final actionWidth = 48.0 * actions.length;
        final remaining = bounds.maxWidth - actionWidth - 8;
        if (actions.isNotEmpty &&
            remaining < MediaQuery.textScalerOf(context).scale(112)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading,
              Wrap(alignment: WrapAlignment.end, children: actions),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            ...actions,
          ],
        );
      },
    );
    if (editorial) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: interior,
        ),
      );
    }
    if (forma) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(24),
            topEnd: Radius.circular(10),
            bottomStart: Radius.circular(14),
            bottomEnd: Radius.circular(24),
          ),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 6, 4),
          child: interior,
        ),
      );
    }
    return interior;
  }
}

/// A full-width visual search affordance for the closed state. Opening it
/// still uses the original controller and filter, just like the toolbar icon.
class ServerWorkspaceSearchTrigger extends StatelessWidget {
  const ServerWorkspaceSearchTrigger({
    super.key,
    required this.design,
    required this.onPressed,
  });

  final HomeDesign design;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(
      design == HomeDesign.editorial
          ? 8
          : design == HomeDesign.instrument
          ? 12
          : 24,
    );
    final fill = design == HomeDesign.editorial
        ? colors.surface
        : colors.surfaceContainerHigh;
    final caption = getLocalText.s('Search');
    return Tooltip(
      message: caption,
      excludeFromSemantics: true,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: design == HomeDesign.mosaic
              ? null
              : Border.all(color: colors.outlineVariant),
        ),
        child: ExpressivePressable(
          surfaceAnimationDuration: Duration.zero,
          feedbackAction: ThemeFeedbackAction.serversSearch,
          borderRadius: radius,
          color: fill,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: colors.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      caption,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
