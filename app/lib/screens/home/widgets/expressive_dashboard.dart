import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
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

/// Preserve word boundaries when an accessibility font creates an unusually
/// narrow label column. Use the full requested scale when words naturally fit;
/// only scale down if a single word is wider than the whole available column.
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final text = Text(value, style: style, textAlign: textAlign);
      final wordWidth = longestWordWidth(context, value, style);
      if (limits.maxWidth <= 0 ||
          !limits.maxWidth.isFinite ||
          wordWidth <= limits.maxWidth) {
        return text;
      }
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: textAlign == TextAlign.center
            ? Alignment.center
            : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wordWidth + 1),
          child: text,
        ),
      );
    },
  );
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
    this.onSelect,
    this.onPing,
  });

  final String nodeName;
  final String? subscriptionName;
  final int? latency;
  final bool testing;
  final bool approximate;
  final bool automatic;
  final VoidCallback? onSelect;
  final VoidCallback? onPing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = splitRouteLabel(nodeName);
    final subscription = subscriptionName?.trim();
    final titleStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final hasDelay = latency != null || testing;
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
    final accessory = onPing != null
        ? IconButton(
            tooltip: getLocalText.s('Test latency'),
            onPressed: onPing,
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
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(24),
      onTap: onSelect,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 12, 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Reserve the fixed action and route mark. Move the measurement
            // below at tight widths rather than shrinking the route name.
            final actionWidth = onPing != null ? 48.0 : 20.0;
            final labelWidth =
                constraints.maxWidth -
                38 -
                (hasAccessory ? actionWidth + 8 : 0) -
                (hasDelay ? _DelaySlot.widthOf(context) + 8 : 0);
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
            return Row(
              crossAxisAlignment: reflow
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                _RouteMark(
                  flag: label.flag,
                  automatic: automatic,
                  fallback: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: details,
                        ),
                      ],
                      if (reflow) ...[
                        const SizedBox(height: 6),
                        ExpressiveDelayBadge(
                          latency: latency,
                          testing: testing,
                          approximate: approximate,
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasDelay && !reflow) ...[
                  const SizedBox(width: 8),
                  _DelaySlot(
                    latency: latency,
                    testing: testing,
                    approximate: approximate,
                  ),
                ],
                if (hasAccessory) ...[const SizedBox(width: 8), accessory],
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
      MediaQuery.textScalerOf(context).scale(64).clamp(64.0, 100.0);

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
        ? '${approximate ? '~' : ''}${getLocalText.s('%d ms', value)}'
        : value < 0
        ? getLocalText.s('Timeout')
        : '—'; // l10n-exempt: empty latency placeholder
    final tone = value < 0 && !testing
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
    if (ExpressiveMotion.reduce(context)) return text;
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
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: testing ? 1 : 0),
      duration: testing ? ExpressiveMotion.refreshTurn * 2 : Duration.zero,
      builder: (context, phase, child) => Opacity(
        opacity: testing ? 1 - .20 * math.sin(2 * math.pi * phase).abs() : 1,
        child: child,
      ),
      child: metric,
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
    this.onTap,
    this.onLongPress,
  });

  final String name;
  final String? subtitle;
  final bool selected;
  final bool automatic;
  final int? latency;
  final bool testing;
  final bool showDetails;
  final bool approximate;
  final BorderRadius borderRadius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = splitRouteLabel(name);
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.quickSpatial,
    );
    final showMark = label.flag != null || automatic;
    Widget buildRow(double t) {
      final foreground = Color.lerp(
        colors.onSurface,
        colors.onPrimaryContainer,
        t,
      )!;
      final detailTone = Color.lerp(
        colors.onSurfaceVariant,
        colors.onPrimaryContainer,
        t,
      )!;
      return ExpressivePressable(
        surfaceAnimationDuration: Duration.zero,
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.lerp(
          borderRadius,
          BorderRadius.circular(24),
          t,
        )!,
        color: Color.lerp(
          colors.surfaceContainerLow,
          colors.primaryContainer,
          t,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 14, 8),
            child: LayoutBuilder(
              builder: (context, limits) {
                final labelStyle = theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: foreground,
                );
                final detailStyle = theme.textTheme.bodySmall?.copyWith(
                  color: detailTone,
                );
                final hasDelay = !showDetails || latency != null || testing;
                final hasAccessory = showDetails || t > 0;
                final accessoryWidth = showDetails ? 20.0 : 16.0;
                final detailName = subtitle == null
                    ? null
                    : splitRouteLabel(subtitle!).name;
                final spareWidth =
                    limits.maxWidth -
                    (showMark ? 34 : 0) -
                    (accessoryWidth + 8) -
                    (hasDelay ? _DelaySlot.widthOf(context) + 4 : 0);
                final reflow =
                    hasDelay &&
                    (WholeWordLabel.longestWordWidth(
                              context,
                              label.name,
                              labelStyle,
                            ) >
                            spareWidth ||
                        (detailName != null &&
                            WholeWordLabel.longestWordWidth(
                                  context,
                                  detailName,
                                  detailStyle,
                                ) >
                                spareWidth));
                final mark = _RouteMark(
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
                final accessory = hasAccessory
                    ? SizedBox.square(
                        dimension: accessoryWidth,
                        child: showDetails
                            ? Icon(
                                Icons.chevron_right,
                                color: detailTone,
                                size: accessoryWidth,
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
                      )
                    : null;
                final title = WholeWordLabel(label.name, style: labelStyle);
                final details = detailName?.isNotEmpty == true
                    ? WholeWordLabel(detailName!, style: detailStyle)
                    : null;
                if (reflow) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          if (showMark) ...[mark, const SizedBox(width: 8)],
                          Expanded(child: title),
                          if (accessory != null) ...[
                            const SizedBox(width: 8),
                            accessory,
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (showMark) const SizedBox(width: 34),
                          Expanded(child: details ?? const SizedBox.shrink()),
                          const SizedBox(width: 4),
                          delay,
                        ],
                      ),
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
                    if (accessory != null) ...[
                      const SizedBox(width: 8),
                      accessory,
                    ],
                    if (hasDelay) ...[const SizedBox(width: 4), delay],
                  ],
                );
              },
            ),
          ),
        ),
      );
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
