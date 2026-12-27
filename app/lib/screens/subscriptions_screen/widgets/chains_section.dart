import 'package:flutter/material.dart';

import '../../../models/source_chain.dart';
import '../../../models/theme_feedback.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_widgets.dart';

/// A chain is one source, at the same level as subscriptions and folders.
class ChainEntryTile extends StatelessWidget {
  const ChainEntryTile({
    super.key,
    required this.chain,
    this.dragIndex,
    required this.onTap,
    required this.onToggle,
    this.onLongPress,
  });

  final SourceChain chain;
  // Retained for older source-tile call sites; reordering belongs to the list.
  final int? dragIndex;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpressivePressable(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      onLongPress: onLongPress,
      feedbackAction: ThemeFeedbackAction.sourceEdit,
      feedbackLongPressAction: ThemeFeedbackAction.sourceMenu,
      child: ListTile(
        leading: const Icon(Icons.route_outlined),
        title: Text(chain.tag),
        subtitle: Text(getLocalText.plural('%d hops', chain.hops.length)),
        trailing: Switch(
          value: chain.enabled,
          onChanged: (next) {
            if (next == chain.enabled) return;
            final binding = ThemeFeedbackScope.recordAccepted(
              context,
              ThemeFeedbackAction.sourceToggle,
              stock: ThemeFeedbackStockCues.selection,
            );
            if (!binding.owned) HapticService.I.onSelection();
            onToggle();
          },
        ),
      ),
    );
  }
}
