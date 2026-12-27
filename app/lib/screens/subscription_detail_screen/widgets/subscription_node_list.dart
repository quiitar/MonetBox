import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/body_address.dart';
import '../../../models/node_spec.dart';
import '../../../models/node_warning.dart';
import '../../../models/ui_msg.dart';
import '../../../services/probe/probe_detour.dart';
import '../../../services/probe/probe_runner.dart';
import '../../../widgets/banner_palette.dart';
import '../../../widgets/probe_badge.dart';
import 'node_warning_row.dart';
import '../node_inspect_screen.dart';
import '../../../services/l10n/count_label.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/haptic_service.dart';
import '../../../models/theme_feedback.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../widgets/expressive/expressive_widgets.dart';

/// Обратная карта сборки «тег в конфиге → узел» (`lastEmittedTagMap`
/// контроллера): узел → его тег. Узел цепочки несёт и теги своих
/// звеньев (алиасы), сборка кладёт их раньше его собственного: побеждает
/// последний.
Map<NodeSpec, String> configTagsByNode(Map<String, NodeSpec> emitted) {
  final out = Map<NodeSpec, String>.identity();
  for (final e in emitted.entries) {
    out[e.value] = e.key;
  }
  return out;
}

/// Nodes-tab list: actionable-warning banner + node rows with §283 toggle,
/// label/tag, protocol + server:port subtitle, inline warning and a
/// long-press copy menu.
class SubscriptionNodeList extends StatelessWidget {
  const SubscriptionNodeList({
    super.key,
    required this.nodes,
    required this.loading,
    required this.error,
    this.togglableNodes = const {},
    this.disabledNodes = const {},
    this.chainHops = const {},
    this.onToggleNode,
    this.probe = const {},
    this.probeThresholds = ProbeThresholds.defaults,
    this.tagPrefix = '',
    this.notLoaded = false,
    this.onUpdate,
    this.fileMissing = false,
    this.onChooseFile,
    this.probeDetourOf,
    this.buildWarningsOf,
    this.onDuplicateNode,
    this.configTagOf,
    this.header,
  });

  /// Имя узла в конфиге (решение владельца 21.12.2026: повтор «QX» в
  /// подписке — «QX #2», и в списке так же, как в лаунчере): строка и
  /// «Copy tag» берут его. `null` — подписи по сырому тегу (не подписка).
  final String? Function(NodeSpec node)? configTagOf;

  /// Копия узла подписки одиночным сервером под подпиской (решение владельца
  /// 21.12.2026). `null` — пункта нет (не подписка).
  final void Function(NodeSpec node)? onDuplicateNode;

  /// §730 — detour источника узла для диагностики без VPN (разбор узла).
  final ProbeDetourRoute? Function(NodeSpec node)? probeDetourOf;

  /// §739 итер. 2 — предупреждения последней сборки по узлу для его карточки.
  final List<NodeWarning> Function(NodeSpec node)? buildWarningsOf;

  /// §615 — узлы не загружены (тела в кэше не было на старте, а прошлое
  /// обновление узлы видело): вместо «No nodes found» — подсказка и Update.
  final bool notLoaded;

  /// §615 — ручное обновление подписки (тот же путь, что Refresh now).
  final VoidCallback? onUpdate;

  /// §734 — файловая подписка без текста на устройстве: вместо Update —
  /// объяснение и выбор файла заново ([onChooseFile] = Edit source).
  final bool fileMissing;
  final VoidCallback? onChooseFile;

  /// §392 — префикс тегов контейнера, нужен экрану разбора: диагностика при
  /// включённом VPN адресует узел его display-тегом из боевого конфига.
  final String tagPrefix;

  final List<NodeSpec>? nodes;
  final bool loading;
  final Widget? header;
  final UiMsg? error;

  /// §283 — top-level ноды подписки (identity-set): у них есть toggle.
  /// Chained-дети (развёрнутые строки) управляются родителем — без toggle.
  /// Пусто = не подписка (UserServer) — тогглов нет вовсе.
  final Set<NodeSpec> togglableNodes;

  /// §283 — выключенные ноды (identity-subset [togglableNodes]). Дубли по
  /// хешу приходят выключенными синхронно — состояние считает экран от
  /// `disabledHashes`, не по-строчно.
  final Set<NodeSpec> disabledNodes;

  /// §404 — строки-звенья цепочки (identity-set). Тег звена с D-085 — это
  /// собственный тег релея из конфига провайдера, без украшений, поэтому в
  /// списке звено ничем не отличалось бы от самостоятельного узла. Значок
  /// `⚙` вешаем ЗДЕСЬ, на отрисовке: он про то, как строка читается, а не
  /// про то, что уедет в конфиг ядра.
  final Set<NodeSpec> chainHops;

