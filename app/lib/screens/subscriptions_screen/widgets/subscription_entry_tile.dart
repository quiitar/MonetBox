import 'package:flutter/material.dart';

import '../../../controllers/subscription_controller.dart';
import '../../../models/server_list.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/settings_storage.dart';
import '../../../services/telegram_link.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../../../widgets/new_entry_highlight.dart';
import '../../subscription_detail_screen/widgets/node_budget_cut_row.dart';
import '../entry_warnings.dart';
import 'subscription_entry_subtitle.dart';
import 'subscription_meters.dart';

/// Tonal subscription/source tile. Order handling belongs to the source list,
/// not an always-visible drag strip attached to every card.
class SubscriptionEntryTile extends StatelessWidget {
  const SubscriptionEntryTile({
    super.key,
    required this.entry,
    required this.subController,
    this.dragIndex,
    required this.onToggle,
    required this.onLaunchUrl,
    required this.onLongPress,
    required this.onTap,
    this.showNewBadge = false,
    this.highlight = 0,
    this.folderChains = 0,
    this.onAddAsProxy,
    this.payloadName,
    this.onRefresh,
    this.onIncreaseLimit,
  });

  final SubscriptionEntry entry;
  final SubscriptionController subController;
  // Retained for older source-tile call sites; reordering belongs to the list.
  final int? dragIndex;
  final bool showNewBadge;
  final double highlight;
  final int folderChains;
  final VoidCallback onToggle;
  final void Function(String url) onLaunchUrl;
  final void Function(BuildContext context) onLongPress;
  final void Function(BuildContext context) onTap;

  final VoidCallback? onAddAsProxy;
  final String? payloadName;
  final VoidCallback? onRefresh;
  final VoidCallback? onIncreaseLimit;

  Widget? _warning(BuildContext context) {
    // The individual-server warning already lives in its subtitle.
    if (entry.list is UserServer) return null;
    final summary = entryWarningSummary(
      entry,
      sourceBuildCodes: subController.lastSourceBuildCodes,
    );
    return summary == null ? null : EntryWarningBadge(summary);
  }

  Widget _switch() => Switch(
    value: entry.enabled,
    onChanged: (_) {
      HapticService.I.onSelection();
      onToggle();
    },
  );

  Widget _supportButton() => ExpressiveIconButton(
    tooltip: getLocalText.s('Support'),
    icon: Icon(
      isTelegramUrl(entry.supportUrl) ? Icons.telegram : Icons.open_in_new,
      size: 20,
    ),
    onPressed: () => onLaunchUrl(entry.supportUrl),
  );

  @override
  Widget build(BuildContext context) {
    final list = entry.list;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(26);
    final base = list is SubscriptionServers && entry.enabled
        ? colors.surfaceContainerHigh
        : colors.surfaceContainerLow;
    final tint = Color.lerp(base, colors.primaryContainer, highlight * 0.6)!;

    return AnimatedContainer(
      key: list is SubscriptionServers
          ? ValueKey('subscription-card-${entry.id}')
          : null,
      duration: ExpressiveMotion.duration(context, ExpressiveMotion.effects),
      curve: ExpressiveMotion.effectsCurve,
      decoration: BoxDecoration(color: tint, borderRadius: radius),
      child: ExpressivePressable(
        borderRadius: radius,
        color: Colors.transparent,
        onTap: () => onTap(context),
        onLongPress: () => onLongPress(context),
        child: list is SubscriptionServers
            ? _subscriptionCard(context, list)
            : _sourceTile(context),
      ),
    );
  }

  Widget _sourceTile(BuildContext context) {
    final theme = Theme.of(context);
    final warning = _warning(context);
    final subtitle = buildSubscriptionEntrySubtitle(
      context,
      entry,
      subController,
      folderChains: folderChains,
      onAddAsProxy: onAddAsProxy,
    );
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
      leading: Icon(
        entry.list is FolderServers
            ? Icons.folder_outlined
            : Icons.dns_outlined,
      ),
      title: Text(
        entry.displayName,
        style: theme.textTheme.titleSmall?.copyWith(
          color: entry.enabled ? null : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      subtitle:
          subtitle == null &&
              !showNewBadge &&
              warning == null &&
              entry.supportUrl.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ?subtitle,
                if (showNewBadge ||
                    warning != null ||
                    entry.supportUrl.isNotEmpty)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      if (showNewBadge) const NewEntryBadge(),
                      ?warning,
                      if (entry.supportUrl.isNotEmpty) _supportButton(),
                    ],
                  ),
              ],
            ),
      trailing: _switch(),
    );
  }

  Widget _subscriptionCard(BuildContext context, SubscriptionServers list) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtitle = buildSubscriptionEntrySubtitle(
      context,
      entry,
      subController,
      onAddAsProxy: onAddAsProxy,
      showQuota: false,
    );
    final warning = _warning(context);
    final cut = entry.budgetCut;
    final refreshing = entry.lastUpdateStatus == UpdateStatus.inProgress;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.displayName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: entry.enabled
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _switch(),
            ],
          ),
          if (list.payloadId != null || showNewBadge || warning != null)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (list.payloadId case final id?)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        payloadName ?? id,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ),
                if (showNewBadge) const NewEntryBadge(),
                ?warning,
              ],
            ),
          ?subtitle,
          SubscriptionMeters(
            uploadBytes: entry.uploadBytes,
            downloadBytes: entry.downloadBytes,
            totalBytes: entry.totalBytes,
            expiry: entry.expireTimestamp <= 0
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    entry.expireTimestamp * 1000,
                  ),
          ),
          if (cut != null && onIncreaseLimit != null) ...[
            const SizedBox(height: 10),
            NodeBudgetBanner(
              message: nodeBudgetCutText(
                cut,
                budget: SettingsStorage.nodeBudget.value,
                usedByManual: subController.nodeBudgetUsedByManual,
              ),
              onIncrease: onIncreaseLimit,
            ),
          ],
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (entry.supportUrl.isNotEmpty) _supportButton(),
              if (onRefresh != null || refreshing)
                ExpressiveIconButton(
                  key: ValueKey('refresh-subscription-${entry.id}'),
                  tooltip: getLocalText.s('Refresh subscription'),
                  icon: ExpressiveRotatingIcon(
                    active: refreshing,
                    child: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                  onPressed: refreshing ? null : onRefresh,
                ),
              ExpressiveIconButton(
                tooltip: getLocalText.s('More options'),
                icon: const Icon(Icons.more_vert, size: 20),
                onPressed: () => onLongPress(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
