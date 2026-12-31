import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'home/widgets/dashboard_routes.dart';
import '../services/haptic_service.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../models/auto_select.dart';
import '../models/home_design.dart';
import '../models/direction.dart';
import '../models/server_list.dart';
import '../models/theme_personalization.dart';
import '../models/theme_feedback.dart';
import '../models/ui_msg.dart';
import '../services/community_servers_loader.dart';
import '../services/error_format.dart';
import '../services/lxbox_links.dart';
import '../services/payloads/happ_link.dart';
import '../services/payloads/catalog.dart';
import '../services/rule_links.dart';
import '../services/settings_storage.dart';
import '../services/subscription/auto_updater.dart';
import '../services/url_launcher.dart';
import 'add_server_wizard_screen.dart';
import 'app_settings_screen.dart';
import 'folder_detail_screen.dart';
import 'node_settings_screen.dart';
import 'qr_scan_screen.dart';
import 'payloads/payload_dialogs.dart';
import 'routing_screen.dart';
import 'subscription_detail_screen.dart';
import 'subscription_detail_screen/widgets/node_warnings_sheet.dart';
import 'warp_wizard_screen.dart';
import 'subscriptions_screen/clipboard_analysis.dart';
import 'subscriptions_screen/entry_context_menu.dart';
import 'subscriptions_screen/update_result_snack.dart';
import 'subscriptions_screen/folder_picker.dart';
import 'subscriptions_screen/paste_dialogs.dart';
import 'subscriptions_screen/provider_adapter_hint.dart';
import 'subscriptions_screen/public_test_servers.dart';
import '../models/link_group.dart';
import '../models/source_chain.dart';
import '../services/link_groups/link_group_texts.dart';
import '../models/source_entry.dart';
import 'chain_edit/chain_edit_flow.dart';
import 'chain_edit/new_chain_dialog.dart';
import 'link_group/link_group_edit_flow.dart';
import 'link_group/new_link_group_dialog.dart';
import '../ui/motion/expressive_motion.dart';
import '../ui/theme/client_design.dart';
import '../ui/theme/expressive_theme_extension.dart';
import '../ui/theme/theme_labels.dart';
import '../ui/theme/theme_feedback_scope.dart';
import '../widgets/expressive/expressive_widgets.dart';
import 'subscriptions_screen/widgets/subscription_import_sheet.dart';
import '../widgets/new_entry_highlight.dart';
import '../widgets/lazy_list_focus.dart';
import 'subscriptions_screen/widgets/parse_input_error_banner.dart';
import 'subscriptions_screen/widgets/chains_section.dart';
import 'subscriptions_screen/widgets/link_group_tile.dart';
import 'subscriptions_screen/widgets/proxy_hint.dart';
import 'subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'subscriptions_screen/widgets/subscriptions_empty_state.dart';
import 'subscriptions_screen/widgets/server_workspace_chrome.dart';
import '../services/l10n/locale_controller.dart';
import '../services/file_import.dart';
import '../services/telegram_link.dart'; // §657

class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({
    super.key,
    required this.subController,
    required this.homeController,
    required this.autoUpdater,
    this.focusEntryId,
    this.initialInput,
    this.link,
    this.initialPayloadId,
    this.embedded = false,
    this.serverSlivers = const [],
    this.addRequest = 0,
    this.initialImportAction,
    this.onboardingImport = false,
    this.importDraft,
  });

  final SubscriptionController subController;
  final HomeController homeController;
  final AutoUpdater autoUpdater;

  /// §255 — при открытии проскроллить к этому entry и мигнуть его строкой
  /// (навигация из detour-cycle sheet к владельцу ноды-виновника). null = нет.
  final String? focusEntryId;

  /// §357 — предзаполнить поле «URL подписки или proxy-ссылка» (lxbox-кнопка
  /// `add:<uri>` nudges-ленты). Только prefill: добавление подтверждает сам
  /// юзер кнопкой «+». null = пустое поле.
  final String? initialInput;

  /// Задача 819 — ссылка `lxbox://sub/…` или `lxbox://node/…`, открытая
  /// снаружи: сразу показать подтверждение добавления.
  final String? link;
  final String? initialPayloadId;
  final bool embedded;

  /// One-shot presentation intent. The existing import path still owns all
  /// validation, confirmation, persistence and requests.
  final ServerImportAction? initialImportAction;
  final bool onboardingImport;

  /// The welcome flow can retain unsaved text across navigation in memory.
  /// It owns and disposes its draft; standalone screens own their own.
  final TextEditingController? importDraft;

  /// A one-shot navigation request from the dashboard's primary add action.
  /// A changed positive token opens the exact same picker as the toolbar.
  final int addRequest;

  /// Live route/node slivers from the dashboard's existing controller.
  /// A separate viewport preserves the source and route scroll positions.
  final List<Widget> serverSlivers;

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

