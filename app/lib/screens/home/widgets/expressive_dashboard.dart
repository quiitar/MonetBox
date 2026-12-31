import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/theme_personalization.dart';
import '../../../models/home_design.dart';
import '../../../models/theme_feedback.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/expressive_theme_extension.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/expressive/expressive_widgets.dart';

export 'expressive_vpn_button.dart';

final _leadingFlagPattern = RegExp(
  r'^([\u{1F1E6}-\u{1F1FF}]{2})\s*',
  unicode: true,
);

/// Keep a leading flag out of the paragraph so it never sits on a line of its
/// own on a small screen. All other characters in the provider's label stay
/// intact.
({String? flag, String name}) splitRouteLabel(String label) {
  final clean = label.trim();
  final match = _leadingFlagPattern.firstMatch(clean);
  if (match == null || match.end == clean.length) {
    return (flag: null, name: clean);
  }
  return (flag: match.group(1), name: clean.substring(match.end));
}

/// Measure whole words to choose a roomier layout. The final text always
/// respects the user's scaler, even for an exceptionally long provider tag.
class WholeWordLabel extends StatelessWidget {
  const WholeWordLabel(this.value, {super.key, this.style, this.textAlign});

  final String value;
  final TextStyle? style;
  final TextAlign? textAlign;

  static double longestWordWidth(
    BuildContext context,
    String value,
    TextStyle? style,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final width = painter.minIntrinsicWidth;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) =>
      Text(value, style: style, textAlign: textAlign);
}

class ActiveRouteCard extends StatelessWidget {
  const ActiveRouteCard({
    super.key,
    required this.nodeName,
    this.subscriptionName,
    this.latency,
    this.testing = false,
    this.approximate = false,
    this.automatic = false,
    this.showLatency = false,
    this.pendingName,
    this.onSelect,
    this.onPing,
    this.feedbackManagedByOwner = false,
  });