  final void Function(NodeSpec node)? onToggleNode;

  /// §339 — результаты Test servers (identity-map по инстансам top-level
  /// нод; chained-дети без бейджа). Пусто = теста не было.
  final Map<NodeSpec, ProbeResult> probe;
  final ProbeThresholds probeThresholds;

  /// §404 — подпись строки. Звено цепочки помечается `⚙` на отрисовке (в
  /// теге узла этого маркера больше нет, см. [chainHops]).
  String _rowTitle(NodeSpec node) {
    if (chainHops.contains(node)) {
      return '⚙ ${node.label.isNotEmpty ? node.label : node.tag}';
    }
    return configTagOf?.call(node) ??
        (node.label.isNotEmpty ? node.label : node.tag);
  }

  /// §471 — есть ли у узла то, что требует действия (error/warning). Один
  /// предикат на три места: счётчик в шапке, строка предупреждения и значок
  /// info у имени (значок и строка — взаимоисключающие, см. ревизию 1).
  static bool _hasActionable(NodeSpec node) =>
      node.warnings.any((w) => w.severity != WarningSeverity.info);

  /// Empty, loading and error states use the same scrollable header when a
  /// subscription screen embeds metadata above the list.
  Widget _state(Widget body) => header == null
      ? body
      : CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: header),
            SliverFillRemaining(
              hasScrollBody: false,
              child: SafeArea(top: false, child: body),
            ),
          ],
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (error != null) {
      return _state(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error!.render(),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ),
      );
    }

    final nodes = this.nodes;
    if (nodes == null && !loading) {
      return _state(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(getLocalText.s('Update subscription to see nodes')),
          ),
        ),
      );
    }

    if (nodes == null || nodes.isEmpty) {
      if (loading) return _state(const SizedBox.shrink());
      if (fileMissing || notLoaded) {
        return _state(
          Center(
            key: ValueKey(
              fileMissing ? 'nodes-file-missing' : 'nodes-not-loaded',
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fileMissing
                        ? getLocalText.s(
                            'This subscription was added from a file, and the file is not on this device. A backup keeps subscription settings, not their contents, and Android does not let the app read the file again. Choose the file again to load its servers.',
                          )
                        : getLocalText.s(
                            'Nodes are not loaded. Update the subscription to see them',
                          ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    key: ValueKey(
                      fileMissing
                          ? 'nodes-file-missing-choose'
                          : 'nodes-not-loaded-update',
                    ),
                    onPressed: fileMissing ? onChooseFile : onUpdate,
                    icon: Icon(
                      fileMissing
                          ? Icons.insert_drive_file_outlined
                          : Icons.refresh,
                      size: 18,
                    ),
                    label: Text(
                      fileMissing
                          ? getLocalText.s('Pick file...')
                          : getLocalText.s('Update'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return _state(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(getLocalText.s('No nodes found')),
          ),
        ),
      );
    }

    final actionableCount = nodes.where(_hasActionable).length;
    final palette = bannerColors(context, BannerSeverity.warning);
    return CustomScrollView(
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        if (actionableCount > 0)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber,
                        size: 18,
                        color: palette.foreground,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          countLabel(
                            actionableCount,
                            getLocalText.plural(
                              '%d nodes with warnings (XHTTP fallback etc.)',
                              actionableCount,
                            ),
                            getLocalText.s(
                              '1 node with warnings (XHTTP fallback etc.)',
                            ),
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.foreground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          sliver: SliverList.builder(
            itemCount: nodes.length,
            itemBuilder: (context, index) => _nodeRow(
              context,
              nodes[index],
              expressiveIslandRadius(index, nodes.length),
            ),
          ),
        ),
      ],
    );
  }

  Widget _nodeRow(BuildContext context, NodeSpec node, BorderRadius radius) {
    final theme = Theme.of(context);
    final addr = addressText(node.server, node.port);
    final togglable = onToggleNode != null && togglableNodes.contains(node);
    final disabled = disabledNodes.contains(node);
    final result = probe[node];
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: ExpressivePressable(
        borderRadius: radius,
        color: theme.colorScheme.surfaceContainerLow,
        padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NodeInspectScreen(
              node: node,
              tagPrefix: tagPrefix,
              probeDetour: probeDetourOf?.call(node),
              buildWarnings: buildWarningsOf?.call(node) ?? const [],
            ),
          ),
        ),
        onLongPress: () => _showNodeMenu(context, node),
        feedbackAction: ThemeFeedbackAction.nodeDetail,
        feedbackLongPressAction: ThemeFeedbackAction.nodeMenu,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _rowTitle(node),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: disabled
                                ? theme.colorScheme.onSurfaceVariant
                                : null,
                          ),
                        ),
                      ),
                      if (node.ruleTrail.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: getLocalText.s('Modified by import rules'),
                          child: Icon(
                            Icons.edit_note,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (node.warnings.isNotEmpty && !_hasActionable(node))
                        NodeInfoBadge(node.warnings),
                      Flexible(
                        child: Text(
                          [
                            node.shownProtocol,
                            if (addr.isNotEmpty) addr,
                          ].join('  '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_hasActionable(node)) NodeWarningRow(node.warnings),
                ],
              ),
            ),
            if (togglable || result != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Column(
                  children: [
                    if (result != null)
                      ProbeBadge(
                        result: result,
                        thresholds: probeThresholds,
                        onTap: result.message.isEmpty
                            ? null
                            : () =>
                                  showExpressiveSnack(context, result.message),
                      ),
                    if (togglable)
                      Switch(
                        value: !disabled,
                        onChanged: (next) {
                          if (next == !disabled) return;
                          final binding = ThemeFeedbackScope.recordAccepted(
                            context,
                            ThemeFeedbackAction.serversGeneric,
                            stock: ThemeFeedbackStockCues.selection,
                          );
                          if (!binding.owned) HapticService.I.onSelection();
                          onToggleNode!(node);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showNodeMenu(BuildContext context, NodeSpec node) {
    final tag =
        (chainHops.contains(node) ? null : configTagOf?.call(node)) ?? node.tag;
    final addr = addressText(node.server, node.port);
    final info = node.rawSource.isNotEmpty
        ? node.rawSource
        : [node.shownProtocol, if (addr.isNotEmpty) addr].join('://');
    showExpressiveBottomSheet<void>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(getLocalText.s("Copy node info")),
              subtitle: Text(
                info,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
              enableFeedback: ThemeFeedbackScope.maybeOf(ctx, listen: true) == null,
              onTap: () {
                ThemeFeedbackScope.recordAccepted(
                  ctx,
                  ThemeFeedbackAction.commonCopy,
                  stock: ThemeFeedbackStockCues.materialTap,
                  legacyMaterialTap: true,
                );
                Clipboard.setData(ClipboardData(text: info));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(getLocalText.s("Node info copied"))),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.label_outline),
              title: Text(getLocalText.s("Copy tag")),
              subtitle: Text(tag, style: const TextStyle(fontSize: 11)),
              enableFeedback: ThemeFeedbackScope.maybeOf(ctx, listen: true) == null,
              onTap: () {
                ThemeFeedbackScope.recordAccepted(
                  ctx,
                  ThemeFeedbackAction.commonCopy,
                  stock: ThemeFeedbackStockCues.materialTap,
                  legacyMaterialTap: true,
                );
                Clipboard.setData(ClipboardData(text: tag));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(getLocalText.s("Tag copied"))),
                );
              },
            ),
            if (onDuplicateNode != null && node.rawSource.trim().isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_all_outlined),
                title: Text(getLocalText.s("Duplicate to servers")),
                enableFeedback: ThemeFeedbackScope.maybeOf(ctx, listen: true) == null,
                onTap: () {
                  ThemeFeedbackScope.recordAccepted(
                    ctx,
                    ThemeFeedbackAction.serversGeneric,
                    stock: ThemeFeedbackStockCues.materialTap,
                    legacyMaterialTap: true,
                  );
                  Navigator.pop(ctx);
                  onDuplicateNode!(node);
                },
              ),
            // §302 — экран разбора ноды: JSON (результат парсинга) + Source
            // (исходный фрагмент подписки, для JSON-тел с переключателем
            // Compact/Extended). Заменил попап «View JSON» — в попапе не
            // помещался ни источник, ни переключение вида.
            ListTile(
              leading: const Icon(Icons.data_object),
              title: Text(getLocalText.s("Inspect node")),
              // §307 — у пропатченных нод там же третья вкладка Replacements.
              subtitle: Text(
                getLocalText.s("JSON, source and replacements"),
                style: const TextStyle(fontSize: 11),
              ),
              enableFeedback: ThemeFeedbackScope.maybeOf(ctx, listen: true) == null,
              onTap: () {
                ThemeFeedbackScope.recordAccepted(
                  ctx,
                  ThemeFeedbackAction.nodeDetail,
                  stock: ThemeFeedbackStockCues.materialTap,
                  legacyMaterialTap: true,
                );
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NodeInspectScreen(
                      node: node,
                      tagPrefix: tagPrefix,
                      probeDetour: probeDetourOf?.call(node),
                      buildWarnings: buildWarningsOf?.call(node) ?? const [],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
