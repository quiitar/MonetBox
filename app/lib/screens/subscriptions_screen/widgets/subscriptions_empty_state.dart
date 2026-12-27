import 'package:flutter/material.dart';

import '../../../models/theme_personalization.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/theme/theme_labels.dart';
import '../../../ui/theme/theme_feedback_scope.dart';

/// A short path to getting online without a persistent input field.
class SubscriptionsEmptyState extends StatelessWidget {
  const SubscriptionsEmptyState({
    super.key,
    required this.busy,
    required this.onAdd,
    this.onPickPublicTestServer,
    this.onGetWarp,
    this.showThemeAlias = false,
    this.feedbackManagedByOwner = false,
  });

  final bool busy;
  final bool showThemeAlias;
  final bool feedbackManagedByOwner;
  final VoidCallback onAdd;
  final VoidCallback? onPickPublicTestServer;
  final VoidCallback? onGetWarp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                getLocalText.s('Getting started'),
                style: theme.textTheme.titleLarge,
              ),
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
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('servers-empty-add'),
                onPressed: busy ? null : onAdd,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(64, 48),
                  enableFeedback:
                      !feedbackManagedByOwner ||
                      ThemeFeedbackScope.maybeOf(context, listen: true) == null,
                ),
                icon: const Icon(Icons.add_rounded),
                label: showThemeAlias
                    ? ThemeActionLabel(
                        canonical: getLocalText.s('Add servers'),
                        id: ThemeLabelId.sourceAddAlias,
                      )
                    : Text(
                        getLocalText.s('Add servers'),
                        textAlign: TextAlign.center,
                      ),
              ),
            ),
            if (onPickPublicTestServer != null || onGetWarp != null)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (onPickPublicTestServer != null)
                    TextButton(
                      onPressed: busy ? null : onPickPublicTestServer,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        minimumSize: const Size(48, 48),
                        alignment: AlignmentDirectional.centerStart,
                      ),
                      child: Text(getLocalText.s('Get Public Test Servers')),
                    ),
                  if (onGetWarp != null)
                    TextButton(
                      onPressed: busy ? null : onGetWarp,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        minimumSize: const Size(48, 48),
                        alignment: AlignmentDirectional.centerStart,
                      ),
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
