import 'package:flutter/material.dart';

import '../../../controllers/subscription_controller.dart';
import '../../../models/home_design.dart';
import '../../../models/server_list.dart';
import '../../../models/theme_feedback.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/settings_storage.dart';
import '../../../services/telegram_link.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/client_design.dart';
import '../../../ui/theme/expressive_theme_extension.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../models/theme_personalization.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../../../widgets/new_entry_highlight.dart';
import '../../subscription_detail_screen/subscription_detail_format.dart';
import '../../subscription_detail_screen/widgets/node_budget_cut_row.dart';
import '../entry_warnings.dart';
import '../provider_adapter_hint.dart';
import 'subscription_entry_subtitle.dart';
import 'subscription_meters.dart';
import 'subscription_value_transition.dart';
import 'server_workspace_chrome.dart';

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
    this.refreshFeedbackManagedByOwner = false,
    this.onIncreaseLimit,
    this.onReviewHappAdapter,
    this.privacySafeStatus = false,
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
  final bool refreshFeedbackManagedByOwner;
  final VoidCallback? onIncreaseLimit;
  final VoidCallback? onReviewHappAdapter;
  final bool privacySafeStatus;

  Widget? _warning(BuildContext context) {
    // The individual-server warning already lives in its subtitle.
    if (entry.list is UserServer) return null;
    final summary = entryWarningSummary(
      entry,
      sourceBuildCodes: subController.lastSourceBuildCodes,
    );
    return summary == null ? null : EntryWarningBadge(summary);
  }

  Widget _switch(BuildContext context) => Switch(
    value: entry.enabled,
    onChanged: (next) {
      if (next == entry.enabled) return;
      final binding = privacySafeStatus
          ? const ThemeFeedbackBinding(owned: false)
          : ThemeFeedbackScope.recordAccepted(
              context,
              ThemeFeedbackAction.sourceToggle,
              stock: ThemeFeedbackStockCues.selection,
            );
      if (!binding.owned) HapticService.I.onSelection();
      onToggle();
    },
  );

  Widget _supportButton() => ExpressiveIconButton(
    tonal: false,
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
    final style = ExpressiveThemeExtension.of(context);
    final design = privacySafeStatus
        ? HomeDesign.standard
        : ClientDesign.of(context);
    final flat =
        design == HomeDesign.editorial || design == HomeDesign.obsidian;
    final radius = hasServerWorkspaceDesign(design)
        ? serverRecordRadius(context, design)
        : BorderRadius.circular(switch (design) {
            HomeDesign.editorial || HomeDesign.obsidian => 0,
            HomeDesign.compact => 12,
            HomeDesign.instrument => 28,
            HomeDesign.mosaic => 18,
            HomeDesign.prism => 14,
            _ => 24,
          });
    final inks = [
      colors.onSurface,
      colors.onSurfaceVariant,
      colors.primary,
      colors.error,
      colors.tertiary,
    ];
    // Flat rows share the surrounding surface only if every status ink remains readable.
    bool readableOn(Color surface) => inks.every(
      (ink) => ExpressiveMotion.contrastRatio(surface, ink) >= 4.5,
    );
    final base = flat && readableOn(colors.surface)
        ? colors.surface
        : design == HomeDesign.mosaic && readableOn(colors.surfaceContainerHigh)
        ? colors.surfaceContainerHigh
        : colors.surfaceContainerLow;
    // Animate only the highlight amount, never a previous palette's tint.
    // The new theme's foreground and background must change in the same frame.
    return TweenAnimationBuilder<double>(
      key: list is SubscriptionServers
          ? ValueKey('subscription-card-${entry.id}')
          : null,
      tween: Tween(end: highlight),
      duration: ExpressiveMotion.duration(context, ExpressiveMotion.effects),
      curve: ExpressiveMotion.effectsCurve,
      builder: (context, amount, child) {
        final blended = Color.lerp(base, colors.primaryContainer, amount * .6)!;
        final readable = [
          colors.onSurface,
          colors.onSurfaceVariant,
          if (theme.extension<ExpressiveThemeExtension>() != null) ...[
            colors.primary,
            colors.error,
          ],
        ].every((ink) => ExpressiveMotion.contrastRatio(blended, ink) >= 4.5);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: readable && amount != 0
                ? blended
                : style.cardSurface(colors, base),
            borderRadius: flat
                ? null
                : style.radius(radius, component: ThemeComponentId.sourceCard),
            border: flat
                ? Border(bottom: BorderSide(color: colors.outlineVariant))
                : design == HomeDesign.instrument
                ? Border.all(color: colors.outlineVariant)
                : null,
          ),
          child: child!,
        );
      },
      child: ExpressivePressable(
        surfaceAnimationDuration: Duration.zero,
        component: ThemeComponentId.sourceCard,
        borderRadius: radius,
        color: Colors.transparent,
        onTap: () => onTap(context),
        onLongPress: () => onLongPress(context),
        feedbackAction: ThemeFeedbackAction.sourceDetail,
        feedbackLongPressAction: ThemeFeedbackAction.sourceMenu,
        allowCustomFeedback: !privacySafeStatus,
        child: list is SubscriptionServers
            ? _subscriptionCard(context, list)
            : _sourceTile(context),
      ),
    );
  }

  Widget _sourceTile(BuildContext context) {
    final theme = Theme.of(context);
    final style = ExpressiveThemeExtension.of(context);
    final design = privacySafeStatus
        ? HomeDesign.standard
        : ClientDesign.of(context);
    final warning = _warning(context);
    final subtitle = buildSubscriptionEntrySubtitle(
      context,
      entry,
      subController,
      privacySafeStatus: privacySafeStatus,
      folderChains: folderChains,
      onAddAsProxy: onAddAsProxy,
    );
    return ListTile(
      contentPadding: EdgeInsetsDirectional.fromSTEB(
        style.padding(16, max: 24, component: ThemeComponentId.sourceCard),
        style.verticalPadding(
          4,
          max: 24,
          component: ThemeComponentId.sourceCard,
        ),
        style.padding(8, max: 24, component: ThemeComponentId.sourceCard),
        style.verticalPadding(
          4,
          max: 24,
          component: ThemeComponentId.sourceCard,
        ),
      ),
      leading: serverRecordMark(
        context,
        entry.list is FolderServers
            ? Icons.folder_outlined
            : Icons.dns_outlined,
        design,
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
      trailing: _switch(context),
    );
  }

  Widget _subscriptionCard(BuildContext context, SubscriptionServers list) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warning = _warning(context);
    final cut = entry.budgetCut;
    final refreshing = entry.lastUpdateStatus == UpdateStatus.inProgress;
    final subtitle = buildSubscriptionEntrySubtitle(
      context,
      entry,
      subController,
      privacySafeStatus: privacySafeStatus,
      onAddAsProxy: onAddAsProxy,
      showQuota: false,
      showUpdateTime: false,
      showFailureCount: list.lastUpdateStatus != UpdateStatus.failed,
      leading: [
        if (list.payloadId case final id?)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Text(
                payloadName ?? id,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (showNewBadge) const NewEntryBadge(),
        ?warning,
      ],
    );
    final actions = <Widget>[
      if (entry.supportUrl.isNotEmpty) _supportButton(),
      if (onRefresh != null || refreshing)
        ExpressiveIconButton(
          key: ValueKey('refresh-subscription-${entry.id}'),
          feedbackAction: ThemeFeedbackAction.sourceRefreshOne,
          feedbackManagedByOwner:
              refreshFeedbackManagedByOwner && !privacySafeStatus,
          allowCustomFeedback: !privacySafeStatus,
          tonal: false,
          tooltip: refreshing
              ? getLocalText.s('Refreshing…')
              : entry.lastUpdateStatus == UpdateStatus.failed
              ? getLocalText.s('Try again')
              : getLocalText.s('Refresh subscription'),
          icon: ExpressiveRotatingIcon(
            active: refreshing,
            child: const Icon(Icons.refresh_rounded, size: 20),
          ),
          onPressed: refreshing ? null : onRefresh,
        ),
      ExpressiveIconButton(
        feedbackAction: ThemeFeedbackAction.sourceMenu,
        allowCustomFeedback: !privacySafeStatus,
        tonal: false,
        tooltip: getLocalText.s('More options'),
        icon: const Icon(Icons.more_vert, size: 20),
        onPressed: () => onLongPress(context),
      ),
    ];
    final style = ExpressiveThemeExtension.of(context);
    final design = privacySafeStatus
        ? HomeDesign.standard
        : ClientDesign.of(context);
    final sourceGap =
        style.component(ThemeComponentId.sourceCard)?.gapDp?.toDouble() ??
        (switch (design) {
          HomeDesign.compact ||
          HomeDesign.editorial ||
          HomeDesign.obsidian => 2.0,
          HomeDesign.instrument || HomeDesign.prism => 8.0,
          HomeDesign.mosaic => 6.0,
          _ => 4.0,
        });
    final panelDesign =
        design == HomeDesign.mosaic || design == HomeDesign.prism;
    final meterPanel =
        panelDesign &&
        (entry.totalBytes > 0 || entry.expireTimestamp > 0) &&
        [
          colors.onSurface,
          colors.onSurfaceVariant,
          colors.error,
          colors.primary,
          colors.tertiary,
        ].every(
          (ink) =>
              ExpressiveMotion.contrastRatio(
                colors.surfaceContainerHigh,
                ink,
              ) >=
              4.5,
        );
    final meters = SubscriptionMeters(
      uploadBytes: entry.uploadBytes,
      downloadBytes: entry.downloadBytes,
      totalBytes: entry.totalBytes,
      expiry: entry.expireTimestamp <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.expireTimestamp * 1000),
      enabled: entry.enabled,
    );
    final title = Text(
      entry.displayName,
      style:
          (design == HomeDesign.mosaic
                  ? theme.textTheme.titleLarge
                  : theme.textTheme.titleMedium)
              ?.copyWith(
                fontWeight: hasServerWorkspaceDesign(design)
                    ? FontWeight.w600
                    : null,
                color: entry.enabled
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
              ),
    );
    final header = design == HomeDesign.mosaic
        ? Column(
            key: ValueKey('source-forma-header-${entry.id}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  serverRecordMark(
                    context,
                    Icons.folder_outlined,
                    design,
                    featured: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      getLocalText.s(1, 'Subscription'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  _switch(context),
                ],
              ),
              const SizedBox(height: 8),
              title,
              const SizedBox(height: 4),
            ],
          )
        : Row(
            children: [
              if (hasServerWorkspaceDesign(design)) ...[
                serverRecordMark(context, Icons.folder_outlined, design),
                const SizedBox(width: 10),
              ],
              Expanded(child: title),
              const SizedBox(width: 8),
              _switch(context),
            ],
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        style.padding(14, max: 24, component: ThemeComponentId.sourceCard),
        style.verticalPadding(
          4,
          max: 24,
          component: ThemeComponentId.sourceCard,
        ),
        style.padding(8, max: 24, component: ThemeComponentId.sourceCard),
        style.verticalPadding(
          4,
          max: 24,
          component: ThemeComponentId.sourceCard,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          SubscriptionValueTransition(
            value: subtitle != null,
            animateSize: true,
            child: subtitle ?? const SizedBox.shrink(),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: panelDesign
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: meterPanel
                          ? colors.surfaceContainerHigh
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        design == HomeDesign.mosaic ? 14 : 8,
                      ),
                    ),
                    child: Padding(
                      padding: meterPanel
                          ? const EdgeInsets.fromLTRB(10, 0, 10, 8)
                          : EdgeInsets.zero,
                      child: meters,
                    ),
                  )
                : meters,
          ),
          if (recommendHappAdapter(entry)) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        getLocalText.s('Provider reports Happ-only support.'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        key: ValueKey('review-happ-adapter-${entry.id}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.secondary,
                          foregroundColor: colors.onSecondary,
                        ),
                        onPressed: onReviewHappAdapter,
                        child: Text(
                          getLocalText.s('Review Happ adapter'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (cut != null && onIncreaseLimit != null) ...[
            const SizedBox(height: 8),
            NodeBudgetBanner(
              severity: nodeBudgetSeverity(cut.kept),
              message: nodeBudgetCutText(
                cut,
                budget: SettingsStorage.nodeBudget.value,
                usedByManual: subController.nodeBudgetUsedByManual,
              ),
              onIncrease: onIncreaseLimit,
            ),
          ],
          SizedBox(height: sourceGap),
          if (design == HomeDesign.instrument)
            Divider(height: 1, color: colors.outlineVariant),
          LayoutBuilder(
            builder: (context, constraints) {
              final status = _updateStatus(context, list);
              final controls = Row(
                mainAxisSize: MainAxisSize.min,
                children: actions,
              );
              final available = constraints.maxWidth - 48 * actions.length - 8;
              if (available < MediaQuery.textScalerOf(context).scale(112)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    status,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: controls,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: status),
                  const SizedBox(width: 8),
                  controls,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _updateStatus(BuildContext context, SubscriptionServers list) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final last = list.lastUpdated;
    final failed = list.lastUpdateStatus == UpdateStatus.failed;
    final refreshing = list.lastUpdateStatus == UpdateStatus.inProgress;
    final updated = last == null
        ? null
        : getLocalText.s('Updated %s', SubscriptionEntry.formatAgo(last));
    final firstLoadFailed =
        failed &&
        last == null &&
        entry.nodeCount == 0 &&
        list.consecutiveFails <= 1;
    final status = firstLoadFailed
        ? getLocalText.s('Saved, not loaded')
        : failed || refreshing
        ? statusLabel(list)
        : updated ?? statusLabel(list);
    final previous = failed ? updated : null;
    return SubscriptionValueTransition(
      key: ValueKey('subscription-status-${entry.id}'),
      value: (status, previous),
      animateSize: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: failed || refreshing,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (failed) ...[
                  Icon(
                    Icons.error_outline_rounded,
                    color: theme.colorScheme.error,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    status,
                    style: failed
                        ? style?.copyWith(color: theme.colorScheme.error)
                        : style,
                  ),
                ),
              ],
            ),
          ),
          if (previous != null) Text(previous, style: style),
        ],
      ),
    );
  }
}
