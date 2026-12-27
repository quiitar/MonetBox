import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../models/auto_select.dart';
import '../models/direction.dart';
import '../models/server_list.dart';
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
import '../widgets/expressive/expressive_widgets.dart';
import 'subscriptions_screen/widgets/subscription_import_sheet.dart';
import '../widgets/new_entry_highlight.dart';
import 'subscriptions_screen/widgets/parse_input_error_banner.dart';
import 'subscriptions_screen/widgets/chains_section.dart';
import 'subscriptions_screen/widgets/link_group_tile.dart';
import 'subscriptions_screen/widgets/proxy_hint.dart';
import 'subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'subscriptions_screen/widgets/subscriptions_empty_state.dart';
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

  /// A one-shot navigation request from the dashboard's primary add action.
  /// A changed positive token opens the exact same picker as the toolbar.
  final int addRequest;

  /// Live route/node slivers from the dashboard's existing controller.
  /// Co-locating them in this scroll view keeps only its visible rows mounted.
  final List<Widget> serverSlivers;

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  final _inputController = TextEditingController();
  bool _autoUpdateEnabled = true;
  bool _refreshingAll = false;
  bool _addSheetOpen = false;
  bool _adapterReviewOpen = false;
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
  final _tileKeys = <String, GlobalKey>{};
  String? _highlightedEntryId;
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
    unawaited(_loadAutoUpdateFlag());
    unawaited(_loadCameraAvailability());
    unawaited(_loadSourceOrder());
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
    } else if (_inputController.text.isNotEmpty || widget.addRequest > 0) {
      _scheduleAddSheet();
    }
    final focus = widget.focusEntryId;
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusEntry(focus, attempt: 0),
      );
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
        _highlightMode = _HighlightMode.none;
        _highlightScrollBaseline = null;
      });
    });
  }

  /// §255 — скролл к строке владельца + вспышка. Retry по кадрам: строка за
  /// вьюпортом в lazy-списке не смонтирована (currentContext null); грубо
  /// прыгаем по оценке позиции и повторяем ensureVisible.
  Future<void> _focusEntry(String id, {required int attempt}) async {
    if (!mounted) return;
    if (attempt == 0) {
      _highlightTimer?.cancel();
      _highlightFadeTimer?.cancel();
      setState(() {
        _highlightedEntryId = id;
        _highlightMode = _HighlightMode.focus;
        _highlightOpacity = 1;
      });
    }
    const maxAttempts = 6;
    final ctx = _tileKeys[id]?.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        duration: ExpressiveMotion.duration(context, ExpressiveMotion.spatial),
        curve: ExpressiveMotion.spatialCurve,
        alignment: .3,
      );
    } else if (attempt < maxAttempts && _scrollController.hasClients) {
      final idx = widget.subController.entries.indexWhere((e) => e.id == id);
      if (idx >= 0) {
        final target = (idx * 88.0)
            .clamp(0.0, _scrollController.position.maxScrollExtent);
        _scrollController.jumpTo(target);
      }
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _focusEntry(id, attempt: attempt + 1));
      return;
    }
    _highlightTimer?.cancel();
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
      _highlightedEntryId = id;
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
    setState(() => _sources = sources);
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
    if (hl != null && !ids.contains(hl)) _dismissHighlight(animated: false);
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
    _inputController.dispose();
    _scrollController.dispose();
    _highlightTimer?.cancel();
    _highlightFadeTimer?.cancel();
    super.dispose();
  }

  Future<bool> _onWillPop() async {
    // Unsaved-input guard (night T4-3): если юзер ввёл что-то в поле и
    // уходит со screen без сабмита — подтверждаем, чтобы не терять URL
    // / proxy-link, который он только что вставил.
    final pending = _inputController.text.trim();
    if (pending.isEmpty) return true;
    if (!mounted) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(getLocalText.s("Discard input?")),
        content: Text(getLocalText.s("You have unsaved text in the input field. Leave and discard it?")),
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
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AddServerWizardScreen(
        subController: widget.subController,
        onAdded: () => _regenerateAndSave(entryBaseline: baseline),
      ),
    ));
  }

  /// Открыть App Settings сразу на табе «Subscriptions» (initialTab: 2).
  void _openSubscriptionSettings() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const AppSettingsScreen(initialTab: 2),
    ));
  }

  /// §025 — открыть full-screen визард Cloudflare WARP (вкладка `Auto`).
  /// [autoStart] — кнопка пустого экрана: быстрый старт запускается сразу.
  void _openWarpWizard({bool autoStart = false}) {
    final baseline = _entryIds(widget.subController);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WarpWizardScreen(
        subController: widget.subController,
        onAdded: () => _regenerateAndSave(entryBaseline: baseline),
        autoStart: autoStart,
        onConnect: widget.homeController.start,
      ),
    ));
  }

  /// §500 — при отказе с известной причиной открыть шторку сразу после add.
  void _presentParseRejectSheetIfNeeded() {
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(getLocalText.s(
            "Only the nodes are saved. The rest of the input is not kept."))));
  }

  Future<void> _openAddSheet({bool startWithLink = false}) async {
    if (_addSheetOpen || widget.subController.busy) return;
    setState(() {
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
          startWithLink:
              startWithLink || _inputController.text.trim().isNotEmpty,
        ),
      );
    } finally {
      if (mounted) setState(() => _addSheetOpen = false);
    }
    if (!mounted) return;
    switch (action) {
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
      case null:
        break;
    }
  }

  Future<bool> _add() async {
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
        !controller.entries.contains(entry) || !recommendHappAdapter(entry)) {
      return;
    }
    _adapterReviewOpen = true;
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
    }
  }

  Future<void> _refreshEntry(SubscriptionEntry entry) async {
    final index = widget.subController.entries.indexOf(entry);
    if (index < 0) return;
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
  Future<bool> _addFromLxboxLink(String text,
      {UserSource origin = UserSource.paste}) async {
    if (isRulesLink(text)) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => RoutingScreen(
          subController: widget.subController,
          homeController: widget.homeController,
          initialTab: RoutingTab.rules,
          rulesLink: text,
        ),
      ));
      return false;
    }
    final LxboxLink link;
    try {
      link = parseLxboxLink(text);
    } on LxboxLinkException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(lxboxLinkErrorText(e.message))));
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
      if (addErr is! ParseInputRejectedMsg || !addErr.hasDropped) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(addErr.render())),
        );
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
    final analysis = analyzeClipboard(text);
    if (!mounted) return;

    if (analysis.type == 'unknown') {
      showUnknownFormatDialog(context, text);
      return;
    }

    final confirmed = await showConfirmAddDialog(context, analysis);

    if (confirmed != true || !mounted) return;
    final baseline = _entryIds(widget.subController);
    await widget.subController.addFromInput(text,
        confirmRedirect: (origin) => confirmPayloadRedirect(context, origin));
    final addErr = widget.subController.lastError;
    if (addErr == null) {
      _snackExtrasDropped();
      await _regenerateAndSave(entryBaseline: baseline);
    } else if (mounted) {
      _presentParseRejectSheetIfNeeded();
      if (addErr is! ParseInputRejectedMsg || !addErr.hasDropped) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(addErr.render())),
        );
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
    final analysis = analyzeClipboard(text);
    if (!mounted) return;

    if (analysis.type == 'unknown') {
      showUnknownFormatDialog(context, text);
      return;
    }

    final confirmed = await showConfirmAddDialog(context, analysis);
    if (confirmed != true || !mounted) return;

    final baseline = _entryIds(widget.subController);
    await widget.subController
        .addFromInput(text, origin: UserSource.qr,
          confirmRedirect: (origin) => confirmPayloadRedirect(context, origin));
    final addErr = widget.subController.lastError;
    if (addErr == null) {
      await _regenerateAndSave(entryBaseline: baseline);
    } else if (mounted) {
      _presentParseRejectSheetIfNeeded();
      if (addErr is! ParseInputRejectedMsg || !addErr.hasDropped) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(addErr.render())),
        );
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
      final asFileSub =
          await widget.subController.addFileSubscription(text, file.name);
      if (!asFileSub) {
        if (!mounted) return;
        // §243 — имя файла уходит nameHint'ом: для WG/AWG `.conf` оно
        // становится tag'ом узла (фрагмент синтетического URI). Прежний
        // §234-renameAt в entry.name убран — displayName одиночного сервера
        // name игнорирует, правда живёт в tag'е.
        await widget.subController.addFromInput(text,
            nameHint: SubscriptionController.fileBaseName(file.name));
      }
      final importErr = widget.subController.lastError;
      if (importErr == null) {
        await _regenerateAndSave(entryBaseline: baseline);
      } else if (mounted) {
        _presentParseRejectSheetIfNeeded();
        if (importErr is! ParseInputRejectedMsg || !importErr.hasDropped) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(importErr.render())),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(getLocalText.s(
                  "Error: %s", formatUserError(e).render()))),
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
        errors.add(getLocalText.s("%s: empty file", file.name));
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
        errors.add('${file.name}: ${err.render()}');
      }
    }
    if (!mounted) return;
    if (errors.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errors.join('\n'))),
      );
    }
    if (addedFiles > 0) {
      await _regenerateAndSave(entryBaseline: baseline);
    }
  }

  Future<void> _updateAll() async {
    if (_refreshingAll || widget.subController.busy) return;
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
        final list = _buildList(ctrl);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _drainLinkNotices(),
        );
        return PopScope(
          canPop: widget.embedded,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop || widget.embedded) return;
            if (await _onWillPop() && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: Scaffold(
            appBar: ExpressiveTopBar(
              automaticallyImplyLeading: !widget.embedded,
              title: Text(getLocalText.s('Servers')),
              actions: [
                ExpressiveIconButton(
                  key: const ValueKey('servers-add'),
                  tooltip: getLocalText.s('Add servers'),
                  onPressed: ctrl.busy
                      ? null
                      : () => unawaited(_openAddSheet()),
                  icon: const Icon(Icons.add_rounded),
                ),
                if (hasSubscriptions || _refreshingAll)
                  ExpressiveIconButton(
                    tooltip: _refreshingAll
                        ? getLocalText.s('Refreshing…')
                        : getLocalText.s('Refresh all subscriptions'),
                    onPressed: ctrl.busy || _refreshingAll
                        ? null
                        : () => unawaited(_updateAll()),
                    icon: ExpressiveRotatingIcon(
                      active: _refreshingAll,
                      child: const Icon(Icons.refresh_rounded),
                    ),
                  ),
              ],
            ),
            body: RefreshIndicator(
              // Keep the viewport mounted when the first subscription is
              // added or removed; manual-only lists cannot arm the refresh.
              notificationPredicate: (notification) =>
                  (hasSubscriptions || _refreshingAll) && notification.depth == 0,
              onRefresh: _updateAll,
              child: list,
            ),
          ),
        );
      },
    );
  }

  void _showContextMenu(BuildContext context, int index, SubscriptionEntry entry) {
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

  Widget _buildList(SubscriptionController ctrl) {
    final rows = _rows(ctrl);
    final colors = Theme.of(context).colorScheme;
    final error = _addSheetOpen ? null : ctrl.lastError;
    final loadingEmpty = rows.isEmpty && ctrl.busy && !_addSheetOpen;
    final progress = _addSheetOpen
        ? null
        : ctrl.progressMessage?.render() ??
              (loadingEmpty ? getLocalText.s('Loading…') : null);
    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (error != null || progress != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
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
        if (rows.isEmpty && !loadingEmpty)
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(
              child: SubscriptionsEmptyState(
                busy: ctrl.busy,
                onAdd: () => unawaited(_openAddSheet()),
                onPickPublicTestServer: CommunityServersLoader.enabled
                    ? () => unawaited(_pickPublicTestServer())
                    : null,
                onGetWarp: widget.homeController.state.tunnelUp
                    ? null
                    : () => _openWarpWizard(autoStart: true),
              ),
            ),
          )
        else if (rows.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        getLocalText.s('Subscriptions'),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  if (rows.length > 1 || _arranging)
                    ExpressiveIconButton(
                      key: const ValueKey('servers-arrange'),
                      tonal: false,
                      icon: Icon(
                        _arranging
                            ? Icons.check_rounded
                            : Icons.swap_vert_rounded,
                      ),
                      tooltip: _arranging
                          ? getLocalText.s('Close')
                          : getLocalText.s('Change order'),
                      onPressed: () => setState(() => _arranging = !_arranging),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverReorderableList(
              itemCount: rows.length,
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
        if (widget.serverSlivers.isNotEmpty) ...[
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
    final group = row.group;
    if (group != null) {
      return KeyedSubtree(
        key: ValueKey('group:${group.tag}'),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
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
          padding: const EdgeInsets.only(bottom: 6),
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
    final highlighted = _highlightedEntryId == entry.id;
    final showNewBadge =
        highlighted &&
        _highlightMode == _HighlightMode.newEntry &&
        _highlightOpacity > 0;
    // Stable key for source reordering + inner key for ensureVisible.
    return KeyedSubtree(
      key: ValueKey(entry.id),
      child: Padding(
        key: _tileKey(entry.id),
        padding: const EdgeInsets.only(bottom: 6),
        child: SubscriptionEntryTile(
          entry: entry,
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
          payloadName: switch (entry.list) {
            SubscriptionServers(:final payloadId) => _payloads[payloadId]?.name,
            _ => null,
          },
          onRefresh:
              entry.list is! SubscriptionServers ||
                  entry.lastUpdateStatus == UpdateStatus.inProgress
              ? null
              : () => unawaited(_refreshEntry(entry)),
          onReviewHappAdapter: !widget.subController.busy &&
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
