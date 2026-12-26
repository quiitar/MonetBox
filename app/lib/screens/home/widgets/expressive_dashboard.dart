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

class ActiveRouteCard extends StatelessWidget {
  const ActiveRouteCard({
    super.key,
    required this.nodeName,
    this.subscriptionName,
    this.latency,
    this.testing = false,
    this.automatic = false,
    this.onSelect,
    this.onPing,
  });

  final String nodeName;
  final String? subscriptionName;
  final int? latency;
  final bool testing;
  final bool automatic;
  final VoidCallback? onSelect;
  final VoidCallback? onPing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = splitRouteLabel(nodeName);
    return ExpressivePressable(
      key: const ValueKey('active-route-card'),
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(28),
      onTap: onSelect,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 12, 16),
        child: Row(
          children: [
            _RouteAvatar(flag: label.flag, automatic: automatic),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subscriptionName?.isNotEmpty == true ||
                      automatic ||
                      latency != null ||
                      testing) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (subscriptionName?.isNotEmpty == true)
                          Text(
                            subscriptionName!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        if (automatic)
                          Text(
                            getLocalText.s('Auto-select'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        if (latency != null || testing)
                          ExpressiveDelayBadge(
                            latency: latency,
                            testing: testing,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (onPing != null)
              IconButton(
                tooltip: getLocalText.s('Test latency'),
                onPressed: onPing,
                icon: const Icon(Icons.speed),
              )
            else if (onSelect != null)
              const Icon(Icons.chevron_right, size: 20),
          ],
        ),
      ),
    );
  }
}

class _RouteAvatar extends StatelessWidget {
  const _RouteAvatar({this.flag, this.automatic = false});

  final String? flag;
  final bool automatic;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.secondaryContainer,
        ),
        child: Center(
          child: flag != null
              ? Text(flag!, style: const TextStyle(fontSize: 20))
              : Icon(
                  automatic ? Icons.bolt_rounded : Icons.route_outlined,
                  color: colors.onSecondaryContainer,
                  size: 20,
                ),
        ),
      ),
    );
  }
}

/// One finite ping pulse and a tonal, tabular result. A slow or unreachable
/// node can remain pending indefinitely without leaving a ticker alive.
class ExpressiveDelayBadge extends StatelessWidget {
  const ExpressiveDelayBadge({
    super.key,
    required this.latency,
    this.testing = false,
    this.approximate = false,
  });

  final int? latency;
  final bool testing;
  final bool approximate;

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
    final (background, foreground) = testing
        ? (colors.secondaryContainer, colors.onSecondaryContainer)
        : value > 0
        ? (colors.primaryContainer, colors.onPrimaryContainer)
        : value < 0
        ? (colors.errorContainer, colors.onErrorContainer)
        : (colors.surfaceContainerHighest, colors.onSurfaceVariant);
    final time = ExpressiveMotion.duration(context, ExpressiveMotion.effects);
    final pill = AnimatedContainer(
      duration: time,
      curve: ExpressiveMotion.effectsCurve,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: background,
      ),
      child: AnimatedSwitcher(
        duration: time,
        child: Text(
          label,
          key: ValueKey(label),
          textAlign: TextAlign.center,
          style: metricStyle(
            theme.textTheme.labelSmall,
          )?.copyWith(color: foreground),
        ),
      ),
    );
    if (ExpressiveMotion.reduce(context)) return pill;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: testing ? 0 : 1, end: testing ? 1 : 0),
      duration: testing ? ExpressiveMotion.activity : Duration.zero,
      builder: (context, phase, child) => Transform.scale(
        scale: 1 + .055 * math.sin(math.pi * phase),
        child: child,
      ),
      child: pill,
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
    final foreground = selected
        ? colors.onSecondaryContainer
        : colors.onSurface;
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.spatial,
    );
    return Semantics(
      selected: selected,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: selected ? 1 : 0),
        duration: duration,
        curve: ExpressiveMotion.spatialCurve,
        builder: (context, t, child) => ExpressivePressable(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.lerp(
            borderRadius,
            BorderRadius.circular(28),
            t,
          )!,
          color: Color.lerp(
            colors.surfaceContainerLow,
            colors.secondaryContainer,
            t,
          ),
          child: child!,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
          child: Row(
            children: [
              _RouteAvatar(flag: label.flag, automatic: automatic),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                    if (subtitle?.isNotEmpty == true)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: selected
                              ? foreground
                              : colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (latency != null || testing) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    widthFactor: 1,
                    child: ExpressiveDelayBadge(
                      latency: latency,
                      testing: testing,
                      approximate: approximate,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              SizedBox.square(
                dimension: 20,
                child: showDetails
                    ? Icon(
                        Icons.chevron_right,
                        color: colors.onSurfaceVariant,
                        size: 20,
                      )
                    : AnimatedScale(
                        duration: duration,
                        scale: selected ? 1 : .6,
                        child: AnimatedOpacity(
                          duration: ExpressiveMotion.duration(
                            context,
                            ExpressiveMotion.effects,
                          ),
                          opacity: selected ? 1 : 0,
                          child: Icon(
                            Icons.check_circle,
                            color: colors.primary,
                            size: 20,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
