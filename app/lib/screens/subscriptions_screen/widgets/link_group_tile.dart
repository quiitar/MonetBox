import 'package:flutter/material.dart';

import '../../../models/home_design.dart';
import '../../../ui/theme/client_design.dart';
import '../../../ui/motion/expressive_motion.dart';
import 'server_workspace_chrome.dart';

import '../../../models/direction.dart' show urltestModeEmoji;
import '../../../models/link_group.dart';
import '../../../models/theme_feedback.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../../../widgets/urltest_mode_picker.dart' show urltestModeLabel;

class LinkGroupEntryTile extends StatelessWidget {
  const LinkGroupEntryTile({
    super.key,
    required this.group,
    required this.onTap,
    required this.onToggle,
    this.onLongPress,
  });

  final LinkGroup group;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final design = ClientDesign.of(context);
    final flat = design == HomeDesign.editorial;
    final surface =
        flat &&
            [colors.onSurface, colors.onSurfaceVariant].every(
              (ink) =>
                  ExpressiveMotion.contrastRatio(colors.surface, ink) >= 4.5,
            )
        ? colors.surface
        : colors.surfaceContainerLow;
    final shape = serverRecordRadius(context, design);
    final mode = group.params.mode;
    final tile = ExpressivePressable(
      color: surface,
      borderRadius: shape,
      onTap: onTap,
      onLongPress: onLongPress,
      feedbackAction: ThemeFeedbackAction.sourceEdit,
      feedbackLongPressAction: ThemeFeedbackAction.sourceMenu,
      child: ListTile(
        leading: serverRecordMark(context, Icons.hub_outlined, design),
        title: Text(group.tag),
        subtitle: Text(
          getLocalText.plural(
            'Auto group · %2\$s %3\$s · %1\$d members',
            group.members.length,
            urltestModeEmoji(mode),
            urltestModeLabel(mode),
          ),
        ),
        trailing: Switch(
          value: group.enabled,
          onChanged: (next) {
            if (next == group.enabled) return;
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
    if (flat || design == HomeDesign.instrument) {
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: flat
              ? Border(bottom: BorderSide(color: colors.outlineVariant))
              : Border.all(color: colors.outlineVariant),
        ),
        child: tile,
      );
    }
    return tile;
  }
}