enum _ServersMode { nodes, sources }

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  late final _inputController = widget.importDraft ?? TextEditingController();
  final _sourceSearchController = TextEditingController();
  final _nodesScrollController = ScrollController();
  bool _sourceSearchOpen = false;
  String _sourceQuery = '';
  // Choose the initial workspace once. Native/config updates can change
  // the available nodes, but must never steal the user's current workspace.
  late _ServersMode _modeIntent;

  bool get _split => widget.embedded && widget.serverSlivers.isNotEmpty;
  _ServersMode get _mode => !_split ? _ServersMode.sources : _modeIntent;
  bool get _showingSources => _mode == _ServersMode.sources;

  void _selectMode(_ServersMode mode) {
    if (_mode == mode) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final binding = ThemeFeedbackScope.recordAccepted(
      context,
      mode == _ServersMode.nodes
          ? ThemeFeedbackAction.serversNodesTab
          : ThemeFeedbackAction.serversSourcesTab,
      stock: ThemeFeedbackStockCues.selectionWithClick,
      legacyMaterialTap: true,
    );
    if (!binding.owned) HapticService.I.onSelection();
    setState(() {
      _modeIntent = mode;
      _arranging = false;
    });
  }

  void _clearSourceSearch() {
    _sourceSearchController.clear();
    _sourceQuery = '';
    _sourceSearchOpen = false;
  }

  bool _autoUpdateEnabled = true;
  bool _refreshingAll = false;
  bool _addSheetOpen = false;
  int _importOperations = 0;
  bool _adapterReviewOpen = false;

  /// The onboarding owner may only report a settled import/source result.
  /// Per-entry fetches do not set the controller's global busy flag, and
  /// submit/save can outlive a dismissed bottom sheet.
  bool get _welcomeOperationInFlight =>
      widget.onboardingImport &&
      (widget.subController.busy ||
          _addSheetOpen ||
          _importOperations != 0 ||
          _refreshingAll ||
          _adapterReviewOpen ||
          widget.subController.entries.any(
            (entry) => entry.lastUpdateStatus == UpdateStatus.inProgress,
          ));

  Future<T> _holdWelcomeOperation<T>(Future<T> Function() operation) async {
    if (!widget.onboardingImport) return operation();
    setState(() => _importOperations++);
    try {
      return await operation();
    } finally {
      if (mounted) setState(() => _importOperations--);
    }
  }

  bool _arranging = false;
  Map<String, CommunityPayload> _payloads = const {};

  /// §524 — ОБЩИЙ СПИСОК ИСТОЧНИКОВ в порядке `sources[]`: подписки, серверы,
  /// папки и цепочки одним рядом. Один список — одна истина о порядке; до §524
  /// экран сшивал три источника (`entries` контроллера, буфер цепочек,
  /// `List<String>` ключей) в `_rows()` на каждый кадр.
  ///
  /// Наполняется [SubscriptionController.sourceEntries]; пусто до первой
  /// загрузки — [_rows] тогда рисует записи контроллера в их порядке.
  List<SourceEntry> _sources = const [];

  /// Цепочки общего списка — срез [_sources]. Нужен диалогам (редактор
  /// цепочки хочет соседей, чтобы показать законные позиции) и гейту тега.
  List<SourceChain> get _chains =>
      [for (final e in _sources) if (e is ChainEntry) e.chain];
  /// §375 — есть ли камера. null = ещё не ответил канал; до ответа пункт
  /// «Scan QR code» показываем (проверка мгновенная, на телефоне камера есть
  /// практически всегда). На Android TV — false, пункт прячется.
  bool? _hasCamera;

  // §255 / §504 — прокрутка к строке + подсветка. Локальная (в хранилище не
  // пишется): focusEntryId (detour-cycle) или свежедобавленная запись.
  final _scrollController = ScrollController();
  final _sourceListKey = GlobalKey();
  final _tileKeys = <String, GlobalKey>{};
  String? _highlightedEntryId;
  SubscriptionEntry? _focusedEntry;
  _HighlightMode _highlightMode = _HighlightMode.none;
  double _highlightOpacity = 0;
  double? _highlightScrollBaseline;

  /// §504 — запас под SnackBar в конце списка. Новая запись встаёт в хвост,
  /// а хвост длинного списка прокручивается только до нижнего padding:
  /// без запаса последняя строка оставалась под SnackBar «Config
  /// regenerated». Появляется с первой подсветкой и живёт до ухода с экрана —
  /// иначе список дёрнулся бы вниз при снятии подсветки.
  double _snackBarClearance = 0;
  Timer? _highlightTimer;
  Timer? _highlightFadeTimer;

  /// §504 — programmatic clear поля после add не снимает подсветку.
  bool _ignoreInputDismiss = false;

  /// §504 — ensureVisible/jumpTo к новой записи не считается ручным скроллом.
  bool _programmaticScroll = false;

  GlobalKey _tileKey(String id) => _tileKeys.putIfAbsent(id, GlobalKey.new);

  Set<String> _entryIds(SubscriptionController ctrl) =>
      ctrl.entries.map((e) => e.id).toSet();

  String? _firstNewEntryId(Set<String> before, SubscriptionController ctrl) {
    for (final e in ctrl.entries) {
      if (!before.contains(e.id)) return e.id;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _modeIntent = _split && DashboardRoutes.hasAvailable(widget.homeController.state)
        ? _ServersMode.nodes
        : _ServersMode.sources;
    if (widget.focusEntryId != null ||
        widget.initialInput != null ||
        widget.link != null ||
        widget.initialPayloadId != null ||
        widget.initialImportAction != null ||
        widget.addRequest > 0) {
      _modeIntent = _ServersMode.sources;
    }
    unawaited(_loadAutoUpdateFlag());
    unawaited(_loadCameraAvailability());
    final initialSourceOrder = _loadSourceOrder();
    unawaited(_loadPayloadNames());
    widget.subController.addListener(_onControllerForSourceOrder);
    // §357 — prefill поля ввода из lxbox-кнопки `add:<uri>` nudges-ленты.
    final prefill = widget.initialInput;
    if (prefill != null && prefill.trim().isNotEmpty) {
      _inputController.text = prefill.trim();
    }
    _inputController.addListener(_onInputForHighlightDismiss);
    _scrollController.addListener(_onScrollForHighlightDismiss);
    final link = widget.link;
    if (link != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(
            isHappLink(link)
                ? _addCommunitySubscription(happLink: link)
                : _addFromLxboxLink(link),
          );
        }
      });
    } else if (widget.initialPayloadId case final id?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_addCommunitySubscription(selectedId: id));
      });
    } else if (widget.initialImportAction case final action?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_dispatchImportAction(action));
      });
    } else if ((!widget.onboardingImport && _inputController.text.isNotEmpty) ||
        widget.addRequest > 0) {
      _scheduleAddSheet();
    }
    final focusId = widget.focusEntryId;
    final focus = focusId == null
        ? null
        : widget.subController.entries
            .where((entry) => entry.id == focusId)
            .firstOrNull;
    if (focus != null) {
      unawaited(initialSourceOrder.then((_) => _focusEntry(focus)));
    } else {
      unawaited(initialSourceOrder);
    }
  }

  @override
  void didUpdateWidget(covariant SubscriptionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.addRequest > 0 && widget.addRequest != oldWidget.addRequest) {
      _scheduleAddSheet();
    }
  }

  void _scheduleAddSheet() {
    _modeIntent = _ServersMode.sources;
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openAddSheet());
    });
  }

  void _onInputForHighlightDismiss() {
    if (_ignoreInputDismiss) return;
    if (_highlightMode == _HighlightMode.newEntry) {
      _dismissHighlight(animated: true);
    }
  }

  void _onScrollForHighlightDismiss() {
    if (_programmaticScroll) return;
    if (_highlightMode != _HighlightMode.newEntry) return;
    if (!_scrollController.hasClients) return;
    final baseline = _highlightScrollBaseline;
    if (baseline == null) return;
    final screenH = MediaQuery.sizeOf(context).height;
    if ((_scrollController.offset - baseline).abs() > screenH) {
      _dismissHighlight(animated: true);
    }
  }

  void _onUserInteractionDismissHighlight() {
    if (_highlightMode == _HighlightMode.newEntry) {
      _dismissHighlight(animated: true);
    }
  }

  void _dismissHighlight({required bool animated}) {
    _highlightTimer?.cancel();
    _highlightFadeTimer?.cancel();
    if (_highlightedEntryId == null) return;
    if (!animated || _highlightMode != _HighlightMode.newEntry) {
      if (!mounted) return;
      setState(() {
        _highlightedEntryId = null;
        _focusedEntry = null;
        _highlightMode = _HighlightMode.none;
        _highlightOpacity = 0;
        _highlightScrollBaseline = null;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _highlightOpacity = 0);
    _highlightFadeTimer = Timer(kNewEntryHighlightFade, () {
      if (!mounted) return;
      setState(() {
        _highlightedEntryId = null;
        _focusedEntry = null;
        _highlightMode = _HighlightMode.none;
        _highlightScrollBaseline = null;
      });
    });
  }

  /// §255 — раскрыть именно владельца, используя порядок единого списка.
  Future<void> _focusEntry(SubscriptionEntry entry) async {
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_showingSources || _sourceSearchOpen || _arranging) return;
    final ctrl = widget.subController;
    final route = ModalRoute.of(context);
    final rows = _rows(ctrl);
    final index = rows.indexWhere((row) => identical(row.entry, entry));
    if (index < 0) return;
    final order = rows.map(_rowId).toList(growable: false);
    bool current() {
      if (!mounted || ctrl.stale || route?.isCurrent == false ||
          !TickerMode.valuesOf(context).enabled || !_showingSources ||
          widget.focusEntryId != entry.id || _sourceSearchOpen || _arranging ||
          !identical(widget.subController, ctrl)) {
        return false;
      }
      final live = _rows(ctrl);
      return index < live.length && identical(live[index].entry, entry) &&
          listEquals(order, live.map(_rowId).toList(growable: false));
    }

    final found = await focusLazyListItem(
      controller: _scrollController,
      listKey: _sourceListKey,
      itemKey: _tileKey(entry.id),
      index: index,
      isCurrent: current,
    );
    if (!found || !current()) return;
    _highlightTimer?.cancel();
    _highlightFadeTimer?.cancel();
    setState(() {
      _highlightedEntryId = entry.id;
      _focusedEntry = entry;
      _highlightMode = _HighlightMode.focus;
      _highlightOpacity = 1;
    });
    _highlightTimer = Timer(const Duration(milliseconds: 2200), () {
      _dismissHighlight(animated: false);
    });
  }

  /// §504 — после успешного add: подсветка + прокрутка к новой записи.
  Future<void> _beginNewEntryHighlight(String id) async {
    if (!mounted) return;
    _highlightTimer?.cancel();
    _highlightFadeTimer?.cancel();
    setState(() {
      _modeIntent = _ServersMode.sources;
      _clearSourceSearch();
      _highlightedEntryId = id;
      _focusedEntry = null;
      _highlightMode = _HighlightMode.newEntry;
      _highlightOpacity = 1;
      _snackBarClearance = 80;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _programmaticScroll = true;
    await _scrollToEntry(id);
    _programmaticScroll = false;
    if (!mounted) return;
    _highlightScrollBaseline =
        _scrollController.hasClients ? _scrollController.offset : 0;
    _highlightTimer = Timer(kNewEntryHighlightHold, () {
      _dismissHighlight(animated: true);
    });
  }

  /// Center the newly added entry, including above any floating result toast.
  Future<void> _scrollToEntry(String id, {int attempt = 0}) async {
    if (!mounted) return;
    final ctx = _tileKeys[id]?.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        // Add-server/WARP wizards await their callback before popping.
        // If they cover this route, its scroll ticker is muted: jump instead
        // of waiting for an animation that cannot complete until they close.
        duration: TickerMode.valuesOf(ctx).enabled
            ? ExpressiveMotion.duration(context, ExpressiveMotion.spatial)
            : Duration.zero,
        curve: ExpressiveMotion.spatialCurve,
        alignment: .45,
      );
      return;
    }
    if (attempt < 6 && _scrollController.hasClients) {
      final idx = widget.subController.entries.indexWhere((e) => e.id == id);
      if (idx >= 0) {
        final target = (idx * 88.0)
            .clamp(0.0, _scrollController.position.maxScrollExtent);
        _scrollController.jumpTo(target);
      }
      await WidgetsBinding.instance.endOfFrame;
      return _scrollToEntry(id, attempt: attempt + 1);
    }
  }

  Future<void> _loadAutoUpdateFlag() async {
    final v = await SettingsStorage.getAutoUpdateSubs();
    if (!mounted) return;
    setState(() => _autoUpdateEnabled = v);
  }

  /// §375 — спрашиваем платформу о камере один раз при открытии экрана:
  /// меню строится синхронно в itemBuilder, асинхронную проверку туда не
  /// вставить.
  Future<void> _loadCameraAvailability() async {
    final v = await UrlLauncher.hasCamera();
    if (!mounted) return;
    setState(() => _hasCamera = v);
  }

  // ── §393 C7/D1 — источники-цепочки ─────────────────────────────────────

  /// §524 — перечитать общий список источников одним чтением.
  Future<void> _loadSourceOrder() async {
    final sources = await widget.subController.sourceEntries();
    if (!mounted) return;
    setState(() {
      _sources = sources;
      if (sources.isEmpty && widget.subController.entries.isEmpty) {
        _clearSourceSearch();
      }
    });
  }

  void _onControllerForSourceOrder() {
    _forgetGoneEntries();
    unawaited(_loadSourceOrder());
  }

  /// §511 m1 — запись ушла (удалена из меню, пропала при обновлении
  /// подписки): подсветка с её id снимается, а не живёт до таймера, и
  /// `GlobalKey` строки не копится в [_tileKeys] до закрытия экрана.
  void _forgetGoneEntries() {
    final ids = _entryIds(widget.subController);
    _tileKeys.removeWhere((id, _) => !ids.contains(id));
    final hl = _highlightedEntryId;
    if (hl != null && (!ids.contains(hl) ||
        (_highlightMode == _HighlightMode.focus &&
            !widget.subController.entries.contains(_focusedEntry)))) {
      _dismissHighlight(animated: false);
    }
  }

  /// §524 — жест перестановки общего списка в виджет-тесте: адресуется
  /// индексами строк, как `onReorderItem`, минус drag-механика.
  @visibleForTesting
  Future<void> debugReorderRows(int oldIndex, int newIndex) =>
      _reorderRows(widget.subController, oldIndex, newIndex);

  /// §524 — перечитать общий список (как это делает слушатель контроллера).
  @visibleForTesting
  Future<void> debugReloadSources() => _loadSourceOrder();

  @visibleForTesting
  String? get debugHighlightedEntryId => _highlightedEntryId;

  @visibleForTesting
  Iterable<String> get debugTileKeyIds => _tileKeys.keys;

  /// Создание цепочки: тег спрашиваем ДО создания (после он immutable — на
  /// него ссылаются фильтры Направлений, `route_final` и позиции ДРУГИХ
  /// цепочек), затем сразу открываем форму: пустая цепочка ядру не годится
  /// (нужно минимум две позиции), и оставлять пользователя наедине со строкой
  /// «0 hops» смысла нет.
  Future<void> _addChain() async {
    final directions = await SettingsStorage.getDirections();
    if (!mounted) return;
    final req = await showNewChainDialog(
      context,
      usedTags: [
        ..._chains.map((c) => c.tag),
        ...directions.map((d) => d.tag),
      ],
    );
    if (req == null || !mounted) return;
    final SourceChain created;
    try {
      created = await SettingsStorage.addChain(tag: req.tag);
    } on StateError catch (e) {
      // Гонка со вторым источником мутаций (Debug API / restore): форма
      // считала тег свободным, storage — уже нет.
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    await _loadSourceOrder();
    if (!mounted) return;
    await _editChain(created);
  }

  Future<void> _editChain(SourceChain chain) async {
    final outcome = await editChainAndPersist(
      context,
      chain,
      subController: widget.subController,
      homeController: widget.homeController,
    );
    if (outcome == null || !mounted) return;
    await _loadSourceOrder();
    if (!mounted) return;
    // Укороченный маршрут обязан быть замечен: цепочка ниже двух позиций
    // теперь не эмитится, 3+ хопов эмитится короче — пользователь узнаёт об
    // этом здесь, тем же механизмом, что rules/detours-heal (§202/§248).
    _notifyChainPositionsRemoved(outcome.positionsRemoved,
        linkGroups: outcome.linkGroups);
    // Цепочка — узел конфига: правка маршрута обязана доехать до сборки, иначе
    // пользователь увидит старый маршрут под новым именем.
    await _regenerateAndSave();
  }

  /// Фича 033 (задача 782 W3) — создание группы из ссылок: имя спрашиваем
  /// до создания, как у цепочки, затем сразу открываем экран группы.
  Future<void> _addLinkGroup() async {
    final taken = await linkGroupTakenTags(widget.subController);
    if (!mounted) return;
    final tag = await showNewLinkGroupDialog(context, usedTags: taken);
    if (tag == null || !mounted) return;
    final LinkGroup created;
    try {
      created = await SettingsStorage.addLinkGroup(LinkGroup(tag: tag));
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    await _loadSourceOrder();
    if (!mounted) return;
    await _editLinkGroup(created);
  }

  Future<void> _editLinkGroup(LinkGroup group) async {
    final outcome = await editLinkGroupAndPersist(
      context,
      group,
      subController: widget.subController,
      homeController: widget.homeController,
    );
    if (outcome == null || !mounted) return;
    await _loadSourceOrder();
    if (!mounted) return;
    if (outcome.healed case final h?) _notifyLinkGroupDeleted(group.tag, h);
    await _regenerateAndSave();
  }

  /// Долгое нажатие на группу: Delete тем же путём, что меню экрана группы,
  /// и те же уведомления и пересборка.
  Future<void> _showLinkGroupMenu(LinkGroup group) async {
    final outcome = await showLinkGroupContextMenu(context, group,
        subController: widget.subController,
        homeController: widget.homeController);
    if (outcome == null || !mounted) return;
    await _loadSourceOrder();
    if (!mounted) return;
    if (outcome.healed case final h?) _notifyLinkGroupDeleted(group.tag, h);
    await _regenerateAndSave();
  }

  /// Удаление группы: что в хранении перестало на неё ссылаться.
  void _notifyLinkGroupDeleted(String tag, LinkGroupDeleteResult h) {
    final parts = [
      if (h.groups.isNotEmpty) linkGroupsTouchedPart(h.groups),
      if (h.positions > 0)
        h.positions == 1
            ? getLocalText.s('1 chain position removed')
            : getLocalText.plural('%d chain positions removed', h.positions),
      if (h.detours > 0)
        h.detours == 1
            ? getLocalText.s('1 detour reset to None')
            : getLocalText.plural('%d detours reset to None', h.detours),
    ];
    if (parts.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          '${getLocalText.s('Auto group "%s" deleted', tag)} — ${parts.join(', ')}.'),
    ));
  }

  Future<void> _toggleLinkGroup(LinkGroup group) async {
    // Свежая запись: реестр ссылок мог переписать члены после загрузки
    // буфера экрана.
    final fresh = (await SettingsStorage.getLinkGroups())
            .where((g) => g.tag == group.tag)
            .firstOrNull ??
        group;
    await SettingsStorage.updateLinkGroup(
        fresh.copyWith(enabled: !group.enabled));
    await _loadSourceOrder();
    if (!mounted) return;
    await _regenerateAndSave();
  }

  /// §439 (D-114) — уведомление о ссылках, погашенных удалением узла или
  /// источника: кто удалён, у скольких источников снят detour, сколько членов
  /// групп и позиций цепочек ушло, с именами (до трёх, дальше `+N`).
  ///
  /// Тот же механизм, что у rules/detours/includes-heal (§202/§248,
  /// `routing_screen._notifyHealed`). Показывать обязательно — удаление МЕНЯЕТ
  /// МАРШРУТ задетых: узел без detour идёт напрямую, цепочка 3+ хопов
  /// эмитится укороченной, 2-хоповая перестаёт эмититься вовсе.
  void _notifyLinksCleared(NodeLinkNotice notice) {
    if (!mounted) return;
    String list(List<String> carriers, String Function(String) quote) {
      final all = [
        for (final n in carriers)
          if (n.isNotEmpty) n,
      ];
      final shown = all.take(3).map(quote).join(', ');
      return '$shown${all.length > 3 ? ' +${all.length - 3}' : ''}';
    }

    String names(List<String> carriers) {
      final shown = list(carriers, (n) => '"$n"');
      return shown.isEmpty ? '' : ' ($shown)';
    }

    final subject = notice.subject;
    final lead = switch (subject.kind) {
      NodeLinkSubjectKind.server =>
        getLocalText.s('Server "%s" deleted', subject.name),
      NodeLinkSubjectKind.subscription =>
        getLocalText.s('Subscription "%s" deleted', subject.name),
      NodeLinkSubjectKind.folder =>
        getLocalText.s('Folder "%s" deleted', subject.name),
      NodeLinkSubjectKind.servers =>
        getLocalText.plural('%d servers deleted', subject.count),
    };
    final change = notice.change;
    final leftOut = list(change.handshakeCarriers, (n) => n);
    final parts = [
      if (change.detourCarriers.isNotEmpty)
        getLocalText.s('detour removed from %s source(s)',
                '${change.detourCarriers.length}') +
            names(change.detourCarriers),
      if (change.groupMembers > 0)
        getLocalText.s('%s group member(s) removed', '${change.groupMembers}') +
            names(change.touchedGroups),
      if (change.positions > 0)
        getLocalText.s('%s chain position(s) removed', '${change.positions}') +
            names(change.touchedChains),
      // Фича 033 — группы из ссылок, потерявшие член.
      if (change.touchedLinkGroups.isNotEmpty)
        linkGroupsTouchedPart(change.touchedLinkGroups),
    ];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text([
        parts.isEmpty ? '$lead.' : '$lead — ${parts.join(', ')}.',
        // Помощник WARP удалён: ссылка осталась, узел в VPN не идёт.
        if (leftOut.isNotEmpty)
          getLocalText.s('Left out of the VPN: %s', leftOut),
      ].join(' ')),
    ));
  }

  /// §393 D2 — удаление цепочки сняло её позиции у остальных цепочек.
  void _notifyChainPositionsRemoved(int removed,
      {List<String> linkGroups = const []}) {
    if ((removed <= 0 && linkGroups.isEmpty) || !mounted) return;
    final parts = [
      if (removed > 0)
        getLocalText.s('%s chain position(s) removed', '$removed'),
      // Фича 033 — группы из ссылок, потерявшие член-цепочку.
      if (linkGroups.isNotEmpty) linkGroupsTouchedPart(linkGroups),
    ];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(parts.join(', ')),
    ));
  }

  /// §439 — забрать уведомления, накопленные контроллером на удалении, и
  /// показать их; цепочки перечитать, если реестр ссылок их переписал (иначе
  /// буфер экрана затёр бы переписанные позиции следующей правкой). Контроллер
  /// копит, экран показывает: у контроллера нет `BuildContext`, а у экрана —
  /// знания, какие мутации сейчас прошли.
  void _drainLinkNotices() {
    final ctrl = widget.subController;
    if (ctrl.takeChainsRelinked()) {
      unawaited(_loadSourceOrder()); // строки цепочек показывают новое число хопов
    }
    for (final notice in ctrl.takeLinkNotices()) {
      _notifyLinksCleared(notice);
    }
  }

  /// Долгое нажатие на цепочку: Delete тем же путём, что корзина экрана
  /// цепочки, и те же уведомления и пересборка, что после редактора.
  Future<void> _showChainMenu(SourceChain chain) async {
    final outcome = await showChainContextMenu(context, chain,
        subController: widget.subController);
    if (outcome == null || !mounted) return;
    await _loadSourceOrder();
    if (!mounted) return;
    _notifyChainPositionsRemoved(outcome.positionsRemoved,
        linkGroups: outcome.linkGroups);
    await _regenerateAndSave();
  }

  Future<void> _toggleChain(SourceChain chain) async {
    await SettingsStorage.updateChain(
        chain.copyWith(enabled: !chain.enabled));
    await _loadSourceOrder();
    if (!mounted) return;
    await _regenerateAndSave();
  }

  Future<void> _toggleAutoUpdate() async {
    final next = !_autoUpdateEnabled;
    await SettingsStorage.setAutoUpdateSubs(next);
    if (!mounted) return;
    setState(() => _autoUpdateEnabled = next);
  }

  @override
  void deactivate() {
    // Уход с экрана снимает подсветку (§504). setState здесь нельзя: дерево
    // в фазе сборки, debug ловит assert. Поля — напрямую; при activate()
    // элемент перестроится сам.
    _highlightTimer?.cancel();
    _highlightFadeTimer?.cancel();
    _highlightedEntryId = null;
    _focusedEntry = null;
    _highlightMode = _HighlightMode.none;
    _highlightOpacity = 0;
    _highlightScrollBaseline = null;
    super.deactivate();
  }

  @override
  void dispose() {
    widget.subController.removeListener(_onControllerForSourceOrder);
    _inputController.removeListener(_onInputForHighlightDismiss);
    _scrollController.removeListener(_onScrollForHighlightDismiss);
    if (widget.importDraft == null) _inputController.dispose();
    _scrollController.dispose();
    _nodesScrollController.dispose();
    _sourceSearchController.dispose();
    _highlightTimer?.cancel();
    _highlightFadeTimer?.cancel();
    super.dispose();
  }

  Future<bool> _onWillPop() async {
    // Unsaved-input guard (night T4-3): если юзер ввёл что-то в поле и
    // уходит со screen без сабмита — подтверждаем, чтобы не терять URL
    // / proxy-link, который он только что вставил.
    final pending = _inputController.text.trim();
    if (widget.importDraft != null) return true;
    if (pending.isEmpty) return true;
    if (!mounted) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(getLocalText.s("Discard input?")),
        content: Text(
          getLocalText.s(
            "You have unsaved text in the input field. Leave and discard it?",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(getLocalText.s("Stay")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(getLocalText.s("Discard")),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// §074 — open Add server wizard (long-press на «+»). Wizard сам зовёт
  /// `addUserServer`/`addFromInput`; после successful add — callback
  /// делает `_regenerateAndSave` тут.
  void _openAddServerWizard() {
    final baseline = _entryIds(widget.subController);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddServerWizardScreen(
          subController: widget.subController,
          onAdded: () => _regenerateAndSave(entryBaseline: baseline),
        ),
      ),
    );
  }

  /// Открыть App Settings сразу на табе «Subscriptions» (initialTab: 2).
  void _openSubscriptionSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AppSettingsScreen(initialTab: 2),
      ),
    );
  }

  /// §025 — открыть full-screen визард Cloudflare WARP (вкладка `Auto`).
  /// [autoStart] — кнопка пустого экрана: быстрый старт запускается сразу.
  void _openWarpWizard({bool autoStart = false}) {
    final baseline = _entryIds(widget.subController);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WarpWizardScreen(
          subController: widget.subController,
          onAdded: () => _regenerateAndSave(entryBaseline: baseline),
          autoStart: autoStart,
          onConnect: widget.homeController.start,
        ),
      ),
    );
  }

  /// §500 — при отказе с известной причиной открыть шторку сразу после add.
  // During first-run the provider/parser can echo arbitrary input. Keep the
  // diagnostic detail in its existing backend object, not a status/toast.
  String _importErrorText(UiMsg error) => widget.onboardingImport
      ? getLocalText.s('Something went wrong. Please try again.')
      : error.render();

  void _presentParseRejectSheetIfNeeded() {
    if (widget.onboardingImport) return;
    final err = widget.subController.lastError;
    if (err is! ParseInputRejectedMsg || !err.hasDropped || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showNodeWarningsSheet(context, err.dropped, sourceLabel: err.sourceLabel);
    });
  }

  /// §722 D — документ обрезан до узлов: одно сообщение на импорт.
  /// §741 — комментарии вставленного JSON хранятся, о них сообщения нет.
  void _snackExtrasDropped() {
    if (!mounted || !widget.subController.lastExtrasDropped) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          getLocalText.s(
            "Only the nodes are saved. The rest of the input is not kept.",
          ),
        ),
      ),
    );
  }

  Future<void> _openAddSheet({
    bool startWithLink = false,
    bool userInitiated = false,
  }) async {
    if (_addSheetOpen || widget.subController.busy) return;
    if (userInitiated &&
        (_importOperations != 0 || _welcomeOperationInFlight)) {
      return;
    }
    if (userInitiated && !widget.onboardingImport) {
      ThemeFeedbackScope.recordAccepted(
        context,
        ThemeFeedbackAction.sourceAdd,
        stock: ThemeFeedbackStockCues.materialTap,
        legacyMaterialTap: true,
      );
    }
    setState(() {
      _modeIntent = _ServersMode.sources;
      _addSheetOpen = true;
      _arranging = false;
    });
    final ServerImportAction? action;
    try {
      action = await showExpressiveBottomSheet<ServerImportAction>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SubscriptionImportSheet(
          controller: widget.subController,
          draft: _inputController,
          onSubmit: _add,
          hasCamera: _hasCamera ?? true,
          hasPublicServers: CommunityServersLoader.enabled,
          autoUpdateEnabled: _autoUpdateEnabled,
          onboarding: widget.onboardingImport,
          startWithLink:
              startWithLink || _inputController.text.trim().isNotEmpty,
        ),
      );
    } finally {
      if (mounted) setState(() => _addSheetOpen = false);
    }
    if (!mounted) return;
    await _dispatchImportAction(action);
  }

  Future<void> _dispatchImportAction(ServerImportAction? action) async {
    if (action == null) return;
    if (widget.onboardingImport &&
        !const {
          ServerImportAction.link,
          ServerImportAction.clipboard,
          ServerImportAction.qr,
          ServerImportAction.adapter,
          ServerImportAction.file,
          ServerImportAction.manual,
        }.contains(action)) {
      return;
    }
    if (widget.onboardingImport) setState(() => _importOperations++);
    try {
      switch (action) {
        case ServerImportAction.link:
          await _openAddSheet(startWithLink: true);
        case ServerImportAction.clipboard:
          await _pasteFromClipboard();
        case ServerImportAction.qr:
          await _scanQrCode();
        case ServerImportAction.adapter:
          await _addCommunitySubscription();
        case ServerImportAction.file:
          await _importFromFile();
        case ServerImportAction.manual:
          _openAddServerWizard();
        case ServerImportAction.chain:
          await _addChain();
        case ServerImportAction.group:
          await _addLinkGroup();
        case ServerImportAction.folder:
          await _createFolder();
        case ServerImportAction.warp:
          _openWarpWizard();
        case ServerImportAction.publicServers:
          await _pickPublicTestServer();
        case ServerImportAction.autoUpdate:
          await _toggleAutoUpdate();
        case ServerImportAction.settings:
          _openSubscriptionSettings();
      }
    } finally {
      if (mounted && widget.onboardingImport) {
        setState(() => _importOperations--);
      }
    }
  }

  Future<bool> _add() => _holdWelcomeOperation(_addInput);

  Future<bool> _addInput() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return false;
    if (isHappLink(text)) {
      await _addCommunitySubscription(happLink: text);
      return mounted && _inputController.text.isEmpty;
    }
    if (_isLxboxLink(text)) {
      final added = await _addFromLxboxLink(text);
      if (added && mounted) {
        _ignoreInputDismiss = true;
        _inputController.clear();
        _ignoreInputDismiss = false;
      }
      return added;
    }
    final baseline = _entryIds(widget.subController);
    await widget.subController.addFromInput(
      text,
      confirmRedirect: (origin) => confirmPayloadRedirect(context, origin),
    );
    if (!mounted) return false;
    if (widget.subController.lastError == null) {
      _ignoreInputDismiss = true;
      _inputController.clear();
      _ignoreInputDismiss = false;
      _snackExtrasDropped();
      await _regenerateAndSave(entryBaseline: baseline);
      return true;
    }
    _presentParseRejectSheetIfNeeded();
    return false;
  }

  Future<void> _loadPayloadNames() async {
    try {
      final catalog = await PayloadCatalogStore.instance.load();
      if (mounted) setState(() => _payloads = catalog.payloads);
    } on Exception {
      // The subscription remains visible with its stored adapter ID.
    }
  }

  Future<void> _addCommunitySubscription({
    String? happLink,
    String? selectedId,
  }) async {
    var initialUrl = _inputController.text.trim();
    if (happLink != null) {
      try {
        initialUrl = parseHappSubscriptionLink(happLink);
      } on HappLinkException catch (error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.encrypted
                  ? getLocalText.s(
                      'Proprietary encrypted Happ links are unsupported',
                    )
                  : getLocalText.s('Invalid Happ subscription link'),
            ),
          ),
        );
        return;
      }
    }
    final request = await showPayloadForm(
      context,
      initialUrl: initialUrl,
      selectedId: selectedId,
      scheme: happLink == null ? null : 'happ',
    );
    if (request?.url == null || !mounted) return;
    final selection = request!;
    final baseline = _entryIds(widget.subController);
    await widget.subController.addFromInput(
      selection.url!,
      forceSubscription: true,
      payloadId: selection.payloadId,
      confirmRedirect: (origin) => confirmPayloadRedirect(context, origin),
    );
    if (!mounted) return;
    final added = widget.subController.entries
        .where((entry) => !baseline.contains(entry.id))
        .firstOrNull;
    if (added == null) return;
    if (selection.createAutoGroup && added.nodeCount > 0) {
      try {
        await SettingsStorage.addLinkGroup(
          LinkGroup(
            tag: '',
            members: [GroupMember.subscription(added.id)],
            params: const AutoSelectParams(mode: UrltestMode.fastest),
          ),
        );
        if (!mounted) return;
        await _loadSourceOrder();
      } on StateError catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      }
    }
    if (!mounted) return;
    _inputController.clear();
    unawaited(_loadPayloadNames());
    await _regenerateAndSave(entryBaseline: baseline);
  }

  Future<void> _reviewHappAdapter(SubscriptionEntry entry) async {
    final controller = widget.subController;
    if (_adapterReviewOpen || controller.busy || controller.stale ||
        _welcomeOperationInFlight ||
        !controller.entries.contains(entry) || !recommendHappAdapter(entry)) {
      return;
    }
    _adapterReviewOpen = true;
    if (widget.onboardingImport) setState(() {});
    final original = entry.list;
    try {
      // The provider text only suggests this built-in adapter. The choice,
      // identity policy and any later request require the user's own action.
      final selection = await showPayloadForm(
        context,
        selectedId: happAdapterId,
        scheme: 'happ',
        editAdapter: true,
      );
      if (!mounted || controller.busy || controller.stale || selection == null ||
          !controller.entries.contains(entry) ||
          !identical(entry.list, original) ||
          !recommendHappAdapter(entry)) {
        return;
      }
      final selectedId = selection.payloadId;
      if (selectedId == null) return;
      // The current catalog may have been updated while the sheet was open.
      // Never persist an unavailable ID suggested from an old catalog.
      final catalog = await PayloadCatalogStore.instance.load();
      if (!mounted || controller.busy || controller.stale ||
          !controller.entries.contains(entry) ||
          !identical(entry.list, original) ||
          !recommendHappAdapter(entry)) {
        return;
      }
      if (!catalog.payloads.containsKey(selectedId)) {
        showExpressiveSnack(context,
          getLocalText.s('Could not open the community catalog'));
        return;
      }
      await controller.setSubscriptionPayload(entry, selectedId);
      if (!mounted || controller.stale || !controller.entries.contains(entry)) return;
      final updated = entry.list;
      if (updated is! SubscriptionServers || updated.payloadId != selectedId) return;
      setState(() => _payloads = catalog.payloads);
      // The source is already saved. Apply doesn't fetch, add or authorize
      // any new request. The card's existing refresh action is the retry.
      showExpressiveSnack(context, getLocalText.s(
        'Adapter saved. Refresh the subscription to try again.',
      ));
    } on Exception {
      if (mounted && !controller.stale) {
        showExpressiveSnack(context, getLocalText.s('Failed'));
      }
    } finally {
      _adapterReviewOpen = false;
      if (mounted && widget.onboardingImport) setState(() {});
    }
  }

  Future<void> _refreshEntry(SubscriptionEntry entry) async {
    if (_welcomeOperationInFlight ||
        entry.lastUpdateStatus == UpdateStatus.inProgress) {
      return;
    }
    final index = widget.subController.entries.indexOf(entry);
    if (index < 0) return;
    if (!widget.onboardingImport) {
      ThemeFeedbackScope.recordAccepted(
        context,
        ThemeFeedbackAction.sourceRefreshOne,
        stock: ThemeFeedbackStockCues.materialTap,
        legacyMaterialTap: true,
      );
    }
    await _holdWelcomeOperation(() async {
      final result = await widget.subController.updateAt(
        index,
        confirmRedirect: (origin) => confirmPayloadRedirect(context, origin),
      );
      if (mounted) {
        showSubscriptionUpdateSnack(
          context,
          single: true,
          changed: result == SubscriptionUpdateOutcome.changed ? 1 : 0,
          failed: result == SubscriptionUpdateOutcome.failed ? 1 : 0,
          servers: entry.nodeCount,
        );
      }
    });
  }

  Future<void> _increaseNodeBudget() async {
    final current = SettingsStorage.nodeBudget.value;
    final shortage = widget.subController.entries
        .where((e) => e.enabled)
        .map((e) => e.budgetCut)
        .whereType<({int kept, int total})>()
        .fold<int>(0, (count, cut) => count + cut.total - cut.kept);
    var value = '${current + (shortage > 0 ? shortage : 1)}';
    final form = GlobalKey<FormState>();
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(getLocalText.s('Increase limit')),
        scrollable: true,
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: value,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: getLocalText.s('Node budget'),
            ),
            onChanged: (text) => value = text,
            validator: (text) => (int.tryParse(text ?? '') ?? 0) > current
                ? null
                : getLocalText.s('Enter a limit greater than %d', current),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(getLocalText.s('Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, int.parse(value));
              }
            },
            child: Text(getLocalText.s('Save')),
          ),
        ],
      ),
    );
    if (selected != null && selected > SettingsStorage.nodeBudget.value) {
      await SettingsStorage.setNodeBudget(selected);
    }
  }

  /// После любого add'а — пересобрать конфиг и сохранить, чтобы новые
  /// узлы попали в выбираемые group'ы без ручного нажатия rebuild.
  ///
  /// [entryBaseline] — id записей до add; при успехе §504 прокручивает к первой
  /// новой и подсвечивает её, SnackBar — после прокрутки.
  Future<void> _regenerateAndSave({Set<String>? entryBaseline}) async {
    final applied = await regenerateSourcesConfig(
        widget.subController, widget.homeController);
    if (!mounted || applied == null) return;
    final n = widget.subController.entries
        .where((e) => e.enabled)
        .fold<int>(0, (s, e) => s + e.nodeCount);
    final newEntryId = entryBaseline == null
        ? null
        : _firstNewEntryId(entryBaseline, widget.subController);
    if (newEntryId != null) {
      await _beginNewEntryHighlight(newEntryId);
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(applied
              ? getLocalText.plural("Config regenerated & applied: %d nodes", n)
              : getLocalText.plural("Config regenerated: %d nodes", n)),
          duration: const Duration(seconds: 2)),
    );
  }

  /// Ссылка L×Box, которую понимает вставка: подписка, сервер или правила.
  bool _isLxboxLink(String text) =>
      isLxboxServerLink(text) || isRulesLink(text);

  /// Задача 819 — ссылка `lxbox://` снаружи, из буфера, поля ввода или
  /// QR-кода. До «Add» ничего не добавляется и не скачивается. Правила уходят
  /// в свой предпросмотр. `true` — добавлено.
  Future<bool> _addFromLxboxLink(
    String text, {
    UserSource origin = UserSource.paste,
  }) async {
    if (isRulesLink(text)) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RoutingScreen(
            subController: widget.subController,
            homeController: widget.homeController,
            initialTab: RoutingTab.rules,
            rulesLink: text,
          ),
        ),
      );
      return false;
    }
    final LxboxLink link;
    try {
      link = parseLxboxLink(text);
    } on LxboxLinkException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(widget.onboardingImport
              ? _importErrorText(RawMsg(e.message))
              : lxboxLinkErrorText(e.message))));
      return false;
    }
    final title = getLocalText.s("Add servers");
    final (input, name) = switch (link) {
      LxboxSubLink(:final url, :final name) => (url, name),
      LxboxNodeLink(:final text) => (text, ''),
    };
    final analysis = analyzeLxboxLink(link);
    if (analysis.type == 'unknown') {
      showUnknownFormatDialog(context, input, title: title);
      return false;
    }
    final confirmed = await showConfirmAddDialog(context, analysis, title: title);
    if (confirmed != true || !mounted) return false;
    final baseline = _entryIds(widget.subController);
    await widget.subController
        .addFromInput(input, origin: origin, subscriptionName: name,
          confirmRedirect: (origin) => confirmPayloadRedirect(context, origin));
    final addErr = widget.subController.lastError;
    if (addErr == null) {
      _snackExtrasDropped();
      await _regenerateAndSave(entryBaseline: baseline);
      return true;
    }
    if (mounted) {
      _presentParseRejectSheetIfNeeded();
      if (widget.onboardingImport ||
          addErr is! ParseInputRejectedMsg ||
          !addErr.hasDropped) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_importErrorText(addErr))));
      }
    }
    return false;
  }

  /// Задача 821 — подписка, которая не загрузилась, на деле HTTP(S)-прокси:
  /// после подтверждения запись становится сервером.
  Future<void> _addAsProxy(SubscriptionEntry entry) async {
    _onUserInteractionDismissHighlight();
    final link = entry.proxyLink;
    if (link == null) return;
    final skipCertCheck = await showAddAsProxyDialog(context,
        link: link, name: entry.name, certCheckFailed: entry.certCheckFailed);
    if (skipCertCheck == null || !mounted) return;
    final baseline = _entryIds(widget.subController);
    final replaced = await widget.subController
        .replaceSubscriptionWithProxy(entry.id, skipCertCheck: skipCertCheck);
    if (replaced && mounted) await _regenerateAndSave(entryBaseline: baseline);
  }

  ClipboardAnalysis? _analyzeImportPreview(String text) {
    try {
      return analyzeClipboard(text);
    } catch (_) {
      if (!widget.onboardingImport) rethrow;
      if (mounted) showUnknownFormatDialog(context, text);
      return null;
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(getLocalText.s("Clipboard is empty"))),
        );
      }
      return;
    }

    if (isHappLink(text)) {
      if (mounted) await _addCommunitySubscription(happLink: text);
      return;
    }
    if (_isLxboxLink(text)) {
      if (mounted) await _addFromLxboxLink(text);
      return;
    }
    final analysis = _analyzeImportPreview(text);
    if (!mounted || analysis == null) return;

    if (analysis.type == 'unknown') {
      showUnknownFormatDialog(context, text);
      return;
    }

    final confirmed = await showConfirmAddDialog(context, analysis);

    if (confirmed != true || !mounted) return;
    final baseline = _entryIds(widget.subController);
    await widget.subController.addFromInput(
      text,
      confirmRedirect: (origin) => confirmPayloadRedirect(context, origin),
    );
    final addErr = widget.subController.lastError;
    if (addErr == null) {
      _snackExtrasDropped();
      await _regenerateAndSave(entryBaseline: baseline);
    } else if (mounted) {
      _presentParseRejectSheetIfNeeded();
      if (widget.onboardingImport ||
          addErr is! ParseInputRejectedMsg ||
          !addErr.hasDropped) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_importErrorText(addErr))));
      }
    }
  }

  /// §375 — импорт по QR-коду с камеры. Сканер только поставляет строку:
  /// разбор формата и подтверждение — тот же путь, что у буфера обмена, так
  /// что юзер видит, что именно приехало в коде, до записи в конфиг (QR —
  /// недоверенный ввод из внешнего мира).
  Future<void> _scanQrCode() async {
    final outcome = await Navigator.of(context).push<ScanOutcome>(
      MaterialPageRoute(builder: (_) => const QrScanScreen()),
    );
    if (!mounted) return;

    // Уход системной кнопкой «назад» — pop без значения.
    if (outcome is! ScannedCode) {
      final problem =
          outcome == null ? null : scanProblemText(outcome);
      if (problem != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(problem)),
        );
      }
      return;
    }

    final text = outcome.value;
    if (isHappLink(text)) {
      await _addCommunitySubscription(happLink: text);
      return;
    }
    if (_isLxboxLink(text)) {
      await _addFromLxboxLink(text, origin: UserSource.qr);
      return;
    }
    final analysis = _analyzeImportPreview(text);
    if (!mounted || analysis == null) return;

    if (analysis.type == 'unknown') {
      showUnknownFormatDialog(context, text);
      return;
    }

    final confirmed = await showConfirmAddDialog(context, analysis);
    if (confirmed != true || !mounted) return;

    final baseline = _entryIds(widget.subController);
    await widget.subController.addFromInput(
      text,
      origin: UserSource.qr,
      confirmRedirect: (origin) => confirmPayloadRedirect(context, origin),
    );
    final addErr = widget.subController.lastError;
    if (addErr == null) {
      await _regenerateAndSave(entryBaseline: baseline);
    } else if (mounted) {
      _presentParseRejectSheetIfNeeded();
      if (widget.onboardingImport ||
          addErr is! ParseInputRejectedMsg ||
          !addErr.hasDropped) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_importErrorText(addErr))));
      }
    }
  }

  /// §234 — создать пустую папку серверов.
  Future<void> _createFolder() async {
    final name = await showFolderNameDialog(context);
    if (name == null) return;
    final baseline = _entryIds(widget.subController);
    await widget.subController.addFolder(name);
    if (!mounted) return;
    final newId = _firstNewEntryId(baseline, widget.subController);
    if (newId != null) await _beginNewEntryHighlight(newId);
  }

  /// Импорт подписки/конфига из файла. Содержимое (URI-список, JSON-конфиг,
  /// proxy-link) идёт в тот же `addFromInput`, что и paste/manual — парсер
  /// сам определяет формат. Файл приходит уже прочитанным ([PickedFile]).
  ///
  /// §234 — multi-select: несколько файлов → все серверы в новую папку
  /// (имена нод — из имён файлов). Один файл — прежние пути (§129
  /// file-подписка при >1 ноды / одиночный сервер).
  Future<void> _importFromFile() async {
    try {
      // §372 — Android TV без файлового менеджера: подсказка вместо тупика.
      final outcome = await pickFileSafely(allowMultiple: true);
      if (outcome is! PickedFiles) {
        final problem = pickProblemText(outcome);
        if (problem != null && mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(problem)));
        }
        return;
      }
      final zip = zipArchiveRefusalText(outcome.files);
      if (zip != null) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(zip)));
        }
        return;
      }
      if (outcome.files.length > 1) {
        await _importFilesIntoFolder(outcome.files);
        return;
      }
      final file = outcome.single;
      final text = file.text.trim();
      if (text.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(getLocalText.s("File is empty"))),
          );
        }
        return;
      }
      if (!mounted) return;
      final baseline = _entryIds(widget.subController);
      // §129 — если в файле > 1 ноды, создаём ФАЙЛОВУЮ подписку (снапшот в
      // кэше, живёт как обычная подписка). ≤ 1 ноды → старое поведение
      // (addFromInput → одиночный сервер/нода).
      final asFileSub = await widget.subController.addFileSubscription(
        text,
        file.name,
      );
      if (!asFileSub) {
        if (!mounted) return;
        if (widget.onboardingImport) {
          final preview = analyzeRemoteFileFallback(text);
          if (preview != null) {
            final confirmed = await showConfirmAddDialog(
              context,
              preview,
              title: getLocalText.s('Review subscription'),
            );
            if (confirmed != true || !mounted || widget.subController.stale ||
                widget.subController.busy) {
              return;
            }
          }
        }
        // §243 — имя файла уходит nameHint'ом: для WG/AWG `.conf` оно
        // становится tag'ом узла (фрагмент синтетического URI). Прежний
        // §234-renameAt в entry.name убран — displayName одиночного сервера
        // name игнорирует, правда живёт в tag'е.
        await widget.subController.addFromInput(
          text,
          nameHint: SubscriptionController.fileBaseName(file.name),
          confirmRedirect: widget.onboardingImport
              ? (origin) => confirmPayloadRedirect(context, origin)
              : null,
        );
      }
      final importErr = widget.subController.lastError;
      if (importErr == null) {
        await _regenerateAndSave(entryBaseline: baseline);
      } else if (mounted) {
        _presentParseRejectSheetIfNeeded();
        if (widget.onboardingImport ||
            importErr is! ParseInputRejectedMsg ||
            !importErr.hasDropped) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(_importErrorText(importErr))));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.onboardingImport
                  ? _importErrorText(formatUserError(e))
                  : getLocalText.s("Error: %s", formatUserError(e).render()),
            ),
          ),
        );
      }
    }
  }

  /// §234 — несколько выбранных файлов → новая папка со всеми серверами.
  Future<void> _importFilesIntoFolder(List<PickedFile> files) async {
    final name = await showFolderNameDialog(context,
        title: getLocalText.plural("Import %d files into folder", files.length));
    if (name == null || !mounted) return;
    final baseline = _entryIds(widget.subController);
    await widget.subController.addFolder(name);
    final folderIndex = widget.subController.entries.length - 1;
    var addedFiles = 0;
    final errors = <String>[];
    for (final file in files) {
      final text = file.text.trim();
      if (text.isEmpty) {
        errors.add(widget.onboardingImport ? getLocalText.s("File is empty") : getLocalText.s("%s: empty file", file.name));
        continue;
      }
      final err = await widget.subController.addMembersToFolder(
        folderIndex,
        text,
        nameFallback: SubscriptionController.fileBaseName(file.name),
      );
      if (err == null) {
        addedFiles++;
      } else {
        errors.add(
          widget.onboardingImport
              ? _importErrorText(err)
              : '${file.name}: ${err.render()}',
        );
      }
    }
    if (!mounted) return;
    if (errors.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errors.join('\n'))));
    }
    if (addedFiles > 0) {
      await _regenerateAndSave(entryBaseline: baseline);
    }
  }

  Future<void> _updateAll({bool userInitiated = false, bool stockClick = false}) async {
    if (_refreshingAll || widget.subController.busy ||
        _welcomeOperationInFlight) {
      return;
    }
    if (userInitiated && !widget.onboardingImport) {
      ThemeFeedbackScope.recordAccepted(
        context,
        ThemeFeedbackAction.sourceRefreshAll,
        stock: stockClick
            ? ThemeFeedbackStockCues.materialTap
            : ThemeFeedbackStockCues.silent,
        legacyMaterialTap: stockClick,
      );
    }
    setState(() => _refreshingAll = true);
    try {
      await _refreshAllSubscriptions();
    } finally {
      if (mounted) setState(() => _refreshingAll = false);
    }
  }

  Future<void> _refreshAllSubscriptions() async {
    // Ручной force-refresh: сбрасываем session-cap (5 фейлов) и форсим через
    // AutoUpdater — так получаем `_running` guard от дубль-кликов и общий
    // логирующий путь. После fetch'а — локальный generateConfig (без HTTP).
    widget.autoUpdater.resetAllFailCounts();
    final ran = await widget.autoUpdater
        .maybeUpdateAll(UpdateTrigger.manual, force: true,
          confirmRedirect: (origin) => confirmPayloadRedirect(context, origin));
    if (!mounted) return;
    // §603 — проход уже идёт (автообновление или прошлое нажатие): этот вызов
    // ничего не обновил. Пересборка и «Config generated» выдавали бы его за
    // успешное обновление; идущий проход сам применит реакцию подписок.
    if (!ran) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(getLocalText
              .s("Subscriptions are already updating. Try again later.")),
        ),
      );
      return;
    }
    // §667 Р4 — своей пересборки здесь больше нет: реакция подписок внутри
    // прохода (§323, `_reactToSubscriptionUpdate`) уже собрала и применила
    // через общий гейт. Вторая запись того же конфига давала `changed=false`
    // и гасила флаг «устарел» при ядре на старом конфиге (Д5). Состав не
    // менялся → реакции нет, собирать не из чего.
    // 801 — итог прохода вместо «Config generated»: обновилось / всё
    // актуально / не загрузилось; хвост — если ядро крутит старый состав.
    final pass = widget.autoUpdater.lastPass;
    showSubscriptionUpdateSnack(context,
        single: false,
        changed: pass.changed,
        failed: pass.failed,
        servers: widget.subController.entries
            .where((e) => e.enabled)
            .fold<int>(0, (s, e) => s + e.nodeCount));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.subController,
      builder: (context, _) {
        final ctrl = widget.subController;
        // A direct server, chain or folder has no subscription to refresh.
        // Eligibility of subscriptions remains the updater's responsibility.
        final hasSubscriptions = ctrl.entries.any(
          (entry) => entry.list is SubscriptionServers,
        );
        final addAlias = _hasSourceAlias(context, ThemeLabelId.sourceAddAlias);
        final refreshAlias = _hasSourceAlias(
          context,
          ThemeLabelId.sourceRefreshAlias,
        );
        final allRows = _rows(ctrl);
        final media = MediaQuery.of(context);
        // Long, localized action labels add real height. On compact or
        // keyboard-constrained screens retain the canonical header buttons;
        // never reserve an action strip that consumes the list viewport.
        final canPinLabels =
            media.size.width >= 360 &&
            media.size.height -
                    media.viewPadding.top -
                    math.max(
                      media.viewPadding.bottom,
                      media.viewInsets.bottom,
                    ) >=
                600 &&
            media.textScaler.scale(16) <= 21.6;
        final design = ClientDesign.of(context);
        // Keep the bottom thumb controls out of the way on short displays,
        // with large text, or while the keyboard occupies the viewport.
        final bottomControls =
            design == HomeDesign.instrument &&
            _split &&
            !widget.onboardingImport &&
            canPinLabels &&
            media.viewInsets.bottom == 0 &&
            media.size.height -
                    media.viewPadding.top -
                    media.viewPadding.bottom >=
                700;
        final pinAdd =
            canPinLabels &&
            (addAlias || bottomControls) &&
            (allRows.isNotEmpty || (ctrl.busy && !_addSheetOpen));
        final pinRefresh =
            canPinLabels &&
            (refreshAlias || bottomControls) &&
            (hasSubscriptions || _refreshingAll);
        final pinnedActions = pinAdd || pinRefresh
            ? _sourceActions(
                ctrl,
                add: pinAdd,
                refresh: pinRefresh,
                reachDeck: bottomControls,
              )
            : null;
        // Pinned actions keep the same one real callback and semantic node
        // when a source list is long. Keep viewport ancestry stable as
        // profiles and screen constraints change.
        final sourceList = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!bottomControls && pinnedActions != null) pinnedActions,
            Expanded(
              key: const ValueKey('servers-sources-viewport'),
              child: RefreshIndicator(
                // A pull only ever refreshes subscriptions.
                notificationPredicate: (notification) =>
                    (hasSubscriptions || _refreshingAll) &&
                    notification.depth == 0,
                onRefresh: () => _updateAll(userInitiated: true),
                child: _buildList(ctrl, allRows: allRows, addAlias: addAlias),
              ),
            ),
            if (bottomControls && pinnedActions != null) pinnedActions,
          ],
        );
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _drainLinkNotices(),
        );
        return PopScope(
          canPop:
              widget.embedded ||
              (widget.importDraft != null &&
                  !ctrl.busy &&
                  !_addSheetOpen &&
                  _importOperations == 0 &&
                  !_welcomeOperationInFlight),
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop || widget.embedded) return;
            if (_welcomeOperationInFlight) return;
            if (await _onWillPop() && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: Scaffold(
            appBar: ExpressiveTopBar(
              automaticallyImplyLeading: !widget.embedded,
              leading:
                  widget.onboardingImport &&
                      (ModalRoute.of(context)?.impliesAppBarDismissal ?? false)
                  ? ExpressiveIconButton(
                      icon: const BackButtonIcon(),
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onPressed: _welcomeOperationInFlight
                          ? null
                          : () => unawaited(Navigator.of(context).maybePop()),
                    )
                  : null,
              title: Text(
                widget.onboardingImport
                    ? getLocalText.s('Add servers')
                    : getLocalText.s('Servers'),
              ),
              actions: [
                if (_showingSources && !pinAdd)
                  ExpressiveIconButton(
                    key: const ValueKey('servers-add'),
                    feedbackManagedByOwner: !widget.onboardingImport,
                    allowCustomFeedback: !widget.onboardingImport,
                    tooltip: getLocalText.s('Add servers'),
                    onPressed:
                        ctrl.busy ||
                            _addSheetOpen ||
                            _importOperations != 0 ||
                            _welcomeOperationInFlight
                        ? null
                        : () => unawaited(_openAddSheet(userInitiated: true)),
                    icon: const Icon(Icons.add_rounded),
                  ),
                if (_showingSources &&
                    !pinRefresh &&
                    (hasSubscriptions || _refreshingAll))
                  ExpressiveIconButton(
                    feedbackManagedByOwner: !widget.onboardingImport,
                    allowCustomFeedback: !widget.onboardingImport,
                    tooltip: _refreshingAll
                        ? getLocalText.s('Refreshing…')
                        : getLocalText.s('Refresh all subscriptions'),
                    onPressed:
                        ctrl.busy || _refreshingAll || _welcomeOperationInFlight
                        ? null
                        : () => unawaited(
                            _updateAll(userInitiated: true, stockClick: true),
                          ),
                    icon: ExpressiveRotatingIcon(
                      active: _refreshingAll,
                      child: const Icon(Icons.refresh_rounded),
                    ),
                  ),
                if (widget.onboardingImport)
                  ExpressiveIconButton(
                    key: const ValueKey('welcome-import-done'),
                    allowCustomFeedback: false,
                    tooltip: getLocalText.s('Done'),
                    onPressed: _welcomeOperationInFlight
                        ? null
                        : () => unawaited(Navigator.of(context).maybePop()),
                    icon: const Icon(Icons.check_rounded),
                  ),
              ],
            ),
            body: !_split
                ? sourceList
                : Column(
                    children: [
                      if (!bottomControls) _modeSwitch(context),
                      Expanded(
                        key: const ValueKey('servers-destination-panes'),
                        child: IndexedStack(
                          index: _showingSources ? 1 : 0,
                          children: [
                            _destinationPane(
                              active: !_showingSources,
                              child: CustomScrollView(
                                key: const PageStorageKey(
                                  'servers-nodes-scroll',
                                ),
                                controller: _nodesScrollController,
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                slivers: [
                                  const SliverToBoxAdapter(
                                    child: SizedBox(height: 12),
                                  ),
                                  ...widget.serverSlivers,
                                  SliverToBoxAdapter(
                                    child: SizedBox(
                                      height:
                                          MediaQuery.paddingOf(context).bottom +
                                          24,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _destinationPane(
                              active: _showingSources,
                              child: sourceList,
                            ),
                          ],
                        ),
                      ),
                      if (bottomControls) _modeSwitch(context),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _destinationPane({required bool active, required Widget child}) =>
      TickerMode(
        enabled: active,
        child: ExcludeSemantics(
          excluding: !active,
          child: ExcludeFocus(excluding: !active, child: child),
        ),
      );

  Widget _modeSwitch(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tokens = ExpressiveThemeExtension.of(context);
    final design = ClientDesign.of(context);
    final flat =
        design == HomeDesign.editorial || design == HomeDesign.obsidian;
    final segmentRadius = switch (design) {
      HomeDesign.compact => 10.0,
      HomeDesign.mosaic => 16.0,
      HomeDesign.instrument => 10.0,
      HomeDesign.prism => 12.0,
      HomeDesign.editorial || HomeDesign.obsidian => 0.0,
      _ => 25.0,
    };
    final railRadius = design.isLegacy
        ? 28.0
        : flat
        ? 0.0
        : segmentRadius + 3;
    final railColor = flat ? colors.surface : colors.surfaceContainerHigh;
    final nodes = getLocalText.s('Nodes');
    final sources = getLocalText.s('Sources');
    final labelStyle =
        theme.textTheme.labelLarge ?? const TextStyle(fontSize: 14);

    // Measure the heavier selected label even for an unselected mode, so
    // tapping never shifts the dividing line or makes a word wrap.
    double minimumWidth(String label) {
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: labelStyle.copyWith(
            fontWeight: tokens.weight(FontWeight.w700),
          ),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: 1,
      )..layout();
      final width = (painter.width.ceilToDouble() + 18).clamp(
        48.0,
        double.infinity,
      );
      painter.dispose();
      return width;
    }

    Widget segment(_ServersMode mode, String label) => Semantics(
      selected: mode == _mode,
      button: true,
      child: ExpressivePressable(
        key: ValueKey(
          mode == _ServersMode.nodes
              ? 'servers-mode-nodes'
              : 'servers-mode-sources',
        ),
        borderRadius: BorderRadius.circular(segmentRadius),
        // Update paired ink/container roles atomically.
        surfaceAnimationDuration: Duration.zero,
        color: !flat && mode == _mode
            ? colors.primaryContainer
            : Colors.transparent,
        onTap: () => _selectMode(mode),
        feedbackManagedByOwner: true,
        padding: flat
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: flat ? 48 : 32),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: flat
                  ? Border(
                      bottom: BorderSide(
                        color: mode == _mode
                            ? colors.primary
                            : colors.outlineVariant,
                        width: mode == _mode ? 3 : 1,
                      ),
                    )
                  : null,
            ),
            child: Padding(
              padding: flat
                  ? const EdgeInsets.symmetric(horizontal: 8)
                  : EdgeInsets.zero,
              child: Center(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final ink = labelStyle.copyWith(
                      color: mode == _mode && !flat
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                      fontWeight: tokens.weight(
                        mode == _mode ? FontWeight.w700 : FontWeight.w500,
                      ),
                    );
                    final aliasId = mode == _ServersMode.nodes
                        ? ThemeLabelId.serversTabNodes
                        : ThemeLabelId.serversTabSources;
                    final caption = tokens.labelForWidth(
                      context,
                      aliasId,
                      label,
                      ink,
                      bounds.maxWidth,
                      maxLines: 2,
                    );
                    return Text(
                      caption,
                      semanticsLabel: caption == label ? null : label,
                      textAlign: TextAlign.center,
                      style: ink,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      key: const ValueKey('servers-mode-switch'),
      padding: EdgeInsets.fromLTRB(flat ? 8 : 16, 4, flat ? 8 : 16, 4),
      child: Material(
        color: railColor,
        borderRadius: BorderRadius.circular(railRadius),
        child: Padding(
          padding: flat ? EdgeInsets.zero : const EdgeInsets.all(3),
          child: LayoutBuilder(
            builder: (context, limits) {
              final nodesWidth = minimumWidth(nodes);
              final sourcesWidth = minimumWidth(sources);
              if (nodesWidth + sourcesWidth > limits.maxWidth) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    segment(_ServersMode.nodes, nodes),
                    const SizedBox(height: 2),
                    segment(_ServersMode.sources, sources),
                  ],
                );
              }
              // Preserve equal segments whenever both labels fit; otherwise
              // borrow only the space needed by the longer translation.
              final firstWidth = (limits.maxWidth / 2).clamp(
                nodesWidth,
                limits.maxWidth - sourcesWidth,
              );
              return Row(
                children: [
                  SizedBox(
                    width: firstWidth,
                    child: segment(_ServersMode.nodes, nodes),
                  ),
                  Expanded(child: segment(_ServersMode.sources, sources)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _showContextMenu(
    BuildContext context,
    int index,
    SubscriptionEntry entry,
  ) {
    showEntryContextMenu(
      context,
      index,
      entry,
      subController: widget.subController,
      autoUpdater: widget.autoUpdater,
      onCopyAdded: _beginNewEntryHighlight,
    );
  }

  Future<void> _launchUrl(String url) async {
    final opened =
        await UrlLauncher.open(url, fallbackUrl: telegramWebFallback(url));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(getLocalText.s("Copied: %s", url))),
      );
    }
  }

  Future<void> _pickPublicTestServer() async {
    String? selected;
    await pickPublicTestServer(
      context,
      onSelectSource: (source) => selected = source,
    );
    if (!mounted || selected == null) return;
    _inputController.text = selected!;
    await _openAddSheet(startWithLink: true);
  }

  /// §524 — строки общего списка: ОДИН [_sources], без сшивки трёх источников.
  /// Взаимный порядок цепочек внутри него держит инвариант «позиция ссылается
  /// только на цепочку ВЫШЕ».
  ///
  /// Фолбэк «[_sources] пусто» — только первый кадр до [_loadSourceOrder]:
  /// рисуем записи контроллера в их порядке, чтобы список не мигал пустым.
  List<_SourceRow> _rows(SubscriptionController ctrl) {
    final byId = <String, int>{
      for (var i = 0; i < ctrl.entries.length; i++) ctrl.entries[i].id: i,
    };
    if (_sources.isEmpty) {
      return [
        for (var i = 0; i < ctrl.entries.length; i++)
          _SourceRow.entry(ctrl.entries[i], i),
      ];
    }
    final rows = <_SourceRow>[];
    final folders = _folderIdsOf(_sources);
    for (final e in _sources) {
      switch (e) {
        case ChainEntry(:final chain)
            when chain.inFolder && folders.contains(chain.folderId):
          // Цепочка папки — строкой на экране папки, не здесь.
          break;
        case ChainEntry(:final chain):
          rows.add(_SourceRow.chain(chain));
        case ContainerEntry(:final list):
          // Индекс записи в контроллере — счёт его мутаций, не общего списка.
          final at = byId[list.id];
          if (at != null) rows.add(_SourceRow.entry(ctrl.entries[at], at));
        case GroupEntry(:final group):
          // Фича 033 — строка группы из ссылок, как строка цепочки.
          rows.add(_SourceRow.group(group));
        case OpaqueEntry():
          // §141 P1.8c — запись, которую кодек не читает: показывать нечего,
          // и перестановка её не адресует (она остаётся в своём слоте).
          break;
      }
    }
    return rows;
  }

  bool _hasSourceAlias(BuildContext context, ThemeLabelId id) {
    if (widget.onboardingImport) return false;
    final alias = ExpressiveThemeExtension.of(
      context,
    ).labelOverride(context, id);
    final canonical = id == ThemeLabelId.sourceAddAlias
        ? getLocalText.s('Add servers')
        : getLocalText.s('Refresh all subscriptions');
    return alias != null && alias != canonical;
  }

  Widget _sourceActions(
    SubscriptionController ctrl, {
    required bool add,
    required bool refresh,
    bool reachDeck = false,
  }) => Padding(
    key: const ValueKey('servers-source-reach-actions'),
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (add)
          FilledButton.icon(
            key: const ValueKey('servers-add'),
            style: ButtonStyle(
              enableFeedback:
                  ThemeFeedbackScope.maybeOf(context, listen: true) == null,
              minimumSize: reachDeck
                  ? const WidgetStatePropertyAll(Size(48, 48))
                  : null,
            ),
            onPressed:
                ctrl.busy ||
                    _addSheetOpen ||
                    _importOperations != 0 ||
                    _welcomeOperationInFlight
                ? null
                : () => unawaited(_openAddSheet(userInitiated: true)),
            icon: const Icon(Icons.add_rounded),
            label: ThemeActionLabel(
              canonical: getLocalText.s('Add servers'),
              id: ThemeLabelId.sourceAddAlias,
            ),
          ),
        if (refresh)
          OutlinedButton.icon(
            style: ButtonStyle(
              enableFeedback:
                  ThemeFeedbackScope.maybeOf(context, listen: true) == null,
              minimumSize: reachDeck
                  ? const WidgetStatePropertyAll(Size(48, 48))
                  : null,
            ),
            onPressed: ctrl.busy || _refreshingAll || _welcomeOperationInFlight
                ? null
                : () => unawaited(
                    _updateAll(userInitiated: true, stockClick: true),
                  ),
            icon: ExpressiveRotatingIcon(
              active: _refreshingAll,
              child: const Icon(Icons.refresh_rounded),
            ),
            label: _refreshingAll
                ? Text(getLocalText.s('Refreshing…'))
                : ThemeActionLabel(
                    canonical: getLocalText.s('Refresh all subscriptions'),
                    id: ThemeLabelId.sourceRefreshAlias,
                  ),
          ),
      ],
    ),
  );

  Widget _buildList(
    SubscriptionController ctrl, {
    required List<_SourceRow> allRows,
    required bool addAlias,
  }) {
    final rows = _sourceQuery.isEmpty
        ? allRows
        : allRows
              .where((row) {
                final name =
                    row.entry?.displayName ?? row.chain?.tag ?? row.group!.tag;
                return name.toLowerCase().contains(_sourceQuery);
              })
              .toList(growable: false);
    final colors = Theme.of(context).colorScheme;
    final design = widget.onboardingImport
        ? HomeDesign.standard
        : ClientDesign.of(context);
    final listInset = switch (design) {
      HomeDesign.obsidian => 8.0,
      HomeDesign.editorial => 16.0,
      HomeDesign.compact => 12.0,
      HomeDesign.prism => 14.0,
      _ => 16.0,
    };
    final renewed = hasServerWorkspaceDesign(design);
    final showSourceSearch =
        _split && (allRows.length > 1 || _sourceSearchOpen);
    final separateSearch =
        renewed && showSourceSearch && !_sourceSearchOpen && !_arranging;
    void toggleSourceSearch() => setState(() {
      _arranging = false;
      if (_sourceSearchOpen) {
        FocusManager.instance.primaryFocus?.unfocus();
        _clearSourceSearch();
      } else {
        _sourceSearchOpen = true;
      }
    });
    final title = _split
        ? getLocalText.s('Sources')
        : getLocalText.s('Subscriptions');
    final listActions = <Widget>[
      if (showSourceSearch && !separateSearch)
        ExpressiveIconButton(
          feedbackAction: ThemeFeedbackAction.serversSearch,
          tooltip: _sourceSearchOpen
              ? getLocalText.s('Close search')
              : getLocalText.s('Search'),
          icon: Icon(_sourceSearchOpen ? Icons.close : Icons.search_rounded),
          tonal: _sourceSearchOpen,
          onPressed: toggleSourceSearch,
        ),
      if (!_sourceSearchOpen && (allRows.length > 1 || _arranging))
        ExpressiveIconButton(
          key: const ValueKey('servers-arrange'),
          tonal: false,
          icon: Icon(
            _arranging ? Icons.check_rounded : Icons.swap_vert_rounded,
          ),
          tooltip: _arranging
              ? getLocalText.s('Close')
              : getLocalText.s('Change order'),
          onPressed: () => setState(() => _arranging = !_arranging),
        ),
    ];
    final error = _addSheetOpen ? null : ctrl.lastError;
    final loadingEmpty = allRows.isEmpty && ctrl.busy && !_addSheetOpen;
    final progress = _addSheetOpen
        ? null
        : widget.onboardingImport
        ? ctrl.busy
              ? getLocalText.s('Loading…')
              : null
        : ctrl.progressMessage?.render() ??
              (loadingEmpty ? getLocalText.s('Loading…') : null);
    return CustomScrollView(
      key: const PageStorageKey('servers-sources-scroll'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (error != null || progress != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(listInset, 8, listInset, 4),
            sliver: SliverToBoxAdapter(
              child: Semantics(
                liveRegion: true,
                child: Material(
                  color: error == null
                      ? colors.surfaceContainerHigh
                      : colors.errorContainer,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          error == null
                              ? Icons.hourglass_bottom_rounded
                              : Icons.error_outline_rounded,
                          size: 20,
                          color: error == null
                              ? colors.onSurfaceVariant
                              : colors.onErrorContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (error != null)
                                if (widget.onboardingImport)
                                  Text(
                                    _importErrorText(error),
                                    style: TextStyle(
                                      color: colors.onErrorContainer,
                                    ),
                                  )
                                else
                                  ParseInputErrorBanner(
                                    error,
                                    foreground: colors.onErrorContainer,
                                  ),
                              if (progress != null)
                                Text(
                                  progress,
                                  style: TextStyle(
                                    color: error == null
                                        ? colors.onSurfaceVariant
                                        : colors.onErrorContainer,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (allRows.isEmpty && !loadingEmpty)
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(
              child: SubscriptionsEmptyState(
                design: design,
                showThemeAlias: addAlias,
                feedbackManagedByOwner: !widget.onboardingImport,
                busy:
                    ctrl.busy ||
                    _addSheetOpen ||
                    _importOperations != 0 ||
                    _welcomeOperationInFlight,
                onAdd: () => unawaited(_openAddSheet(userInitiated: true)),
                onPickPublicTestServer:
                    !widget.onboardingImport && CommunityServersLoader.enabled
                    ? () => unawaited(_pickPublicTestServer())
                    : null,
                onGetWarp:
                    widget.onboardingImport ||
                        widget.homeController.state.tunnelUp
                    ? null
                    : () => _openWarpWizard(autoStart: true),
              ),
            ),
          )
        else if (allRows.isNotEmpty) ...[
          if (design == HomeDesign.instrument &&
              !_sourceSearchOpen &&
              !_arranging)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(listInset, 8, listInset, 4),
              sliver: SliverToBoxAdapter(
                child: ServerWorkspaceMetrics(
                  key: const ValueKey('servers-source-metrics'),
                  firstLabel: getLocalText.s('Sources'),
                  firstCount: allRows.length,
                  secondLabel: getLocalText.s('Number of nodes'),
                  // This is the same saved per-entry counter as the source
                  // list, including disabled sources, not live availability.
                  secondCount: allRows.fold<int>(
                    0,
                    (count, row) => count + (row.entry?.nodeCount ?? 0),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(listInset, 8, listInset, 4),
            sliver: SliverToBoxAdapter(
              child: renewed
                  ? ServerWorkspaceHeading(
                      design: design,
                      title: title,
                      count: rows.length,
                      actions: listActions,
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        ...listActions,
                      ],
                    ),
            ),
          ),
          if (separateSearch)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(listInset, 4, listInset, 8),
              sliver: SliverToBoxAdapter(
                child: ServerWorkspaceSearchTrigger(
                  key: const ValueKey('servers-source-search-trigger'),
                  design: design,
                  onPressed: toggleSourceSearch,
                ),
              ),
            ),
          if (_sourceSearchOpen)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(listInset, 0, listInset, 10),
              sliver: SliverToBoxAdapter(
                child: TextField(
                  controller: _sourceSearchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: getLocalText.s('Search'),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _sourceSearchController,
                      builder: (context, value, _) => value.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: getLocalText.s('Clear'),
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() {
                                _sourceSearchController.clear();
                                _sourceQuery = '';
                              }),
                            ),
                    ),
                  ),
                  onChanged: (value) =>
                      setState(() => _sourceQuery = value.trim().toLowerCase()),
                ),
              ),
            ),
          if (rows.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverToBoxAdapter(
                child: Semantics(
                  liveRegion: true,
                  child: Text(getLocalText.s('No matches')),
                ),
              ),
            )
          else if (_sourceSearchOpen)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: listInset),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) =>
                    _sourceRow(context, rows[index]),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: listInset),
              sliver: SliverReorderableList(
                key: _sourceListKey,
                itemCount: rows.length,
                proxyDecorator:
                    ExpressiveThemeExtension.of(
                              context,
                            ).motion(ThemeMotionGroup.reorder) ==
                            null &&
                        !ExpressiveMotion.reduce(
                          context,
                          group: ThemeMotionGroup.reorder,
                        )
                    ? null
                    : (child, index, animation) => AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (context, child) {
                          final reduce = ExpressiveMotion.reduce(
                            context,
                            group: ThemeMotionGroup.reorder,
                          );
                          final travel = ExpressiveMotion.intensity(
                            context,
                            ThemeMotionGroup.reorder,
                          );
                          final timing =
                              ExpressiveMotion.duration(
                                context,
                                ExpressiveMotion.quickSpatial,
                                group: ThemeMotionGroup.reorder,
                              ).inMilliseconds /
                              ExpressiveMotion.quickSpatial.inMilliseconds;
                          final phase = reduce
                              ? 1.0
                              : (animation.value / timing).clamp(0.0, 1.0);
                          final curve =
                              ExpressiveThemeExtension.of(context)
                                      .motion(ThemeMotionGroup.reorder)
                                      ?.spatialStyle ==
                                  ThemeSpatialStyle.settle
                              ? Curves.easeOutCubic
                              : ExpressiveMotion.spatialCurve;
                          return Material(
                            color: Colors.transparent,
                            elevation: curve.transform(phase) * 6 * travel,
                            child: child,
                          );
                        },
                      ),
                onReorderItem: (oldIndex, newIndex) {
                  _onUserInteractionDismissHighlight();
                  unawaited(_reorderRows(ctrl, oldIndex, newIndex));
                },
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (_arranging) return _arrangeRow(row, index);
                  return _sourceRow(context, row);
                },
              ),
            ),
        ],
        if (!_split && widget.serverSlivers.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          ...widget.serverSlivers,
        ],
        SliverToBoxAdapter(
          child: SizedBox(
            height:
                MediaQuery.paddingOf(context).bottom + 24 + _snackBarClearance,
          ),
        ),
      ],
    );
  }

  String _rowId(_SourceRow row) => switch (row) {
    _SourceRow(group: final group?) => 'group:${group.tag}',
    _SourceRow(chain: final chain?) => 'chain:${chain.tag}',
    _ => row.entry!.id,
  };

  // Editing order is separate from the reading/toggle controls. A drag
  // handle never sits on the main server cards or competes with their menus.
  Widget _arrangeRow(_SourceRow row, int index) {
    final title = row.entry?.displayName ?? row.chain?.tag ?? row.group!.tag;
    return Padding(
      key: ValueKey(_rowId(row)),
      padding: const EdgeInsets.only(bottom: 3),
      child: ExpressivePressable(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        child: ListTile(
          title: Text(title),
          trailing: ReorderableDragStartListener(
            index: index,
            child: Tooltip(
              message: getLocalText.s('Change order'),
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(Icons.drag_handle_rounded),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sourceRow(BuildContext context, _SourceRow row) {
    final design = widget.onboardingImport
        ? HomeDesign.standard
        : ClientDesign.of(context);
    final rowGap = switch (design) {
      HomeDesign.editorial || HomeDesign.obsidian => 1.0,
      HomeDesign.compact => 2.0,
      HomeDesign.instrument => 8.0,
      HomeDesign.prism => 10.0,
      _ => 6.0,
    };
    final group = row.group;
    if (group != null) {
      return KeyedSubtree(
        key: ValueKey('group:${group.tag}'),
        child: Padding(
          padding: EdgeInsets.only(bottom: rowGap),
          child: LinkGroupEntryTile(
            group: group,
            onTap: () => unawaited(_editLinkGroup(group)),
            onToggle: () => unawaited(_toggleLinkGroup(group)),
            onLongPress: () => unawaited(_showLinkGroupMenu(group)),
          ),
        ),
      );
    }
    final chain = row.chain;
    if (chain != null) {
      return KeyedSubtree(
        key: ValueKey('chain:${chain.tag}'),
        child: Padding(
          padding: EdgeInsets.only(bottom: rowGap),
          child: ChainEntryTile(
            chain: chain,
            onTap: () => unawaited(_editChain(chain)),
            onToggle: () => unawaited(_toggleChain(chain)),
            onLongPress: () => unawaited(_showChainMenu(chain)),
          ),
        ),
      );
    }
    final entry = row.entry!;
    final at = row.entryIndex;
    final highlighted = _highlightedEntryId == entry.id &&
        (_highlightMode != _HighlightMode.focus || identical(_focusedEntry, entry));
    final showNewBadge =
        highlighted &&
        _highlightMode == _HighlightMode.newEntry &&
        _highlightOpacity > 0;
    // Stable key for source reordering + inner key for ensureVisible.
    return KeyedSubtree(
      key: ValueKey(entry.id),
      child: Padding(
        key: _tileKey(entry.id),
        padding: EdgeInsets.only(bottom: rowGap),
        child: SubscriptionEntryTile(
          entry: entry,
          privacySafeStatus: widget.onboardingImport,
          highlight: highlighted ? _highlightOpacity : 0,
          subController: widget.subController,
          showNewBadge: showNewBadge,
          folderChains: _chains.where((c) => c.folderId == entry.id).length,
          onToggle: () {
            _onUserInteractionDismissHighlight();
            unawaited(widget.subController.toggleAt(at));
          },
          onLaunchUrl: _launchUrl,
          onAddAsProxy: () => unawaited(_addAsProxy(entry)),
          refreshFeedbackManagedByOwner: true,
          payloadName: switch (entry.list) {
            SubscriptionServers(:final payloadId) => _payloads[payloadId]?.name,
            _ => null,
          },
          onRefresh:
              entry.list is! SubscriptionServers ||
                  _welcomeOperationInFlight ||
                  entry.lastUpdateStatus == UpdateStatus.inProgress
              ? null
              : () => unawaited(_refreshEntry(entry)),
          onReviewHappAdapter:
              !widget.subController.busy &&
                  !_welcomeOperationInFlight &&
                  recommendHappAdapter(entry)
              ? () => unawaited(_reviewHappAdapter(entry))
              : null,
          onIncreaseLimit: () => unawaited(_increaseNodeBudget()),
          onLongPress: (context) => _showContextMenu(context, at, entry),
          onTap: (context) {
            _onUserInteractionDismissHighlight();
            // §234 — папка открывает свой экран (члены + settings).
            if (entry.list is FolderServers) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FolderDetailScreen(
                    entry: entry,
                    controller: widget.subController,
                    homeController: widget.homeController,
                  ),
                ),
              );
              return;
            }
            final isDirectServer = entry.list is UserServer;
            // «Duplicate to servers» на экране подписки кладёт копию в
            // этот список: по возврату она подсвечивается, как новая.
            final baseline = _entryIds(widget.subController);
            unawaited(
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => isDirectServer
                      ? NodeSettingsScreen(
                          entry: entry,
                          index: at,
                          subController: widget.subController,
                        )
                      : SubscriptionDetailScreen(
                          entry: entry,
                          controller: widget.subController,
                          homeController: widget.homeController,
                        ),
                ),
              ).then((_) {
                if (!mounted) return;
                final newId = _firstNewEntryId(baseline, widget.subController);
                if (newId != null) {
                  unawaited(_beginNewEntryHighlight(newId));
                }
              }),
            );
          },
        ),
      ),
    );
  }

  /// §524 — перестановка в общем списке источников: ОДНА запись на жест.
  ///
  /// До §524 жест писал дважды — `reorderSources` и `applyEntryOrder`, — и
  /// каждая падала независимо; порядок контейнеров зеркалится в памяти
  /// (`applySourceOrder`), а не вторым `_persist`. «Цепочка ссылается только
  /// вверх» считается по взаимному порядку цепочек; сервер между ними ссылок
  /// не ломает.
  Future<void> _reorderRows(
      SubscriptionController ctrl, int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return;
    final rows = _rows(ctrl);
    if (oldIndex < 0 || oldIndex >= rows.length) return;
    if (newIndex < 0 || newIndex >= rows.length) return;
    if (!widget.onboardingImport) {
      ThemeFeedbackScope.recordAccepted(
        context,
        ThemeFeedbackAction.sourceReorder,
        stock: ThemeFeedbackStockCues.silent,
      );
    }
    final moved = [...rows];
    moved.insert(newIndex, moved.removeAt(oldIndex));

    // Взаимный порядок цепочек и групп решает сборку: цепочка ссылается
    // только вверх, кольцо групп рвётся у верхней (033 P7).
    String? orderKey(_SourceRow r) => r.chain != null
        ? sourceKeyForChainOf(r.chain!.tag)
        : r.group != null
            ? sourceKeyForGroupOf(r.group!.tag)
            : null;
    final oldChainTags = [for (final r in rows) ?orderKey(r)];
    final newChainTags = [for (final r in moved) ?orderKey(r)];

    // Цепочки папки едут за своей папкой: их место в общем порядке — место
    // папки (так они и лежат в файле — узлами папки).
    final folderChains = <String, List<String>>{};
    for (final e in _sources) {
      if (e case ChainEntry(:final chain) when chain.inFolder) {
        folderChains
            .putIfAbsent(chain.folderId, () => [])
            .add(sourceKeyForChainOf(chain.tag));
      }
    }
    await ctrl.applySourceOrder([
      for (final r in moved) ...[
        orderKey(r) ?? sourceKeyForIdOf(r.entry!.id),
        if (r.entry != null) ...?folderChains[r.entry!.id],
      ],
    ]);
    await _loadSourceOrder();
    if (!mounted) return;
    var chainsMoved = oldChainTags.length != newChainTags.length;
    if (!chainsMoved) {
      for (var i = 0; i < oldChainTags.length; i++) {
        if (oldChainTags[i] != newChainTags[i]) {
          chainsMoved = true;
          break;
        }
      }
    }
    if (chainsMoved) await _regenerateAndSave();
  }
}

/// `id` папок списка источников.
Set<String> _folderIdsOf(List<SourceEntry> sources) => {
      for (final e in sources)
        if (e case ContainerEntry(list: FolderServers(:final id))) id,
    };

/// §255 — навигация из detour-cycle sheet. §504 — свежедобавленная запись.
enum _HighlightMode { none, focus, newEntry }

/// §393 D1 — ряд общего списка источников: либо запись контроллера
/// (подписка/сервер/папка), либо цепочка. Ровно два рода, поэтому обычный
/// класс с двумя nullable-полями, а не sealed-иерархия: тип живёт внутри
/// одного экрана и наружу не выходит.
class _SourceRow {
  const _SourceRow.entry(this.entry, this.entryIndex)
      : chain = null,
        group = null;
  const _SourceRow.chain(this.chain)
      : entry = null,
        group = null,
        entryIndex = -1;
  const _SourceRow.group(this.group)
      : entry = null,
        chain = null,
        entryIndex = -1;

  final SubscriptionEntry? entry;

  /// Индекс записи в `SubscriptionController.entries` — счёт контроллера, не
  /// общего списка. Мутации подписок адресуются им.
  final int entryIndex;
  final SourceChain? chain;

  /// Фича 033 — группа из ссылок.
  final LinkGroup? group;
}
