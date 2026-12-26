import 'package:flutter/material.dart';

import '../../../controllers/subscription_controller.dart';
import '../../../models/server_list.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/settings_storage.dart';
import '../../../widgets/new_entry_highlight.dart';
import '../../../widgets/reorder_grab_strip.dart';
import '../entry_warnings.dart';
import 'subscription_entry_subtitle.dart';
import 'subscription_meters.dart';
import '../../subscription_detail_screen/widgets/node_budget_cut_row.dart';
import '../../../services/telegram_link.dart'; // §657

/// Одна строка списка подписок/серверов. §098 — слева grab-strip для
/// drag-reorder (как в routing rules), снизу divider (раньше был
/// `separatorBuilder` у `ListView.separated`).
class SubscriptionEntryTile extends StatelessWidget {
  const SubscriptionEntryTile({
    super.key,
    required this.entry,
    required this.subController,
    required this.dragIndex,
    required this.onToggle,
    required this.onLaunchUrl,
    required this.onLongPress,
    required this.onTap,
    this.showNewBadge = false,
    this.folderChains = 0,
    this.onAddAsProxy,
    this.payloadName,
    this.onRefresh,
    this.onIncreaseLimit,
  });

  final SubscriptionEntry entry;
  final SubscriptionController subController;

  /// §504 — метка «New» у свежедобавленной записи (локальная подсветка экрана).
  final bool showNewBadge;

  /// Сколько цепочек лежит в папке этой строки (0 — не папка или пусто).
  final int folderChains;

  /// Индекс в `ReorderableListView` для drag-старта (§098).
  final int dragIndex;
  final VoidCallback onToggle;
  final void Function(String url) onLaunchUrl;
  final void Function(BuildContext context) onLongPress;
  final void Function(BuildContext context) onTap;

  /// Задача 821 — «Add as HTTPS proxy» у подписки, похожей на прокси.
  final VoidCallback? onAddAsProxy;
  final String? payloadName;
  final VoidCallback? onRefresh;
  final VoidCallback? onIncreaseLimit;

  Widget? _buildTrailing(BuildContext context, SubscriptionEntry entry) {
    // §499 — счётчик только у подписки/папки. У одиночного сервера значок
    // живёт в [NodeWarningRow] подписи, иначе он задвоился бы в trailing.
    final summary = entry.list is UserServer
        ? null
        : entryWarningSummary(
            entry,
            sourceBuildCodes: subController.lastSourceBuildCodes,
          );
    final typeIcon = entry.list is FolderServers
        ? Icon(Icons.folder_outlined,
            size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant)
        : entry.url.isEmpty && entry.connections.isNotEmpty
            ? Icon(Icons.dns,
                size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant)
            : null;
    if (summary == null && typeIcon == null) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?summary == null ? null : EntryWarningBadge(summary),
        ?typeIcon,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = entry.list;
    if (list is SubscriptionServers) {
      return _withGrab(_subscriptionCard(context, list));
    }
    final enabled = entry.enabled;
    final tile = ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
        width: 40,
        child: Switch(
          value: enabled,
          onChanged: (_) {
            onToggle();
                    },
        ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              entry.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: enabled ? null : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (showNewBadge) const NewEntryBadge(),
          if (entry.supportUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: GestureDetector(
                onTap: () => onLaunchUrl(entry.supportUrl),
                child: Icon(
                  isTelegramUrl(entry.supportUrl) ? Icons.telegram : Icons.open_in_new,
                  size: 16,
                  color: isTelegramUrl(entry.supportUrl)
                      ? const Color(0xFF2AABEE)
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      subtitle: buildSubscriptionEntrySubtitle(context, entry, subController,
          folderChains: folderChains, onAddAsProxy: onAddAsProxy),
      trailing: _buildTrailing(context, entry),
      onLongPress: () => onLongPress(context),
      onTap: () => onTap(context),
    );
    // Высота строки — по содержимому, полоса перетаскивания тянется на неё
    // через Stack. Не IntrinsicHeight: ListTile занижает внутреннюю высоту,
    // когда вторая строка переносится (крупный шрифт), и текст вылезал за
    // строку.
    return _withGrab(Column(children: [tile, const Divider(height: 1)]));
  }

  Widget _subscriptionCard(BuildContext context, SubscriptionServers list) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtitle = buildSubscriptionEntrySubtitle(
      context,
      entry,
      subController,
      onAddAsProxy: onAddAsProxy,
    );
    final warnings = _buildTrailing(context, entry);
    final cut = entry.budgetCut;
    return Card(
      key: ValueKey('subscription-card-${entry.id}'),
      margin: const EdgeInsetsDirectional.fromSTEB(0, 5, 12, 5),
      color: entry.enabled
          ? colors.surfaceContainerHigh
          : colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onTap(context),
        onLongPress: () => onLongPress(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.displayName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Switch(value: entry.enabled, onChanged: (_) => onToggle()),
                ],
              ),
              if (list.payloadId != null ||
                  showNewBadge ||
                  warnings != null ||
                  entry.supportUrl.isNotEmpty ||
                  onRefresh != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (list.payloadId case final id?)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.secondaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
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
                    ?warnings,
                    if (entry.supportUrl.isNotEmpty)
                      IconButton(
                        tooltip: getLocalText.s('Support'),
                        icon: Icon(
                          isTelegramUrl(entry.supportUrl)
                              ? Icons.telegram
                              : Icons.open_in_new,
                        ),
                        onPressed: () => onLaunchUrl(entry.supportUrl),
                      ),
                    if (onRefresh != null)
                      IconButton(
                        tooltip: getLocalText.s('Refresh subscription'),
                        key: ValueKey('refresh-subscription-${entry.id}'),
                        icon: const Icon(Icons.refresh),
                        onPressed: onRefresh,
                      ),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _withGrab(Widget child) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: ReorderGrabStrip.outerWidth),
          child: child,
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: ReorderGrabStrip(index: dragIndex),
        ),
      ],
    );
  }
}