  final String nodeName;
  final String? subscriptionName;
  final int? latency;
  final bool testing;
  final bool approximate;
  final bool automatic;
  final bool showLatency;
  final String? pendingName;
  final VoidCallback? onSelect;
  final VoidCallback? onPing;
  final bool feedbackManagedByOwner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final label = splitRouteLabel(nodeName);
    final routeGap =
        style.component(ThemeComponentId.routeCard)?.gapDp?.toDouble() ?? 8;
    final subscription = subscriptionName?.trim();
    final roomy =
        MediaQuery.sizeOf(context).width >= 380 &&
        MediaQuery.textScalerOf(context).scale(16) <= 19.2;
    final titleStyle =
        (roomy ? theme.textTheme.titleLarge : theme.textTheme.titleMedium)
            ?.copyWith(fontWeight: style.weight(FontWeight.w600));
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final hasDelay = showLatency || latency != null || testing;
    final hasAccessory = onPing != null || onSelect != null;
    final title = WholeWordLabel(label.name, style: titleStyle);
    final details = <Widget>[
      if (subscription?.isNotEmpty == true)
        WholeWordLabel(subscription!, style: detailStyle),
      if (automatic)
        WholeWordLabel(
          getLocalText.s('Auto-select'),
          style: detailStyle?.copyWith(fontWeight: FontWeight.w600),
        ),
    ];
    final pending = pendingName == null
        ? null
        : Semantics(
            liveRegion: true,
            child: WholeWordLabel(
              getLocalText.s('Switching to %s…', pendingName!),
              style: detailStyle,
            ),
          );
    final scoped = ThemeFeedbackScope.maybeOf(context, listen: true) != null;
    final accessory = onPing != null
        ? IconButton(
            tooltip: getLocalText.s('Test latency'),
            enableFeedback: !scoped,
            onPressed: () {
              ThemeFeedbackScope.recordAccepted(
                context,
                ThemeFeedbackAction.homePingTest,
                stock: ThemeFeedbackStockCues.materialTap,
                legacyMaterialTap: true,
              );
              onPing!();
            },
            icon: const Icon(Icons.speed),
          )
        : Icon(
            Icons.chevron_right,
            textDirection: Directionality.of(context),
            size: 20,
            color: colors.onSurfaceVariant,
          );
    return ExpressivePressable(
      key: const ValueKey('active-route-card'),
      component: ThemeComponentId.routeCard,
      color: style.tintedCardSurface(
        colors,
        colors.surfaceContainerHigh,
        automatic ? colors.secondary : colors.primary,
      ),
      borderRadius: BorderRadius.circular(24),
      onTap: onSelect,
      feedbackAction: ThemeFeedbackAction.homeRoutePicker,
      feedbackManagedByOwner: feedbackManagedByOwner,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          style.padding(12, max: 24, component: ThemeComponentId.routeCard),
          style.verticalPadding(
            12,
            max: 24,
            component: ThemeComponentId.routeCard,
          ),
          style.padding(12, max: 24, component: ThemeComponentId.routeCard),
          style.verticalPadding(
            12,
            max: 24,
            component: ThemeComponentId.routeCard,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Reserve the fixed action and route mark. Move the measurement
            // below at tight widths rather than shrinking the route name.
            final actionWidth = onPing != null ? 48.0 : 20.0;
            final labelWidth =
                constraints.maxWidth -
                38 -
                (hasAccessory ? actionWidth + routeGap : 0) -
                (hasDelay ? _DelaySlot.widthOf(context) + routeGap : 0);
            final reflow =
                hasDelay &&
                (labelWidth < 136 ||
                    WholeWordLabel.longestWordWidth(
                          context,
                          label.name,
                          titleStyle,
                        ) >
                        labelWidth ||
                    (subscription?.isNotEmpty == true &&
                        WholeWordLabel.longestWordWidth(
                              context,
                              subscription!,
                              detailStyle,
                            ) >
                            labelWidth));
            final mark = _RouteMark(
              flag: label.flag,
              automatic: automatic,
              fallback: true,
            );
            final metadata = <Widget>[
              ...details,
              if (hasDelay && reflow)
                ExpressiveDelayBadge(
                  latency: latency,
                  testing: testing,
                  approximate: approximate,
                ),
            ];
            final metadataRow = Wrap(
              spacing: 10,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: metadata,
            );
            if (reflow ||
                constraints.maxWidth < 264 ||
                MediaQuery.textScalerOf(context).scale(16) > 22) {
              // Reserve the chevron or ping action only on the first row. At
              // large text, metadata can use the full card width instead of a
              // narrow text column squeezed between icon and latency.
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      mark,
                      SizedBox(width: routeGap),
                      Expanded(child: title),
                      if (hasAccessory) ...[
                        const SizedBox(width: 4),
                        accessory,
                      ],
                    ],
                  ),
                  if (details.isNotEmpty || hasDelay) ...[
                    const SizedBox(height: 4),
                    if (reflow)
                      metadataRow
                    else
                      Wrap(
                        spacing: 10,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ...details,
                          if (hasDelay)
                            ExpressiveDelayBadge(
                              latency: latency,
                              testing: testing,
                              approximate: approximate,
                            ),
                        ],
                      ),
                  ],
                  if (pending != null) ...[const SizedBox(height: 4), pending],
                ],
              );
            }
            return Row(
              children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        metadataRow,
                      ],
                      if (pending != null) ...[
                        const SizedBox(height: 4),
                        pending,
                      ],
                    ],
                  ),
                ),
                if (hasDelay) ...[
                  SizedBox(width: routeGap),
                  _DelaySlot(
                    latency: latency,
                    testing: testing,
                    approximate: approximate,
                  ),
                ],
                if (hasAccessory) ...[SizedBox(width: routeGap), accessory],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Real flags remain visible, without inventing country imagery for arbitrary
/// server labels. Only the auto-selection and single route card use an icon.
class _RouteMark extends StatelessWidget {
  const _RouteMark({
    this.flag,
    this.automatic = false,
    this.fallback = false,
    this.foreground,
  });

