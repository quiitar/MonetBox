import 'package:flutter/material.dart';

import '../services/l10n/locale_controller.dart';
import '../services/probe/probe_runner.dart';
import '../ui/motion/expressive_motion.dart';
import 'expressive/expressive_widgets.dart';

/// Tonal, accessible test result shared by folders and subscriptions.
/// Latency-band meaning remains in the number; hue is supplementary.
class ProbeBadge extends StatelessWidget {
  const ProbeBadge({
    super.key,
    required this.result,
    required this.thresholds,
    this.onTap,
  });

  final ProbeResult result;
  final ProbeThresholds thresholds;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final r = result;
    final status = r.status;
    final (latencySurface, latencyForeground) = switch (thresholds.bandOf(
      r.delayMs,
    )) {
      0 => (c.primaryContainer, c.onPrimaryContainer),
      1 => (c.secondaryContainer, c.onSecondaryContainer),
      2 => (c.tertiaryContainer, c.onTertiaryContainer),
      _ => (c.errorContainer, c.onErrorContainer),
    };
    final (label, surface, foreground) = switch (status) {
      ProbeStatus.pending => ('…', c.surfaceContainerHigh, c.onSurfaceVariant),
      ProbeStatus.ok => (
        '${r.delayMs} ms', // l10n-exempt: latency value + unit
        latencySurface,
        latencyForeground,
      ),
      ProbeStatus.failed => (
        getLocalText.s('err'),
        c.errorContainer,
        c.onErrorContainer,
      ),
      ProbeStatus.broken => (
        getLocalText.s('broken'),
        c.errorContainer,
        c.onErrorContainer,
      ),
      ProbeStatus.invalid => (
        getLocalText.s('invalid'),
        c.errorContainer,
        c.onErrorContainer,
      ),
      ProbeStatus.group => (
        getLocalText.s('auto'),
        c.secondaryContainer,
        c.onSecondaryContainer,
      ),
      ProbeStatus.needsVpn => ('—', c.surfaceContainerHigh, c.onSurfaceVariant),
    };
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.effects,
    );
    final radius = BorderRadius.circular(999);
    final badge = AnimatedContainer(
      duration: duration,
      curve: ExpressiveMotion.effectsCurve,
      decoration: BoxDecoration(color: surface, borderRadius: radius),
      child: ExpressivePressable(
        onTap: onTap,
        borderRadius: radius,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: AnimatedSwitcher(
          duration: duration,
          switchInCurve: ExpressiveMotion.effectsCurve,
          switchOutCurve: ExpressiveMotion.effectsCurve,
          child: Text(
            label,
            key: ValueKey(label),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: foreground,
            ),
          ),
        ),
      ),
    );
    // Finite feedback when a probe starts, so pending rows don't perpetually
    // tick in obscured lists or leave widget test settle loops spinning.
    if (!ExpressiveMotion.decorative(context)) return badge;
    final pending = status == ProbeStatus.pending;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: pending ? 1 : 0),
      duration: ExpressiveMotion.spatial * 2,
      child: badge,
      builder: (context, phase, child) => Opacity(
        opacity: pending ? 1 - 0.30 * (1 - (phase * 2 - 1).abs()) : 1,
        child: child,
      ),
    );
  }
}
