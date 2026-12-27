import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../ui/theme/theme_feedback_scope.dart';
import '../../widgets/expressive/expressive_widgets.dart';

/// Native Material controls opt out of their duplicate framework click only
/// when the root accepted-action scope exists. The scope restores the exact
/// legacy click when no approved theme owns the action.
ButtonStyle? studioMaterialTapStyle(BuildContext context) =>
    ThemeFeedbackScope.maybeOf(context) == null
    ? null
    : const ButtonStyle(enableFeedback: false);

VoidCallback studioAccepted(
  BuildContext context,
  ThemeFeedbackAction action,
  VoidCallback callback,
) => () {
  ThemeFeedbackScope.recordAccepted(
    context,
    action,
    stock: ThemeFeedbackStockCues.materialTap,
    legacyMaterialTap: true,
  );
  callback();
};

/// A chip with the same accessible whole-label geometry and an app-owned
/// accepted callback. Unlike the stock ChoiceChip, its touch feedback is
/// controllable consistently with the active Theme Studio profile.
class StudioChoicePill extends StatelessWidget {
  const StudioChoicePill({
    super.key,
    required this.selected,
    required this.label,
    required this.onTap,
    this.feedbackAction = ThemeFeedbackAction.studioEditField,
  });
  final bool selected;
  final Widget label;
  final VoidCallback? onTap;
  final ThemeFeedbackAction feedbackAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: ExpressivePressable(
        component: ThemeComponentId.titlePill,
        feedbackAction: feedbackAction,
        color: selected ? cs.secondaryContainer : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, minWidth: 32),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(
                  Icons.check_rounded,
                  color: cs.onSecondaryContainer,
                  size: 18,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: DefaultTextStyle(
                  style: theme.textTheme.labelLarge!.copyWith(
                    color: selected ? cs.onSecondaryContainer : cs.onSurface,
                  ),
                  child: label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class StudioMenuEntry<T> {
  const StudioMenuEntry({
    required this.value,
    required this.label,
    required this.action,
    this.enabled = true,
  });
  final T value;
  final String label;
  final ThemeFeedbackAction action;
  final bool enabled;
}

/// Action selection is a shared Expressive widget, not a Flutter stock menu
/// with an uncontrollable duplicate InkWell click. Picker results themselves
/// never dispatch.
Future<T?> studioActionMenu<T>(
  BuildContext context,
  List<StudioMenuEntry<T>> entries,
) => showExpressiveBottomSheet<T>(
  context: context,
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(
        14,
      ), // bottom-inset: handled — shared modal supplies SafeArea.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: ExpressivePressable(
                feedbackAction: entry.action,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: Theme.of(ctx).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
                onTap: entry.enabled
                    ? () => Navigator.pop(ctx, entry.value)
                    : null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      entry.label,
                      style: TextStyle(
                        color: entry.enabled
                            ? Theme.of(ctx).colorScheme.onSurface
                            : Theme.of(ctx).disabledColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  ),
);