  final Color? foreground;
  final String? flag;
  final bool automatic;
  final bool fallback;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (flag == null && !automatic && !fallback) return const SizedBox.shrink();
    return SizedBox.square(
      dimension: 26,
      child: Center(
        child: flag != null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(flag!, style: const TextStyle(fontSize: 22)),
              )
            : Icon(
                automatic ? Icons.bolt_rounded : Icons.route_outlined,
                color: foreground ?? colors.onSurfaceVariant,
                size: 24,
              ),
      ),
    );
  }
}

/// A stable, narrow trailing measurement column keeps latency easy to scan
/// while the list reflows for accessibility. It is not a separate button.
class _DelaySlot extends StatelessWidget {
  const _DelaySlot({
    required this.latency,
    required this.testing,
    this.approximate = false,
    this.foreground,
  });

  final Color? foreground;
  final int? latency;
  final bool testing;
  final bool approximate;

  static double widthOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(76).clamp(76.0, 112.0);

  @override
  Widget build(BuildContext context) {
    final width = widthOf(context);
    return SizedBox(
      width: width,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ExpressiveDelayBadge(
          latency: latency,
          testing: testing,
          approximate: approximate,
          foreground: foreground,
        ),
      ),
    );
  }
}

/// Plain aligned telemetry, a finite pending pulse, and an unobtrusive color
/// change when the measured result arrives. No colored capsule for each node.
class ExpressiveDelayBadge extends StatelessWidget {
  const ExpressiveDelayBadge({
    super.key,
    required this.latency,
    this.testing = false,
    this.approximate = false,
    this.selected = false,
    this.foreground,
  });

  final Color? foreground;
  final int? latency;
  final bool testing;
  final bool approximate;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final value = latency ?? 0;
    final label = testing
        ? getLocalText.s('Testing…')
        : value > 0
        ? '${approximate ? '≈' : ''}${getLocalText.s('%d ms', value)}'
        : value < 0
        ? '${approximate ? '≈ ' : ''}${getLocalText.s('No response')}'
        : getLocalText.s('Not measured');
    final tone = value < 0 && !testing && !approximate
        ? colors.error
        : foreground ??
              (selected ? colors.onPrimaryContainer : colors.onSurfaceVariant);
    final time = ExpressiveMotion.duration(context, ExpressiveMotion.effects);
    final text = Text(
      label,
      key: ValueKey(label),
      textAlign: TextAlign.end,
      style: (metricStyle(theme.textTheme.labelLarge) ?? const TextStyle())
          .copyWith(fontWeight: FontWeight.w500, color: tone),
    );
    Widget explain(Widget child) => approximate && latency != null && !testing
        ? Tooltip(
            message: getLocalText.s(
              'Approximate latency measured outside this direction',
            ),
            child: child,
          )
        : child;
    if (ExpressiveMotion.reduce(context)) return explain(text);
    final metric = AnimatedSwitcher(
      duration: time,
      switchInCurve: const Interval(
        .30,
        1,
        curve: ExpressiveMotion.effectsCurve,
      ),
      switchOutCurve: const Interval(
        .60,
        1,
        curve: ExpressiveMotion.effectsCurve,
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          for (final old in previous)
            ExcludeSemantics(child: IgnorePointer(child: old)),
          ?current,
        ],
      ),
      child: text,
    );
    return explain(
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: testing ? 1 : 0),
        duration: testing ? ExpressiveMotion.refreshTurn * 2 : Duration.zero,
        builder: (context, phase, child) => Opacity(
          opacity: testing ? 1 - .20 * math.sin(2 * math.pi * phase).abs() : 1,
          child: child,
        ),
        child: metric,
      ),
    );
  }
}

/// Live route rows share one selection treatment in the picker and Servers.
class ExpressiveRouteRow extends StatelessWidget {
  const ExpressiveRouteRow({
    super.key,
    required this.name,
    required this.selected,
    required this.borderRadius,
    this.subtitle,
    this.automatic = false,
    this.latency,
    this.testing = false,
    this.showDetails = false,
    this.approximate = false,
    this.pending = false,
    this.onDetails,
    this.onTap,
    this.onLongPress,
    this.feedbackAction,
    this.feedbackManagedByOwner = false,
    this.feedbackLongPressAction,
    this.workspaceDesign = HomeDesign.standard,
    this.workspaceFeatured = false,
  });

