import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';

/// A short path to getting online without a persistent input field.
class SubscriptionsEmptyState extends StatelessWidget {
  const SubscriptionsEmptyState({
    super.key,
    required this.busy,
    required this.onAdd,
    this.onPickPublicTestServer,
    this.onGetWarp,
  });

  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback? onPickPublicTestServer;
  final VoidCallback? onGetWarp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(26),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(
                  Icons.dns_outlined,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              getLocalText.s('Getting started'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              getLocalText.s(
                'Add a subscription or a direct server link to get online.',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: busy ? null : onAdd,
              child: Text(getLocalText.s('Add')),
            ),
            if (onPickPublicTestServer != null || onGetWarp != null)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (onPickPublicTestServer != null)
                    TextButton(
                      onPressed: busy ? null : onPickPublicTestServer,
                      child: Text(getLocalText.s('Get Public Test Servers')),
                    ),
                  if (onGetWarp != null)
                    TextButton(
                      onPressed: busy ? null : onGetWarp,
                      child: Text(getLocalText.s('Get free WARP servers')),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
