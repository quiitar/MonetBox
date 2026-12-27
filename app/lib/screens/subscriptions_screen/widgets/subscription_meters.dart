import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/banner_palette.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../../subscription_detail_screen/subscription_detail_format.dart';
import 'subscription_value_transition.dart';

/// Keep both quantities in the same unit, show only useful precision, and
/// use the interface locale's unit suffix. The progress calculation still
/// uses the original byte counts, never these rounded display values.
String compactSubscriptionQuota(int used, int total) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  final divisor = total >= gb
      ? gb
      : total >= mb
      ? mb
      : total >= kb
      ? kb
      : 1;
  String amount(int bytes) {
    if (bytes <= 0) return '0';
    final value = bytes / divisor;
    if (value < 0.1) return '<0.1';
    return value
        .toStringAsFixed(divisor == 1 ? 0 : 1)
        .replaceFirst(RegExp(r'\.0$'), '');
  }

  final pair = '${amount(used)} / ${amount(total)}';
  return switch (divisor) {
    gb => getLocalText.s('%s GB', pair),
    mb => getLocalText.s('%s MB', pair),
    kb => getLocalText.s('%s KB', pair),
    _ => getLocalText.s('%s B', pair),
  };
}

class SubscriptionMeters extends StatelessWidget {
  const SubscriptionMeters({
    super.key,
    required this.uploadBytes,
    required this.downloadBytes,
    required this.totalBytes,
    this.expiry,
    this.now,
    this.enabled = true,
  });

  final int uploadBytes;
  final int downloadBytes;
  final int totalBytes;
  final DateTime? expiry;
  final DateTime? now;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // The provider exposes a deadline, not the subscription start date.
    // Outside the reminder window there's no defensible lifetime fraction.
    const expiryAttentionWindow = Duration(days: 30);
    final clock = now ?? DateTime.now();
    final remaining = expiry?.difference(clock).inSeconds;
    final showReminder =
        remaining != null &&
        remaining > 0 &&
        remaining < expiryAttentionWindow.inSeconds;
    // Keep distinct slots for traffic and deadline, independent of their
    // order/presence. Retargeting a quota preserves its running progress
    // animation; adding or losing provider metadata animates only that row.
    final usedBytes = uploadBytes + downloadBytes;
    final hasTraffic = totalBytes > 0;
    final exhausted = hasTraffic && usedBytes >= totalBytes;
    final hasExpiry = remaining != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SubscriptionValueTransition(
          value: hasTraffic,
          animateSize: true,
          child: hasTraffic
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _meter(
                    context,
                    labelKey: const ValueKey('entry-traffic-quota'),
                    label: compactSubscriptionQuota(usedBytes, totalBytes),
                    semanticTitle: getLocalText.s('Traffic'),
                    labelColor: enabled && exhausted ? colors.error : null,
                    indicatorKey: const ValueKey('traffic-meter'),
                    fraction: (usedBytes / totalBytes).clamp(0, 1).toDouble(),
                    color: !enabled
                        ? colors.outline
                        : exhausted
                        ? colors.error
                        : colors.primary,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        SubscriptionValueTransition(
          value: hasExpiry,
          animateSize: true,
          child: hasExpiry
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _meter(
                    context,
                    labelKey: const ValueKey('entry-expire'),
                    label: formatExpire(
                      expiry!.millisecondsSinceEpoch ~/ 1000,
                      now: clock,
                    ),
                    labelColor: remaining <= 0
                        ? colors.error
                        : showReminder && enabled
                        ? colors.tertiary
                        : colors.onSurfaceVariant,
                    indicatorKey: const ValueKey('expiry-meter'),
                    fraction: showReminder
                        ? remaining / expiryAttentionWindow.inSeconds
                        : null,
                    // Explicitly a deadline reminder, not a percent of a plan's life.
                    hint: showReminder
                        ? getLocalText.s('Expiry reminder window: last 30 days')
                        : null,
                    color: showReminder && enabled ? colors.tertiary : colors.outline,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _meter(
    BuildContext context, {
    required Key labelKey,
    required String label,
    required Key indicatorKey,
    required double? fraction,
    required Color color,
    Color? labelColor,
    String? hint,
    String? semanticTitle,
  }) {
    final theme = Theme.of(context);
    final text = Text(
      label,
      style: metricStyle(
        theme.textTheme.bodySmall,
      )?.copyWith(color: labelColor),
    );
    final value = SubscriptionValueTransition(
      key: labelKey,
      value: label,
      child: semanticTitle == null
          ? text
          : Semantics(
              label: '$semanticTitle: $label',
              excludeSemantics: true,
              child: text,
            ),
    );
    if (fraction == null) return value;
    // The real quantities are in the label; don't announce intermediate
    // animation values or claim the countdown represents a plan percentage.
    Widget bar = ExcludeSemantics(
      child: ExpressiveProgress(
        indicatorKey: indicatorKey,
        value: fraction,
        color: color,
      ),
    );
    if (hint != null) {
      bar = Tooltip(
        message: hint,
        excludeFromSemantics: true,
        child: Semantics(label: hint, child: bar),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacious =
            constraints.maxWidth >= 290 &&
            MediaQuery.textScalerOf(context).scale(14) <= 16.8;
        if (spacious) {
          return Row(
            children: [
              Expanded(flex: 5, child: value),
              const SizedBox(width: 8),
              Expanded(flex: 5, child: bar),
            ],
          );
        }
        // Keep a full-width label at 320 dp / 1.7×, not squeezed against
        // a competing progress bar.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [value, const SizedBox(height: 4), bar],
        );
      },
    );
  }
}

class NodeBudgetBanner extends StatelessWidget {
  const NodeBudgetBanner({
    super.key,
    required this.message,
    this.onIncrease,
    this.severity = BannerSeverity.warning,
  });

  final String message;
  final VoidCallback? onIncrease;
  final BannerSeverity severity;

  @override
  Widget build(BuildContext context) {
    final palette = bannerColors(context, severity);
    return Material(
      key: const ValueKey('node-budget-banner'),
      color: palette.background,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.speed_outlined,
                  size: 20,
                  color: palette.foreground,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: palette.foreground),
                  ),
                ),
              ],
            ),
            if (onIncrease != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: palette.action,
                ),
                onPressed: onIncrease,
                child: Text(getLocalText.s('Increase limit')),
              ),
          ],
        ),
      ),
    );
  }
}