  final String name;
  final String? subtitle;
  final bool selected;
  final bool automatic;
  final int? latency;
  final bool testing;
  final bool showDetails;
  final bool approximate;
  final bool pending;
  final VoidCallback? onDetails;
  final BorderRadius borderRadius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ThemeFeedbackAction? feedbackAction;
  final bool feedbackManagedByOwner;
  final ThemeFeedbackAction? feedbackLongPressAction;
  final HomeDesign workspaceDesign;
  final bool workspaceFeatured;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final label = splitRouteLabel(name);
    final nodeGap =
        style.component(ThemeComponentId.nodeRow)?.gapDp?.toDouble() ?? 4;
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.quickSpatial,
    );
    final editorial = workspaceDesign == HomeDesign.editorial;
    final instrument = workspaceDesign == HomeDesign.instrument;
    final forma = workspaceDesign == HomeDesign.mosaic;
    final workspace = editorial || instrument || forma;
    final showMark = label.flag != null || automatic || workspace;
    final markWidth = forma && workspaceFeatured
        ? 48.0
        : workspace
        ? 36.0
        : 26.0;
    Widget buildRow(double t) {
      final base = forma ? colors.surfaceContainer : colors.surfaceContainerLow;
      final active = colors.primaryContainer;
      // Custom palettes can reverse ink polarity across these two surfaces.
      // Paint such semantic role changes atomically while radius/check
      // movement remains independent. Also guard the actual painted frame.
      final customProfile = theme.extension<ExpressiveThemeExtension>() != null;
      final toneT =
          !customProfile ||
              (ExpressiveMotion.canBlendTones(
                    base,
                    colors.onSurface,
                    active,
                    colors.onPrimaryContainer,
                  ) &&
                  ExpressiveMotion.canBlendTones(
                    base,
                    colors.onSurfaceVariant,
                    active,
                    colors.onPrimaryContainer,
                  ))
          ? t
          : (selected ? 1.0 : 0.0);
      Color background = Color.lerp(base, active, toneT)!;
      Color foreground = Color.lerp(
        colors.onSurface,
        colors.onPrimaryContainer,
        toneT,
      )!;
      Color detailTone = Color.lerp(
        colors.onSurfaceVariant,
        colors.onPrimaryContainer,
        toneT,
      )!;
      if (customProfile &&
          (ExpressiveMotion.contrastRatio(background, foreground) < 4.5 ||
              ExpressiveMotion.contrastRatio(background, detailTone) < 4.5)) {
        background = selected ? active : base;
        foreground = selected ? colors.onPrimaryContainer : colors.onSurface;
        detailTone = selected
            ? colors.onPrimaryContainer
            : colors.onSurfaceVariant;
      }
      final row = ExpressivePressable(
        surfaceAnimationDuration: Duration.zero,
        component: ThemeComponentId.nodeRow,
        onTap: onTap,
        onLongPress: onLongPress,
        feedbackAction: feedbackAction,
        feedbackManagedByOwner: feedbackManagedByOwner,
        feedbackLongPressAction: feedbackLongPressAction,
        borderRadius: BorderRadius.lerp(
          borderRadius,
          workspace ? borderRadius : BorderRadius.circular(24),
          t,
        )!,
        color: background,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: style.rowMinHeight(
              instrument
                  ? 50
                  : forma
                  ? 64
                  : 56,
              component: ThemeComponentId.nodeRow,
            ),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              style.padding(16, max: 24, component: ThemeComponentId.nodeRow),
              style.verticalPadding(
                instrument ? 4 : 8,
                max: 24,
                component: ThemeComponentId.nodeRow,
              ),
              style.padding(14, max: 24, component: ThemeComponentId.nodeRow),
              style.verticalPadding(
                instrument ? 4 : 8,
                max: 24,
                component: ThemeComponentId.nodeRow,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, limits) {
                final featuredForma = forma && workspaceFeatured;
                var labelStyle =
                    (featuredForma
                            ? theme.textTheme.titleLarge
                            : editorial
                            ? theme.textTheme.titleSmall
                            : theme.textTheme.titleMedium)
                        ?.copyWith(
                          fontWeight: style.weight(
                            workspace ? FontWeight.w600 : FontWeight.w500,
                          ),
                          color: foreground,
                        );
                // A headline-sized automatic route can exceed the full
                // content width at large accessibility scales. In particular,
                // TextPainter.minIntrinsicWidth permits a closing parenthesis
                // to break away from the previous letter. Measure the complete
                // whitespace-separated token before selecting the title role.
                // Keep the text and system scaler intact.
                double featuredTokenWidth(TextStyle? textStyle) {
                  var widest = 0.0;
                  for (final word in label.name.split(RegExp(r'\s+'))) {
                    final painter = TextPainter(
                      text: TextSpan(
                        text: word,
                        style: DefaultTextStyle.of(
                          context,
                        ).style.merge(textStyle),
                      ),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      locale: Localizations.maybeLocaleOf(context),
                      maxLines: 1,
                    )..layout();
                    widest = math.max(widest, painter.width);
                    painter.dispose();
                  }
                  return widest;
                }

                if (featuredForma &&
                    featuredTokenWidth(labelStyle) + 1 > limits.maxWidth) {
                  labelStyle = theme.textTheme.titleMedium?.copyWith(
                    fontWeight: style.weight(FontWeight.w600),
                    color: foreground,
                  );
                }
                final detailStyle = theme.textTheme.bodySmall?.copyWith(
                  color: detailTone,
                );
                final hasDelay = !showDetails || latency != null || testing;
                // Keep the check slot at every animation frame. An optional
                // details button is an independent 48dp target, never a
                // fallback for a disabled live selection.
                const accessoryWidth = 20.0;
                final detailsWidth = onDetails == null ? 0.0 : 48.0;
                final detailName = subtitle == null
                    ? null
                    : splitRouteLabel(subtitle!).name;
                final spareWidth =
                    limits.maxWidth -
                    (showMark ? markWidth + 8 : 0) -
                    (accessoryWidth + 8) -
                    detailsWidth -
                    (hasDelay ? _DelaySlot.widthOf(context) + 4 : 0);
                final titleWordWidth = featuredForma
                    ? featuredTokenWidth(labelStyle)
                    : WholeWordLabel.longestWordWidth(
                        context,
                        label.name,
                        labelStyle,
                      );
                final detailWordWidth = detailName == null
                    ? 0.0
                    : WholeWordLabel.longestWordWidth(
                        context,
                        detailName,
                        detailStyle,
                      );
                final reflow =
                    (forma && workspaceFeatured) ||
                    titleWordWidth + 1 > spareWidth ||
                    detailWordWidth + 1 > spareWidth;
                final symbol = _RouteMark(
                  flag: label.flag,
                  automatic: automatic,
                  fallback: workspace,
                  foreground: foreground,
                );
                final tintedMark = Color.lerp(background, foreground, .08)!;
                final markSurface =
                    ExpressiveMotion.contrastRatio(tintedMark, foreground) >=
                        4.5
                    ? tintedMark
                    : background;
                final mark = workspace
                    ? ExcludeSemantics(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: markSurface,
                            borderRadius: BorderRadius.circular(
                              editorial
                                  ? 8
                                  : instrument
                                  ? 10
                                  : 18,
                            ),
                          ),
                          child: SizedBox.square(
                            dimension: markWidth,
                            child: Center(child: symbol),
                          ),
                        ),
                      )
                    : _RouteMark(
                        flag: label.flag,
                        automatic: automatic,
                        foreground: detailTone,
                      );
                final delay = _DelaySlot(
                  latency: latency,
                  testing: testing,
                  approximate: approximate,
                  foreground: detailTone,
                );
                final accessory = SizedBox.square(
                  dimension: accessoryWidth,
                  child: showDetails
                      ? Icon(
                          Icons.chevron_right,
                          textDirection: Directionality.of(context),
                          color: detailTone,
                          size: accessoryWidth,
                        )
                      : pending && !selected
                      ? Tooltip(
                          message: getLocalText.s('Switching server…'),
                          child: Icon(
                            Icons.hourglass_top_rounded,
                            color: colors.onSurfaceVariant,
                            size: accessoryWidth,
                          ),
                        )
                      : ExcludeSemantics(
                          child: Transform.scale(
                            scale: .72 + .28 * t,
                            child: Opacity(
                              opacity: t,
                              child: Icon(
                                Icons.check_rounded,
                                color: foreground,
                                size: accessoryWidth,
                              ),
                            ),
                          ),
                        ),
                );
                final detailsAction = onDetails == null
                    ? null
                    : IconButton(
                        enableFeedback:
                            ThemeFeedbackScope.maybeOf(context, listen: true) ==
                            null,
                        onPressed: () {
                          ThemeFeedbackScope.recordAccepted(
                            context,
                            ThemeFeedbackAction.nodeDetail,
                            stock: ThemeFeedbackStockCues.materialTap,
                            legacyMaterialTap: true,
                          );
                          onDetails!();
                        },
                        tooltip: getLocalText.s('Details'),
                        icon: Icon(Icons.more_horiz_rounded, color: detailTone),
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                      );
                final title = WholeWordLabel(label.name, style: labelStyle);
                final details = detailName?.isNotEmpty == true
                    ? WholeWordLabel(detailName!, style: detailStyle)
                    : null;
                if (reflow) {
                  // Once the title needs more room, do not keep squeezing it
                  // between the confirmed-selection slot and details button.
                  // Move all those controls to a footer; keep the leading
                  // mark only when it still leaves the longest word intact.
                  final markInTitle =
                      showMark &&
                      titleWordWidth + 1 <= limits.maxWidth - markWidth - 8;
                  final markInFooter = showMark && !markInTitle;
                  final footerGap = nodeGap;
                  final controlWidths = <double>[
                    if (markInFooter) markWidth,
                    if (hasDelay) _DelaySlot.widthOf(context),
                    accessoryWidth,
                    if (detailsAction != null) detailsWidth,
                  ];
                  final footerWidth =
                      controlWidths.fold<double>(
                        0,
                        (total, width) => total + width,
                      ) +
                      footerGap * (controlWidths.length - 1);
                  final detailsFitBesideControls =
                      details != null &&
                      detailWordWidth + 1 <= limits.maxWidth - footerWidth - 8;
                  final controls = Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: footerGap,
                    runSpacing: footerGap,
                    children: [
                      if (markInFooter) mark,
                      if (hasDelay) delay,
                      accessory,
                      ?detailsAction,
                    ],
                  );
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          if (markInTitle) ...[mark, const SizedBox(width: 8)],
                          Expanded(child: title),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (detailsFitBesideControls)
                        Row(
                          children: [
                            Expanded(child: details),
                            const SizedBox(width: 8),
                            SizedBox(width: footerWidth, child: controls),
                          ],
                        )
                      else ...[
                        ?details,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: controls,
                        ),
                      ],
                    ],
                  );
                }
                return Row(
                  children: [
                    if (showMark) ...[mark, const SizedBox(width: 8)],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title,
                          if (details != null) ...[
                            const SizedBox(height: 2),
                            details,
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    accessory,
                    if (hasDelay) ...[const SizedBox(width: 4), delay],
                    ?detailsAction,
                  ],
                );
              },
            ),
          ),
        ),
      );
      if (editorial) {
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(
                color: selected ? foreground : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: row,
        );
      }
      if (instrument) {
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              color: selected ? foreground : colors.outlineVariant,
            ),
          ),
          child: row,
        );
      }
      return row;
    }

    final target = selected ? 1.0 : 0.0;
    return Semantics(
      selected: selected,
      child: ExpressiveMotion.reduce(context)
          ? buildRow(target)
          : TweenAnimationBuilder<double>(
              tween: Tween(end: target),
              duration: duration,
              curve: ExpressiveMotion.spatialCurve,
              builder: (context, t, _) => buildRow(t),
            ),
    );
  }
}
