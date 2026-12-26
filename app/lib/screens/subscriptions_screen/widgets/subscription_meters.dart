import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../../subscription_detail_screen/subscription_detail_format.dart';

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
  });

  final int uploadBytes;
  final int downloadBytes;
  final int totalBytes;
  final DateTime? expiry;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // No billing start date is supplied by the subscription format. The
    // visual bar conveys urgency, not the percentage of a billing period.
    const expiryAttentionWindow = Duration(days: 30);
    final clock = now ?? DateTime.now();
    final remaining = expiry?.difference(clock).inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (totalBytes > 0)
          _meter(
            context,
            const ValueKey('traffic-meter'),
            const ValueKey('entry-traffic-quota'),
            compactSubscriptionQuota(uploadBytes + downloadBytes, totalBytes),
            ((uploadBytes + downloadBytes) / totalBytes).clamp(0, 1).toDouble(),
            colors.primary,
          ),
        if (remaining != null)
          _meter(
            context,
            const ValueKey('expiry-meter'),
            const ValueKey('entry-expire'),
            formatExpire(expiry!.millisecondsSinceEpoch ~/ 1000, now: clock),
            (remaining / expiryAttentionWindow.inSeconds)
                .clamp(0, 1)
                .toDouble(),
            remaining <= 0 ? colors.error : colors.secondary,
          ),
      ],
    );
  }

  Widget _meter(
    BuildContext context,
    Key indicatorKey,
    Key labelKey,
    String label,
    double fraction,
    Color color,
  ) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          key: labelKey,
          style: metricStyle(
            Theme.of(context).textTheme.labelMedium ?? const TextStyle(),
          ),
        ),
        const SizedBox(height: 5),
        // The text conveys the exact quantities, without progress semantics
        // announcing a transient or misleading percentage as the bar animates.
        ExcludeSemantics(
          child: ExpressiveProgress(
            indicatorKey: indicatorKey,
            value: fraction,
            color: color,
          ),
        ),
      ],
    ),
  );
}

class NodeBudgetBanner extends StatelessWidget {
  const NodeBudgetBanner({super.key, required this.message, this.onIncrease});

  final String message;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('node-budget-banner'),
      color: colors.errorContainer,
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
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                ),
              ],
            ),
            if (onIncrease != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.onErrorContainer,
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
