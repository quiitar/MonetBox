import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';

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
    const horizon = Duration(days: 30);
    final remaining = expiry?.difference(now ?? DateTime.now()).inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (totalBytes > 0)
          _meter(
            context,
            'traffic-meter',
            getLocalText.s('Traffic'),
            ((uploadBytes + downloadBytes) / totalBytes).clamp(0, 1).toDouble(),
            colors.primary,
            colors.primaryContainer,
          ),
        if (remaining != null)
          _meter(
            context,
            'expiry-meter',
            getLocalText.s('Time left in the next 30 days'),
            (remaining / horizon.inSeconds).clamp(0, 1).toDouble(),
            remaining <= 0 ? colors.error : colors.tertiary,
            colors.tertiaryContainer,
          ),
      ],
    );
  }

  Widget _meter(
    BuildContext context,
    String key,
    String label,
    double fraction,
    Color color,
    Color track,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          key: ValueKey(key),
          value: fraction,
          minHeight: 8,
          borderRadius: BorderRadius.circular(12),
          color: color,
          backgroundColor: track,
          semanticsLabel: label,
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
