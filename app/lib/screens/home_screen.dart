import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../models/home_state.dart';
import '../models/server_list.dart';
import '../models/validation.dart';
import '../main.dart' show themeNotifier;
import '../services/first_run_welcome.dart';
import '../services/subscription/subscription_identity.dart';
import 'onboarding/onboarding_appearance.dart';
import 'onboarding/onboarding_screen.dart';
import 'payloads/device_identity_screen.dart';
import '../services/ai_chat/chat_controller.dart';
import '../services/background_update/background_update_bridge.dart';
import '../services/source_update_notice.dart';
import '../services/core_stop_notice.dart';
import '../services/chains/chain_trouble_state.dart';
import '../services/app_log.dart';
import '../services/core_reject/core_reject_guard.dart';
import '../services/core_reject/core_reject_runner.dart';
import '../services/core_reject/core_reject_state.dart';
import 'home/bootstrap_rebuild.dart';
import 'home/core_reject_ui.dart';
import '../services/error_humanize.dart';
import '../services/nudges/active_time_tracker.dart';
import '../services/lxbox_chat/lxbox_chat.dart';
import '../services/nudges/nudge_nav.dart';
import '../services/version_info.dart';
import '../services/ui_launch_signals.dart';
import '../services/payloads/happ_link.dart';
import 'home/source_lookup.dart';
import '../services/tag_resolver.dart' show TagResolver;
import '../widgets/expressive/expressive_widgets.dart';
import 'home/widgets/app_banner.dart' show sourceUpdateBannerText;
import 'home/widgets/connection_tools.dart';
import 'home/widgets/dashboard_routes.dart';
import 'home/widgets/expressive_dashboard.dart';
import 'home/widgets/expressive_home_tabs.dart';
import 'home/widgets/home_connection_notices.dart';
import 'home/widgets/vpn_dashboard_view.dart';
import 'settings_hub_screen.dart';
import 'routes_workspace_screen.dart';
import 'about_screen.dart';
import 'app_settings_screen.dart';
import 'config_screen.dart';
import 'debug_screen.dart';
import 'lxbox_chat_screen.dart';
import 'routing_screen.dart';
import 'settings_screen.dart';
import 'diagnostics/diagnostics_screen.dart';
import 'stats_screen.dart';
import 'home/widgets/detour_cycle_sheet.dart';
import 'home/widgets/errors_counter_row.dart';
import 'home/widgets/traffic_bar.dart';
import 'owner_navigation.dart';
import 'subscriptions_screen.dart';
import 'subscriptions_screen/widgets/subscription_import_sheet.dart' show ServerImportAction;
import 'subscriptions_screen/clipboard_analysis.dart' show lxboxLinkErrorText;
import 'home/widgets/nodes_header.dart';
import 'home/widgets/node_list.dart';
import '../widgets/pool_view_dialog.dart';
import 'home/home_menus.dart';
import '../services/usage_stats/usage_sender.dart';
import 'home/home_dialogs.dart';
import 'home/tunnel_action_intent.dart';
import 'home/node_filter_view_model.dart';
import 'home/node_list_presenter.dart';
import 'home/openconnect_auth_ui.dart';
import 'home/node_actions.dart' show viewOutboundJson;
import '../vpn/cc_channel.dart' show CcChannel;
import 'home/restore_backup.dart';
import '../services/url_launcher.dart';
import 'home/startup_wizard.dart';
import '../services/debug/bootstrap.dart';
import '../services/debug/debug_registry.dart';
import '../services/haptic_service.dart';
import '../models/theme_feedback.dart';
import '../ui/theme/theme_feedback_scope.dart';
import '../widgets/home_return_observer.dart';
import '../services/settings_storage.dart';
import '../services/lxbox_links.dart';
import '../services/rule_links.dart';
import '../services/rule_set_auto_updater.dart';
import '../services/subscription/auto_updater.dart';
import '../services/startup_timing.dart';
import '../services/update_checker.dart';
import '../vpn/box_vpn_client.dart';
import '../services/l10n/locale_controller.dart';
import 'home/widgets/template_warnings_snack.dart';
import 'home/widgets/rule_targets_snack.dart';
import '../services/probe/probe_lifecycle.dart';
import '../services/workspaces/workspace_controller.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.showWelcome = false});

  final bool showWelcome;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final HomeController _controller;
  /// §654 C — диалоги второго фактора и SSO openconnect.
  late final OpenConnectAuthPresenter _openConnectAuth =
      OpenConnectAuthPresenter(_controller);
  late final SubscriptionController _subController;
  late final AutoUpdater _autoUpdater;

  /// §366 — авто-обновление кэшированных rule-set'ов по TTL.
  late final RuleSetAutoUpdater _ruleSetAutoUpdater;

  /// §203 — per-tag GlobalKey'и строк node-list'а для `Scrollable.ensureVisible`
  /// («Select server» в меню auto-ноды скроллит к выбранному urltest-серверу).
  /// Ленивая карта: ключ на тег создаётся один раз и переживает rebuild'ы
  /// (иначе ensureVisible получил бы свежий несмонтированный context).
  final Map<String, GlobalKey> _nodeRowKeys = {};

  GlobalKey _nodeRowKey(String tag) =>
      _nodeRowKeys.putIfAbsent(tag, () => GlobalKey());

  /// §203 — подсветить ноду [tag] и best-effort проскроллить к ней. Подсветка
  /// ставится всегда (state); скролл — только если строка смонтирована
  /// (ensureVisible по её GlobalKey). Дальняя нода в ленивом списке может быть
  /// не построена — тогда подсветка останется, юзер увидит её при прокрутке.
  void _scrollToNode(String tag) {
    _controller.setHighlightedNode(tag);
    final ctx = _nodeRowKeys[tag]?.currentContext;
    if (ctx == null) return;
    unawaited(Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      alignment: 0.3,
    ));
  }

  /// §654 C — тап по метке «Waiting for sign-in» узла openconnect.
  void _openOpenConnect(String tag) =>
      unawaited(_openConnectAuth.open(context, tag));

  /// §208 — попап с составом пула round_robin-Направления по его auto-тегу.
  /// Title = label Направления (из groupLabels по базовому tag `<base>-auto`).
  void _showPool(String autoTag) {
    final base = autoTag.endsWith('-auto')
        ? autoTag.substring(0, autoTag.length - '-auto'.length)
        : autoTag;
    final label = _controller.state.groupLabels[base] ?? base;
    unawaited(showPoolDialog(
      context,
      autoTag: autoTag,
      title: label,
      fetch: _controller.getPoolState,
    ));
  }

  /// §101 — future от `_controller.init()`: bootstrap в
  /// `_initSubsAndAutoUpdate` ждёт его вместо слепой задержки 100ms.
  late final Future<void> _controllerInit;
  final BoxVpnClient _vpn = BoxVpnClient();

  /// §107 single-flight: текущая пересборка конфига. Гейт на Start и
  /// повторные триггеры await'ят её вместо параллельного запуска второй.
  Future<void>? _rebuildInFlight;

  /// §622 — устройство в режиме TV: гайд пустого экрана предлагает приём
  /// настроек с телефона.
  bool _isTelevision = false;

  /// §107 (R3): one-shot listener «subController освободился — догнать
  /// pending rebuild», см. [_retryRebuildWhenIdle].
  VoidCallback? _idleRetryListener;

  /// §141 P1.9f — one-shot update-check таймер (5с после старта). Хранится,
  /// чтобы отменить в `dispose()`: `mounted`-guard в колбэке и так
  /// нейтрализует поздний выстрел, но висящий таймер — лишний (гигиена).
  Timer? _updateCheckTimer;

  // §085 R3 — весь node-filter state (§048 regex/protocols/subscriptions/
  // ping + show-detour/show-non-matching + §083 per-direction memory)
  // инкапсулирован в `NodeFilterViewModel`. home_screen подписывается на
  // него и rebuild'ит (`setState`) на каждый `notifyListeners`.
  late final NodeFilterViewModel _filter;

  /// Задача 083 (03.12.2026) — подписка на удаление Направления: его набор
  /// фильтров забывается и в памяти.
  StreamSubscription<String>? _directionDeletedSub;

  // §070 frozen-sort cache живёт в presenter'е (создаётся один раз в
  // initState → переживает rebuild'ы, cache-семантика идентична оригиналу).
  late final NodeListPresenter _nodeList;

  /// Track native transitions for diagnostics and foreground accounting.
  TunnelStatus _prevTunnel = TunnelStatus.disconnected;
  UiMsg? _prevError;

  /// Задача 772 — первый кадр со списком узлов ядра (туннель поднят)
  /// отмечен в строке старта.
  bool _startupListMarked = false;
  StreamSubscription<void>? _pendingLinkSubscription;
  int _destination = 0;
  int _serverAddRequest = 0;
  bool _startingFromHero = false;
  bool _heroStopConfirming = false;
  // Invalidates a stop warning if the actual tunnel transitions while it is
  // open, even if a different session connects again before confirmation.
  int _heroTunnelEpoch = 0;
  UiMsg? _heroAttemptError;
  ({String group, String tag})? _pendingRoute;
  final Set<int> _openedDestinations = {0};

  // New-user UI is rooted in this scene, not a second controller tree.
  late bool _welcomeVisible;
  late final Future<void> _launchBootstrap;
  late final OnboardingAppearanceDraft _welcomeInitialDraft;
  bool _onboardingChildOpen = false;
  bool _welcomeSourcesReady = false;
  bool _welcomeSourcesUncertain = false;
  bool _homeTimersStarted = false;
  bool _subscriptionUpdatesStarted = false;
  bool _startupUiRunning = false;
  bool _startupUiFinished = false;
  bool _startupUiScheduled = false;
  bool _coldLinkRead = false;
  bool _pendingLinkWake = false;
  bool _pendingResumeWake = false;
  bool _startupUiRerun = false;

  @override
  void initState() {
    super.initState();
    StartupTiming.I.mark('home');
    WidgetsBinding.instance.addObserver(this);
    _welcomeVisible = widget.showWelcome &&
        !FirstRunWelcomeStore.completedThisProcess &&
        WorkspaceController.I.generation == 0;
    if (_welcomeVisible) {
      _welcomeInitialDraft = OnboardingAppearanceDraft.fromNotifier(themeNotifier);
    }
    _pendingLinkSubscription = UiLaunchSignals.instance.links.listen((_) {
      if (!mounted) return;
      if (_startupUiFinished) {
        unawaited(_openLxboxLinkRequest());
      } else {
        // Native owns its latest URL until navigation is actually possible.
        // Never consume a warm link under setup, import, or permission UI.
        _pendingLinkWake = true;
        if (!_welcomeVisible) _scheduleStartupUi();
      }
    });
    // §622 — приём настроек с телефона в гайде пустого экрана только на TV.
    unawaited(UrlLauncher.isTelevision().then((tv) {
      if (tv && mounted) setState(() => _isTelevision = true);
    }));
    // Порядок: subController first → AutoUpdater видит entries,
    // HomeController holds AutoUpdater для VPN-transitions callback.
    _subController = SubscriptionController();
    _autoUpdater = AutoUpdater(_subController);
    _subController.bindAutoUpdater(_autoUpdater);
    // §366 — авто-обновление rule-set'ов. Создаём до HomeController: он
    // держит ссылку и дёргает `onVpnConnected` на transition.
    _ruleSetAutoUpdater = RuleSetAutoUpdater();
    _controller = HomeController(
      autoUpdater: _autoUpdater,
      ruleSetAutoUpdater: _ruleSetAutoUpdater,
    );
    // Задача 818, решение владельца 21.12.2026 — отказ ядра перед
    // перезапуском выключает мешающие узлы тем же циклом, что Start.
    _controller.bindReloadRefusalHealer((error) => healReloadRefusal(
          home: _controller,
          sub: _subController,
          error: error,
          rebuildAndSave: _coreRejectRebuild,
          askPrompt: _coreRejectAsk,
        ));
    // §366 — обновившийся `.srs` меняет содержимое конфига (путь тот же, но
    // ядро читает файл при старте) → пересобрать. Без reload: рвать рабочий
    // туннель ради обновлённого списка блокировок не стоит, новый файл
    // подхватится на ближайшем старте.
    // 801 (часть 2) — итог автообновления: плашка, а если туннель при этом
    // перезапустился сам (автоперезапуск) — всплывашка.
    _ruleSetAutoUpdater.bindOnChanged(() async {
      final reloadsBefore = _controller.reloadCount;
      await _reactToSubscriptionUpdate(reload: false);
      _announceAutoUpdate(
          ruleSets: true, reloaded: _controller.reloadCount != reloadsBefore);
    });
    // §323 — реакция на авто-обновление подписки. Привязываем ПОСЛЕ создания
    // HomeController (замыкание держит `_controller`, до этой строки его нет).
    _autoUpdater.bindOnUpdateReaction(_reactToSubscriptionUpdate);
    _autoUpdater.bindAutoChangeNotice(
        () => _controller.reloadCount,
        ({required bool reloaded}) =>
            _announceAutoUpdate(ruleSets: false, reloaded: reloaded));
    // §085 R3 — filter view-model for the advanced node tools.
    // Задача 083 (03.12.2026) — фильтры пишутся на диск от имени владельца
    // сцены (§515): после смены воркспейса запись старой сцены отбрасывается.
    final filterBornGeneration = WorkspaceController.I.generation;
    _filter = NodeFilterViewModel(
      persist: (json) => SettingsStorage.runAsSceneOwner(
        () =>
            WorkspaceController.I.generation == filterBornGeneration &&
            !WorkspaceController.I.switching,
        () => SettingsStorage.setHomeFilters(json),
      ).catchError((Object e) {
        AppLog.I.warning('home filters save failed: $e');
      }),
    );
    unawaited(SettingsStorage.getHomeFilters().then(
      (json) {
        if (mounted) _filter.hydrate(json);
      },
      onError: (Object e) {
        AppLog.I.warning('home filters load failed: $e');
        if (mounted) _filter.hydrate(const {});
      },
    ));
    _directionDeletedSub =
        SettingsStorage.directionDeleted.listen(_filter.forgetDirection);
    // Создаём presenter один раз тут чтобы §070 frozen-sort cache переживал
    // rebuild'ы (как и раньше когда жил в State).
    _nodeList = NodeListPresenter(
      controller: _controller,
      subController: _subController,
      filter: _filter,
    );
    // §356 — нативный аптайм туннеля как источник счётчика наработки:
    // переживает смахивание приложения, недостающее доливается при возврате.
    ActiveTimeTracker.I.uptimeMsProvider = _vpn.getTunnelUptimeMs;
    // §031 Debug API: публикуем контроллеры в реестр и, если пользователь
    // включал Debug API раньше, поднимаем сервер на старте.
    currentRouteScreen = _buildNudgeScreen;
    DebugRegistry.I.home = _controller;
    DebugRegistry.I.sub = _subController;
    DebugRegistry.I.autoUpdater = _autoUpdater;
    DebugRegistry.I.ruleSetAutoUpdater = _ruleSetAutoUpdater;
    // §168 — profiler берёт connections из CommandClient-стрима напрямую
    // (CcChannel.connections + profilerClient), источник внутренний. bindRuntime
    // удалён: пустой Clash-fetcher §122 давал buffer_count=0 (профайлер слеп).
    unawaited(applyDebugApiSettings());
    _controllerInit = _controller.init();
    unawaited(_controllerInit);
    // Задача 772 — сохранённый конфиг прочитан (главная знает узлы конфига).
    unawaited(_controllerInit.then((_) => StartupTiming.I.mark('config'),
        onError: (_) {}));
    _launchBootstrap = _initSubsAndAutoUpdate();
    unawaited(_launchBootstrap.then((_) {
      if (mounted && _welcomeVisible) {
        setState(() => _welcomeSourcesReady = true);
      }
    }, onError: (Object _) {}));
    // Automatic fetch schedulers stay quiet until explicit setup dismissal.
    if (!_welcomeVisible) _startHomeTimers();
    unawaited(_loadHapticPref());
    // §417 — справочник workspaces для кнопки в AppBar.
    unawaited(WorkspaceController.I.refresh());
    // Track tunnel transitions для side-effect'ов (SnackBar при revoke,
    // ошибки/permission dialogs для lastError).
    // AnimatedBuilder уже rebuildит UI на notifyListeners; listener здесь
    // нужен только для эффектов вне build-фазы.
    _prevTunnel = _controller.state.tunnel;
    _prevError = _controller.state.lastError;
    _controller.addListener(_onControllerChange);
    // §274 — «Направление не нашёл узлов» после сборки конфига → транзиентный
    // SnackBar (паттерн §166: всплывашка снизу, не баннер).
    _prevNoNodesStamp = _subController.directionsWithoutNodesStamp;
    _subController.addListener(_onDirectionsWithoutNodes);
    // §784 — правила, снятые сборкой из-за несуществующей цели, и
    // route_final, переключённый на vpn-1: та же транзиентная всплывашка.
    _prevRuleTargetsStamp = _subController.ruleTargetsStamp;
    _subController.addListener(_onRuleTargets);
    // §555 — предупреждения шаблона после сборки: снек со счётчиком.
    _prevTemplateStamp = _subController.templateWarningsStamp;
    _subController.addListener(_onTemplateWarnings);
    // §761 — сохранённые цепочки, которые сборка выбрасывает: проверка при
    // старте и после каждой сборки конфига (новый `configModel`) или смены
    // источников (пул ссылок позиций).
    _controller.addListener(_checkChainTroubles);
    _subController.addListener(_checkChainTroubles);
    _checkChainTroubles();
    // §565 / задача 570 — выбор члена selector-группы (главный экран, экран
    // узла) запоминается у своей группы папки или подписки.
    _controller.onMemberSelected = (group, node) => unawaited(
        _subController.rememberGroupMember(group, node, live: true));
    // §076: global home-return observer триггерит auto-rebuild когда
    // юзер возвращается на home с любого settings screen'а.
    homeReturnObserver.setHandler(_onReturnToHome);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Personalized setup, native launch requests and platform prompts
      // share one initial presenter. The latter never cover welcome/import.
      unawaited(_runStartupUi());
      // §105 — cold-start: на этот момент статус туннеля обычно ещё не
      // пришёл от native (connectedSince=null) → no-op; реальный показ
      // ловит _onControllerChange, когда придёт connected и сессия дорастёт.
      unawaited(LxboxChat.I.load());
      unawaited(_nudgeTick());
      // 802 — разговор с прошлого запуска: вопросу чата могло прийти время.
      unawaited(AiChatController.I.load());
      AiChatController.I.appShown(true);
    });
    // Update check (§036 + §390): снек показываем ТОЛЬКО из кеша, на старте.
    // Сетевой fetch (через 5 сек, throttled 24h) снек НЕ поднимает — его
    // результат ложится в `last_known_version` и всплывёт на следующем
    // запуске, где его подхватит hydrate(). Так уведомление никогда не
    // выскакивает поверх работающего приложения.
    if (!_welcomeVisible) unawaited(_hydrateAndMaybeNotify());
  }

  void _startHomeTimers() {
    if (!mounted || _welcomeVisible || _homeTimersStarted) return;
    _homeTimersStarted = true;
    _ruleSetAutoUpdater.start();
    _updateCheckTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      unawaited(
        UpdateChecker.I.maybeCheck(localVersion: VersionInfo.I.version),
      );
    });
  }

  void _startSubscriptionUpdates() {
    if (!mounted || _welcomeVisible || _subscriptionUpdatesStarted) return;
    _subscriptionUpdatesStarted = true;
    _autoUpdater.start(
      forceFirstPass: !_subController.stale &&
          WorkspaceController.I.takePendingSubscriptionRefresh(),
    );
  }

  bool get _rootReadyForStartupUi =>
      mounted &&
      _lifecycle == AppLifecycleState.resumed &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  void _scheduleStartupUi() {
    if (!mounted || _startupUiScheduled || _startupUiFinished) return;
    if (_startupUiRunning) {
      _startupUiRerun = true;
      return;
    }
    _startupUiScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startupUiScheduled = false;
      if (mounted) unawaited(_runStartupUi());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Startup UI is single-flight; do not take native pending slots while
  /// behind a permission prompt or a user-directed import route. Rerun after
  /// this root becomes visible or the process resumes. Legacy steps already
  /// have individual persisted one-shot guards.
  Future<void> _runStartupUi() async {
    if (_startupUiFinished || _startupUiRunning || !_rootReadyForStartupUi) {
      return;
    }
    _startupUiRunning = true;
    try {
      await _launchBootstrap;
      if (!_rootReadyForStartupUi) return;
      if (_welcomeVisible) {
        // A cold-start URL can open its ordinary confirmation/import screen
        // above setup. A later wake-up while editing is deliberately queued.
        if (!_coldLinkRead && !_pendingLinkWake && !_onboardingChildOpen) {
          _coldLinkRead = true;
          await _openLxboxLinkRequest(waitUntilClosed: true);
        }
        return;
      }

      _pendingResumeWake = false;
      if (!mounted) return;
      await _openConnectAuth.handleOpenRequest(context);
      if (!_rootReadyForStartupUi) return;
      await _openTaildropRequest();
      if (!_rootReadyForStartupUi) return;
      _pendingLinkWake = false;
      await _openLxboxLinkRequest(waitUntilClosed: true);
      if (!_rootReadyForStartupUi) return;

      if (!mounted) return;
      _startupUiFinished = await StartupWizard(context, _vpn).run(
        canContinue: () => _rootReadyForStartupUi && !_welcomeVisible,
      );
    } catch (e) {
      // A broken platform/storage bootstrap must not lock somebody inside
      // setup. Explicit Skip remains usable; a new process can retry.
      AppLog.I.warning('Startup UI interrupted: ${e.runtimeType}');
      if (!_welcomeVisible) _startupUiFinished = true;
    } finally {
      _startupUiRunning = false;
      final rerun = _startupUiRerun;
      _startupUiRerun = false;
      if (mounted && _startupUiFinished) {
        // Signals during an Android permission prompt are not discarded.
        // Once the gate closes, normal foreground dispatch takes over.
        if (_pendingResumeWake) {
          _pendingResumeWake = false;
          unawaited(_openConnectAuth.handleOpenRequest(context));
          unawaited(_openTaildropRequest());
        }
        if (_pendingLinkWake) {
          _pendingLinkWake = false;
          unawaited(_openLxboxLinkRequest());
        }
        if (_lifecycle == AppLifecycleState.resumed) {
          _openConnectAuth.onState(context, foreground: true);
        }
        if (_deferredLocationPrompt) _onControllerChange();
        if (widget.showWelcome) unawaited(_hydrateAndMaybeNotify());
      } else if (mounted && !_welcomeVisible && rerun && _rootReadyForStartupUi) {
        _scheduleStartupUi();
      }
    }
  }

  OnboardingSourceSummary? _welcomeSourceSummary({Set<String>? persistedIds}) {
    if (!_welcomeSourcesReady || _welcomeSourcesUncertain ||
        (_onboardingChildOpen && persistedIds == null) ||
        _subController.stale || _subController.busy) {
      return null;
    }
    // Folder members are actual stored nodes, not separate controller
    // entries. Count a non-empty folder as one source without counting both
    // its member nodes and the mirrored list.nodes/last_node_count.
    final sources = _subController.entries.where((entry) {
      final list = entry.list;
      return (list is SubscriptionServers || list is UserServer ||
              (list is FolderServers && list.members.isNotEmpty)) &&
          (persistedIds == null || persistedIds.contains(entry.id));
    }).toList();
    if (sources.any((entry) =>
        entry.lastUpdateStatus == UpdateStatus.inProgress)) {
      return null;
    }
    return OnboardingSourceSummary(
      sourceCount: sources.length,
      // nodeCount can be the historical last_node_count until the body is
      // hydrated. Only actual parsed nodes can prove a loaded server.
      nodeCount: sources.fold(0, (n, entry) {
        final list = entry.list;
        return n + (list is FolderServers
            ? list.members.where((member) => member.node?.isGroup == false).length
            : list.nodes.where((node) => !node.isGroup).length);
      }),
      failedCount: sources.where((entry) =>
          entry.list is SubscriptionServers &&
          (entry.lastUpdateStatus == UpdateStatus.failed ||
              entry.nodesNotLoaded || entry.fileNeedsRepick)).length,
    );
  }

  Future<OnboardingSourceSummary?> _importFromWelcome(
    WelcomeImportIntent intent,
    TextEditingController draft,
    ThemeData preview,
  ) async {
    if (_onboardingChildOpen) return null;
    _onboardingChildOpen = true;
    try {
      await _launchBootstrap;
      if (!mounted || !_welcomeVisible || _subController.stale ||
          _subController.busy || !_rootReadyForStartupUi) {
        return null;
      }
      final action = switch (intent) {
        WelcomeImportIntent.clipboard => ServerImportAction.clipboard,
        WelcomeImportIntent.link => ServerImportAction.link,
        WelcomeImportIntent.qr => ServerImportAction.qr,
        WelcomeImportIntent.file => ServerImportAction.file,
        WelcomeImportIntent.adapter => ServerImportAction.adapter,
        WelcomeImportIntent.review => null,
      };
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Theme(
          data: preview,
          child: SubscriptionsScreen(
            subController: _subController,
            homeController: _controller,
            autoUpdater: _autoUpdater,
            onboardingImport: true,
            initialImportAction: action,
            importDraft: draft,
          ),
        ),
      ));
      if (!mounted || !_welcomeVisible || _subController.stale ||
          _subController.busy) {
        return null;
      }
      final after = (await SettingsStorage.getServerLists())
          .map((source) => source.id)
          .toSet();
      if (!mounted || _subController.stale) return null;
      // Retry and adapter edits keep the same source ID, so a membership
      // comparison cannot guarantee their latest state was written to disk.
      // Flush before reporting the result, including a saved-but-failed feed.
      try {
        await SettingsStorage.flushToDisk();
        if (mounted) setState(() => _welcomeSourcesUncertain = false);
      } catch (_) {
        if (mounted) setState(() => _welcomeSourcesUncertain = true);
        rethrow;
      }
      if (!mounted || _subController.stale) return null;
      return _welcomeSourceSummary(persistedIds: after);
    } finally {
      _onboardingChildOpen = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _openWelcomePrivacy(ThemeData preview) async {
    if (_onboardingChildOpen || !mounted) return;
    _onboardingChildOpen = true;
    try {
      await _launchBootstrap;
      if (!mounted || !_welcomeVisible || _subController.stale || !_rootReadyForStartupUi) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Theme(data: preview, child: DeviceIdentityScreen.global()),
      ));
    } finally {
      _onboardingChildOpen = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _completeWelcome(OnboardingAppearanceDraft? choice) async {
    if (!_welcomeVisible) return;
    // The preview has not mutated the global theme. Only Finish commits;
    // Skip leaves all loaded settings untouched.
    if (choice != null) {
      await _launchBootstrap;
      if (!mounted) return;
      if (_subController.stale) throw StateError('Setup workspace changed');
      await themeNotifier.applyAppearanceDraft(
        appearance: choice.appearance,
        dynamicColor: choice.dynamicColor,
        accentPreset: choice.accentPreset,
      );
    }
    if (!mounted) return;
    if (_subController.stale) throw StateError('Setup workspace changed');
    await FirstRunWelcomeStore.complete();
    if (!mounted) return;
    setState(() => _welcomeVisible = false);
    _startHomeTimers();
    // If Skip occurred before bootstrap settled, its normal finally block
    // starts subscriptions. If setup outlived bootstrap, start them now.
    unawaited(_launchBootstrap.then((_) => _startSubscriptionUpdates(),
        onError: (Object _) {}));
    _scheduleStartupUi();
  }

  /// §390 — единственная точка показа update-снека: кеш `last_known_version`
  /// на старте. `UpdateChecker.latest` при этом продолжает жить для About-блока
  /// и §047-эмиттера, но слушателя-показывателя у него больше нет.
  bool _updateSnackbarShown = false;
  Future<void> _hydrateAndMaybeNotify() async {
    await UpdateChecker.I.hydrate(localVersion: VersionInfo.I.version);
    final info = UpdateChecker.I.latest.value;
    if (info == null) return;
    if (_updateSnackbarShown) return;
    if (!mounted) return;
    // Флаг `_updateSnackbarShown` выставляется через `onShown` callback ровно
    // когда SnackBar реально показывается.
    await maybeShowUpdateSnackbar(
      context,
      info,
      onShown: () => _updateSnackbarShown = true,
    );
  }

  /// §274 — сборка конфига нашла Направления с фильтром-без-совпадений (Направление
  /// схлопнулся в block): исчезающая всплывашка снизу. Дедуп по stamp —
  /// один показ на сборку.
  int _prevNoNodesStamp = 0;
  void _onDirectionsWithoutNodes() {
    final stamp = _subController.directionsWithoutNodesStamp;
    if (stamp == _prevNoNodesStamp) return;
    _prevNoNodesStamp = stamp;
    final names = _subController.directionsWithoutNodes;
    if (names.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final msg = names.length == 1
          ? getLocalText.s("Direction \"%s\" matched no nodes — check its node filter.", names.first)
          : getLocalText.plural("%d directions matched no nodes — check their node filters.", names.length);
      // Без hideCurrentSnackBar: этот показ соседствует с actionable-снеками
      // того же rebuild-флоу («Config rebuilt … restart VPN», heal-счётчики)
      // — гасить их нельзя, встаём в очередь ScaffoldMessenger.
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ));
    });
  }

  /// §784 — сборка сняла правила, чья цель не существует (правило в
  /// хранилище цело), DNS-серверы с несуществующим detour и/или переключила
  /// маршрут по умолчанию на vpn-1:
  /// всплывашка снизу, один показ на сборку (дедуп по stamp). Конфиг при
  /// этом собран и применяется.
  int _prevRuleTargetsStamp = 0;
  final _ruleTargetsSnack = RuleTargetsSnack();
  void _onRuleTargets() {
    final stamp = _subController.ruleTargetsStamp;
    if (stamp == _prevRuleTargetsStamp) return;
    _prevRuleTargetsStamp = stamp;
    final dropped = _subController.droppedRuleTargets;
    final missingFinal = _subController.routeFinalMissing;
    final dnsDropped = _subController.droppedDnsDetours;
    final captured = _subController.capturedTargets;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ruleTargetsSnack.show(context,
          rules: dropped,
          dns: dnsDropped,
          missingFinal: missingFinal,
          captured: captured);
    });
  }

  /// §555 / задача 570 — предупреждения движка шаблона (`template_degraded`)
  /// за сборку: короткий снек «Template: N warnings» с переходом в шторку
  /// кодов (тексты реестра). Сохранение конфига они не блокируют; дедуп по
  /// stamp — один показ на сборку.
  int _prevTemplateStamp = 0;
  void _onTemplateWarnings() {
    final stamp = _subController.templateWarningsStamp;
    if (stamp == _prevTemplateStamp) return;
    _prevTemplateStamp = stamp;
    final items = _subController.templateWarnings;
    if (items.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showTemplateWarningsSnack(context, items);
    });
  }

  /// §761 — снимок, по которому цепочки проверены последний раз.
  Object? _chainCheckModel;
  Object? _chainCheckEntries;

  void _checkChainTroubles() {
    final model = _controller.state.configModel;
    final entries = _subController.entries;
    if (identical(model, _chainCheckModel) &&
        identical(entries, _chainCheckEntries)) {
      return;
    }
    _chainCheckModel = model;
    _chainCheckEntries = entries;
    unawaited(ChainTroubleState.I
        .refresh(model, [for (final e in entries) e.list]));
  }

  void _onControllerChange() {
    // §654 C — новый челлендж openconnect: диалог, если приложение на экране.
    if (mounted) {
      _openConnectAuth.onState(context,
          foreground: _lifecycle == AppLifecycleState.resumed &&
              _startupUiFinished &&
              !_welcomeVisible);
    }
    final state = _controller.state;
    final now = state.tunnel;
    if (now != _prevTunnel) _heroTunnelEpoch++;
    final nowError = state.lastError;
    if (now == TunnelStatus.connected) _heroAttemptError = null;
    // Задача 772 — список узлов ядра на главной (только при поднятом
    // туннеле): первый кадр после его появления.
    if (!_startupListMarked && state.nodes.isNotEmpty) {
      _startupListMarked = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => StartupTiming.I.mark('list'));
    }

    // §050 — location-permission stop → AlertDialog with "Open Settings"
    // button instead of plain error. Background: ACCESS_BACKGROUND_LOCATION
    // on API 30+ can only be granted through Settings (not via runtime
    // permission dialog), so we explain and offer button. §279 — native
    // string protocol parsed into typed StopReason at ingestion
    // (HomeController), no string surgery here.
    final nowReason = state.stopReason;
    if (nowReason is! StopPermissionLocation) _deferredLocationPrompt = false;
    if (nowReason is StopPermissionLocation &&
        (nowError != _prevError || _deferredLocationPrompt) &&
        !_startupUiFinished) {
      // Keep native permission errors queued while welcome/permissions own
      // the initial presenter. Do not clear the state before showing it.
      _deferredLocationPrompt = true;
    }
    if ((nowError != _prevError || _deferredLocationPrompt) &&
        nowReason is StopPermissionLocation &&
        _startupUiFinished &&
        !_permissionDialogShowing) {
      _deferredLocationPrompt = false;
      _permissionDialogShowing = true;
      final permName = nowReason.permissions;
      // Clear immediately so toast/snackbar для same error не показывается.
      _controller.clearError();
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showLocationPermissionDialog(context, permName);
        _permissionDialogShowing = false;
      });
    }
    // §166 — обычные ошибки показываем ВСПЛЫВАШКОЙ СНИЗУ (SnackBar), не красным
    // баннером сверху. Новая lastError (не location-alert, тот обработан выше) →
    // snackbar + clearError, чтобы верхний banner не зажёгся. Location-alert и
    // config_load_error идут своими путями (dialog / отдельный banner-ключ).
    if (nowError != _prevError &&
        nowError != null &&
        nowReason is! StopPermissionLocation) {
      final msg = nowError;
      _controller.clearError();
      // Причину остановки ядра уже показывает плашка «Stopped: …» сверху —
      // всплывашка снизу с тем же текстом была бы дублем.
      final shownOnTop = _destination == 0 &&
          CoreStopNotice.I.active &&
          msg is StopReasonMsg &&
          CoreStopNotice.I.message == msg.reason.message();
      // The attempted start stays visible on Home. Guard check/retry errors
      // are held until the actual attempt finishes, and are discarded on
      // success or a clean cancellation. Other tabs still get their existing
      // event notification so failures are not hidden from the user.
      final heroFailure = _startingFromHero && !state.tunnelUp &&
          !CoreStopNotice.I.active;
      if (heroFailure) _heroAttemptError = msg;
      final shownInline = heroFailure && _destination == 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Прежнюю всплывашку гасим и тогда: после перезапуска, от которого
        // ядро отказалось, снизу висело бы «…VPN reloaded» рядом с плашкой.
        final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
        if (shownOnTop || shownInline) return;
        messenger.showSnackBar(SnackBar(
          content: Text(msg.render()),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
        ));
      });
    }

    // §083 — per-direction match-filter memory. Направление сменилось → save старого
    // + restore нового. ViewModel уведомляет панель деталей о реальной смене.
    _filter.syncDirection(state.selectedGroup);

    // §105 — накопление активного времени туннеля (порог nudge-диалога).
    // tick() дешёвый: пишет не чаще раза в минуту, сам решает когда.
    final wasUp = _prevTunnel == TunnelStatus.connected;
    final isUp = now == TunnelStatus.connected;
    if (wasUp != isUp) {
      unawaited(ActiveTimeTracker.I.onTunnelChanged(isUp));
    } else if (isUp) {
      unawaited(ActiveTimeTracker.I.tick());
    }
    // §105 — пока туннель активен, проверяем, не пришло ли время сообщению.
    if (isUp) unawaited(_nudgeTick());

    // §357 — Debug API `/nudges/preview`: одноразовый запрос немедленного
    // показа сообщения вне гейтов ленты (пороги/очередь/туннель не важны).
    final preview = _controller.takeNudgePreview();
    if (preview != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => LxboxChatScreen(
              preview: preview, buildScreen: _buildNudgeScreen),
        )));
      });
    }

    _prevTunnel = now;
    _prevError = nowError;
  }

  bool _permissionDialogShowing = false;
  bool _deferredLocationPrompt = false;

  /// init подписок + затем `start()` AutoUpdater'а (триггер #1 appStart
  /// и заведение periodic-таймера на 1 час). Порядок важен — AutoUpdater
  /// итерирует `entries`, они должны быть загружены с диска.
  ///
  /// Bootstrap-config после init:
  ///   - если в storage есть subs но native ещё не имеет загруженного config'а
  ///     (`state.configRaw.isEmpty`) — auto-bootstrap (исходный сценарий).
  ///   - §076: если `subController.configDirty == true` (восстановлен из
  ///     mtime compare в `init`, означает kill mid-edit оставил settings
  ///     новее saved config) — также bootstrap. Тихое согласование.
  ///
  /// Закрывает класс «UI пустой после backup-import + restart» / «storage
  /// был мутирован через Debug API» / «kill во время editing → старый config».
  /// §417 — перед загрузкой workspace: пробы держат `cache.db` (§286),
  /// туннель — тем более. Возвращает «был ли туннель поднят» — новый
  /// `HomeScreen` поднимет его после пересборки.
  ///
  /// §515 — плюс апдейтер подписок. `dispose()` (в `dispose` экрана, то есть
  /// ПОСЛЕ загрузки слота) снимал только таймеры, а идущий проход продолжался:
  /// между подписками у него 10 с ± 2 с, и подписки прежнего слота уезжали в
  /// сцену нового. `halt()` прерывает проход на ближайшей проверке. Ответ уже
  /// летящего HTTP ловит барьер поколения в
  /// `SubscriptionController._persist` (§515) — здесь закрыт штатный путь.
  Future<bool> _stopForWorkspaceSwitch() async {
    _autoUpdater.halt();
    ProbeLifecycle.I.haltAll();
    final wasUp = _controller.state.tunnelUp;
    if (_controller.state.tunnel != TunnelStatus.disconnected) {
      await _controller.stop();
    }
    return wasUp;
  }

  Future<void> _initSubsAndAutoUpdate() async {
    await _subController.init();
    // Задача 772 — хранилище подписок прочитано, регидрация запущена.
    StartupTiming.I.mark('subscriptions');
    // Задача 772 — время пересборки на старте (только когда она была).
    int? rebuildMs;

    // §101 — bootstrap обязан дождаться:
    //   1. rehydrationDone — ноды подписок восстановлены из HTTP-кеша
    //      (иначе соберём конфиг из nodes=[] и молча потеряем подписку);
    //   2. _controllerInit — HomeController прочитал существующий config
    //      (нужен для решения `configRaw.isEmpty`; раньше — delay 100ms).
    try {
      await Future.wait([_subController.rehydrationDone, _controllerInit]);
      // До решения о пересборке: включённые серверы — в первый же конфиг.
      await _subController.restoreMasqueRejects();
      // Статистика: проверка «пора ли» на событиях окна — после регидрации,
      // чтобы отчёт видел узлы подписок.
      UsageSender.I.attach();
      // Задача 772 — точка «готов»: первый кадр с конфигом и узлами подписок.
      WidgetsBinding.instance
          .addPostFrameCallback((_) => StartupTiming.I.readyShown());
      if (mounted) {
        final hasEntries = _subController.entries.isNotEmpty;
        final emptyConfig = _controller.state.configRaw.isEmpty;
        final tunnelUp = _controller.state.tunnelUp;
        final dirty = _subController.configDirty;
        // §116 — лог триггера для девайс-смока (какой путь bootstrap'а горит).
        AppLog.I.info('bootstrap: entries=$hasEntries emptyConfig=$emptyConfig '
            'tunnelUp=$tunnelUp dirty=$dirty');

        // §417 — одноразовый флаг «VPN был поднят до загрузки workspace».
        final autoConnect = WorkspaceController.I.takePendingAutoConnect();
        // §768 — фоновый старт (автозапуск, плитка) отказал: конфиг был от
        // прошлой версии приложения. Пересобираем ниже (он грязный) и
        // поднимаем VPN, о котором человек уже просил.
        final startAfterRebuild = await _vpn.takeStartAfterRebuild();
        if (!mounted) return;
        // 781 — решение вынесено в чистую функцию (таблица в тесте); новое
        // правило: источников нет, а устаревший конфиг на диске есть.
        final action = bootstrapConfigAction(
          hasEntries: hasEntries,
          emptyConfig: emptyConfig,
          tunnelUp: tunnelUp,
          dirty: dirty,
        );
        // Конфиг актуален, сборки не будет: пометки сборки (⚠ у серверов,
        // бейджи подписок и папок) — из файла рядом с конфигом. Не ждём:
        // старт не замедляется, свежая сборка, прошедшая раньше, не
        // затирается.
        if (action == BootstrapConfigAction.none && hasEntries && !emptyConfig) {
          unawaited(_subController
              .restoreLastBuildRecords(_controller.state.configRaw));
        }
        if (action == BootstrapConfigAction.configLoadError) {
          // §116 case B — конфиг не прочёлся, но туннель жив и несёт рабочий
          // конфиг. НЕ пересобираем (нечего примирять, пересборка+tunnelUp =
          // ложный «config changed»). Постоянная error-плашка + рестарт.
          _controller.markConfigLoadError();
        } else if (action == BootstrapConfigAction.rebuild) {
          // case A (нет конфига, туннель не поднят) или реальный dirty →
          // пересобрать. Дифф в saveParsedConfig снимет ложный «config changed»,
          // если конфиг совпал с работающим.
          //
          // §338 — через общую воронку, а не голый generate+save: VpnService
          // переживает kill приложения, так что холодный старт с dirty при
          // ЖИВОМ туннеле реален — и хук автоприменения должен сработать и
          // здесь, иначе розовая плашка переживает включённую галку.
          // Внутри тот же generateConfig + saveParsedConfig + §107-restore.
          final rebuildClock = Stopwatch()..start();
          await _rebuildAndClearDirty(silent: true);
          rebuildMs = rebuildClock.elapsedMilliseconds;
          if (mounted) setState(() {});
          // §417 — поднять VPN снова ПОСЛЕ пересборки: конфиг слота
          // записан через saveConfig и лежит в native-кэше. Пересборка не
          // удалась (dirty остался) — на чужом конфиге не стартуем.
          if (autoConnect && mounted) {
            if (!_subController.configDirty) {
              // §605 — тот же путь, что у кнопки Start: страховка отказа ядра
              // (фича 478), иначе набор с отвергаемым узлом не поднимался.
              await _runWithCoreRejectGuard();
            } else {
              AppLog.I.warning(
                  'workspaces: auto-connect skipped — config still dirty');
            }
          }
        } else if (autoConnect) {
          AppLog.I.warning('workspaces: auto-connect skipped — nothing to '
              'rebuild (entries=$hasEntries dirty=$dirty)');
        }
        // §768 — старт, отложенный до пересборки. Пересборка не удалась
        // (конфиг всё ещё грязный) — со старым конфигом не стартуем.
        if (startAfterRebuild && !autoConnect && mounted &&
            !_controller.state.tunnelUp) {
          // 797 — при блокировке (§037) пересборки нет и флаг не гаснет:
          // стартует закреплённый конфиг, отметку версии обновит старт.
          if (!_subController.configDirty ||
              await SettingsStorage.getConfigLockedForDebug()) {
            AppLog.I.info('update: starting VPN deferred by the background start');
            await _runWithCoreRejectGuard();
          } else {
            AppLog.I.warning('update: deferred start skipped — config still dirty');
          }
        }
      }
    } catch (e) {
      // §101 review: throw из HomeController.init() (PlatformException из
      // getVpnStatus и т.п.) или saveParsedConfig не должен убивать метод —
      // ниже единственный call-site AutoUpdater.start() во всём app.
      // Bootstrap скипается, работаем с прежним конфигом.
      AppLog.I.error('Bootstrap skipped: ${humanizeError(e).renderEn()}');
    } finally {
      // §101 — AutoUpdater после bootstrap'а: его appStart-fetch'и персистят
      // настройки (mtime bump) и не должны попадать в окно сборки конфига.
      // mounted-guard: после dispose (autoUpdater остановлен) не рестартуем.
      // 781 — после восстановления бэкапа первый проход принудительный.
      // Запрос забирает только живой владелец сцены: бутстрап прежнего
      // экрана, дошедший сюда после remount'а, его не съест.
      _startSubscriptionUpdates();
      // 027F — итог обновления при закрытом окне — плашкой. После бутстрапа:
      // первое «подключено» при открытии окна на работающем VPN гасит
      // плашку, а обновление этим подключением не применено.
      if (mounted) {
        BackgroundUpdateBridge.applyPendingNotice(
            onRefusal: _controller.showReloadRefusal,
            restored: _subController.masqueRestored);
      }
      StartupTiming.I.bootstrapDone(
          note: rebuildMs == null ? 'no rebuild' : 'rebuild $rebuildMs ms');
    }
  }

  Future<void> _loadHapticPref() async {
    await HapticService.I.loadFromPrefs();
  }

  @override
  void dispose() {
    unawaited(_pendingLinkSubscription?.cancel());
    // Порядок: сначала отменяем side-effects (timer, listener),
    // потом сами владельцы (autoUpdater имеет ref на subController,
    // controller имеет ref на autoUpdater — dispose в обратном порядке
    // созданию).
    final idleRetry = _idleRetryListener;
    if (idleRetry != null) {
      _subController.removeListener(idleRetry);
      _idleRetryListener = null;
    }
    _updateCheckTimer?.cancel(); // §141 P1.9f
    unawaited(_directionDeletedSub?.cancel());
    _filter.dispose();
    _controller.removeListener(_onControllerChange);
    _subController.removeListener(_onDirectionsWithoutNodes);
    _subController.removeListener(_onRuleTargets);
    // Итог сборки этой сцены не переживает её (смена воркспейса).
    _ruleTargetsSnack.dismiss();
    _subController.removeListener(_onTemplateWarnings);
    _controller.removeListener(_checkChainTroubles);
    _subController.removeListener(_checkChainTroubles);
    _controller.onMemberSelected = null;
    WidgetsBinding.instance.removeObserver(this);
    homeReturnObserver.clearHandler();
    _autoUpdater.dispose();
    _ruleSetAutoUpdater.dispose();
    // Ownership contract: HomeScreen владеет controller'ами.
    // Раньше dispose пропускался — на проде ОС гасит процесс, но в
    // тестах / hot reload / будущем смене root widget'а получали бы
    // утечку _statusSub, heartbeat timer, transient timer, ChangeNotifier
    // listeners.
    _controller.dispose();
    _subController.dispose();
    super.dispose();
  }

  // §216 — когда app ушёл в настоящий фон (для замера длительности сна).
  DateTime? _pausedAt;
  static const _bgSnackThreshold = Duration(seconds: 30);

  /// §707 — тап по уведомлению Taildrop: вкладка Network узла-получателя.
  /// Узла нет в работающем конфиге — экран сам скажет «Not found».
  Future<void> _openTaildropRequest() async {
    final tag = await CcChannel.instance.takeTaildropOpenRequest();
    if (tag == null || tag.isEmpty || !mounted) return;
    viewOutboundJson(context, tag, _controller.state,
        subController: _subController,
        homeController: _controller,
        openNetwork: true);
  }

  /// Задача 819 — приложение открыли ссылкой `lxbox://`: правила — Routing →
  /// Rules и предпросмотр импорта, подписка и сервер — Servers и
  /// подтверждение добавления. Другие действия снаружи не исполняются.
  Future<void> _openLxboxLinkRequest({bool waitUntilClosed = false}) async {
    // Список источников прочитан: добавлять в недочитанный нельзя.
    await Future.wait([_controllerInit, _subController.rehydrationDone]);
    if (!mounted || _subController.stale) return;
    final link = await CcChannel.instance.takeRulesLinkRequest();
    if (link == null || link.isEmpty || !mounted) return;
    if (isHappLink(link)) {
      await _showLinkScreen((_) => SubscriptionsScreen(
            subController: _subController,
            homeController: _controller,
            autoUpdater: _autoUpdater,
            link: link,
          ), waitUntilClosed: waitUntilClosed);
      return;
    }
    if (!isRulesLink(link)) {
      try {
        parseLxboxLink(link);
      } on LxboxLinkException catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(lxboxLinkErrorText(e.message))));
        return;
      }
      await _showLinkScreen((_) => SubscriptionsScreen(
            subController: _subController,
            homeController: _controller,
            autoUpdater: _autoUpdater,
            link: link,
          ), waitUntilClosed: waitUntilClosed);
      return;
    }
    await _showLinkScreen((_) => RoutingScreen(
          subController: _subController,
          homeController: _controller,
          initialTab: RoutingTab.rules,
          rulesLink: link,
        ), waitUntilClosed: waitUntilClosed);
  }

  /// Экран, открытый прошлой ссылкой. Пока он сверху, новая ссылка его
  /// заменяет: иначе каждая добавляла бы ещё один шаг «назад».
  Route<void>? _linkRoute;

  Future<void> _showLinkScreen(
    WidgetBuilder builder, {
    bool waitUntilClosed = false,
  }) async {
    final route = MaterialPageRoute<void>(builder: builder);
    final navigator = Navigator.of(context);
    final replace = _linkRoute?.isCurrent ?? false;
    _linkRoute = route;
    final closed = replace
        ? navigator.pushReplacement<void, void>(route)
        : navigator.push(route);
    if (waitUntilClosed) {
      await closed;
    } else {
      unawaited(closed);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      _controller.onAppResumed();
      AiChatController.I.appShown(true); // вопросы по времени и новое в чатах
      // §654 C / §707 / 819 — foreground requests remain native until
      // the startup presenter can route them without covering welcome.
      if (_startupUiFinished) {
        unawaited(_openConnectAuth.handleOpenRequest(context));
        unawaited(_openTaildropRequest());
        unawaited(_openLxboxLinkRequest());
        _openConnectAuth.onState(context, foreground: true);
      } else {
        _pendingResumeWake = true;
        _scheduleStartupUi();
      }
      _ruleSetAutoUpdater.onAppResumed(); // §366
      // §291 — досмотреть подписки на возврате из фона: periodic-таймер спит
      // вместе с замороженным процессом (свёрнут + VPN off), так что вечером
      // «обновлено 14ч назад». Не блокирует resync; `_running`/min-retry сами
      // защищают от частых сворачиваний, тумблер/updateIntervalHours==0 чтит.
      if (!_welcomeVisible && _subscriptionUpdatesStarted) {
        unawaited(_autoUpdater.maybeUpdateAll(UpdateTrigger.resumed));
      }
      unawaited(_nudgeTick());
      _maybeShowResumeSnack(); // §216
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // §141 P0.2 — фон: гасим heartbeat-таймер (resident-drain). Resume вернёт
      // его через onAppResumed. `inactive` НЕ трогаем — это короткие transient
      // переходы (шторка, звонок, app-switcher preview), не настоящий фон.
      _pausedAt = DateTime.now(); // §216
      _controller.onAppPaused();
      AiChatController.I.appShown(false);
      _filter.flushPersist(); // задача 083 — фильтры на диск до фона
      // §366 — в фоне rule-set'ы не качаем: отменяем запланированную проверку.
      _ruleSetAutoUpdater.onAppPaused();
    }
  }

  // §216 — после ДОЛГОГО фона (> порога) при активном туннеле показываем
  // ненавязчивый SnackBar: стрим/heartbeat поднимаются после сна. Короткие
  // переходы (шторка/switcher) порога не достигают → без спама.
  void _maybeShowResumeSnack() {
    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (pausedAt == null) return;
    if (DateTime.now().difference(pausedAt) < _bgSnackThreshold) return;
    if (!_controller.state.tunnelUp) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(getLocalText.s("Resumed — syncing tunnel…")),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  /// §105/§356 — не пора ли следующему сообщению ленты прийти в чат «L×Box»
  /// (802): приложение на экране, VPN работает, сессия и наработка дошли до
  /// порогов. Зовётся при возврате в приложение и из [_onControllerChange]
  /// (~раз в секунду при connected).
  Future<void> _nudgeTick() async {
    if (!mounted || _lifecycle != AppLifecycleState.resumed) return;
    final since = _controller.state.connectedSince;
    if (since == null) return;
    await LxboxChat.I.tick(
        currentSessionSeconds: DateTime.now().difference(since).inSeconds);
  }

  /// §357 — резолв lxbox-действия в экран приложения. null → кнопка
  /// скрывается (незнакомый маршрут у старой версии / гейт не прошёл).
  /// Контроллеры остаются во владельце верхнеуровневых вкладок.
  Widget? _buildNudgeScreen(NudgeLinkAction a) {
    if (a.action == 'add') {
      // Prefill поля ввода — добавление подтверждает сам юзер (§357: без
      // авто-add, nudges.json приезжает с GitHub).
      return SubscriptionsScreen(
        subController: _subController,
        homeController: _controller,
        autoUpdater: _autoUpdater,
        initialInput: a.payload,
      );
    }
    if (a.action != 'route' || !isResolvableNudgeAction(a)) return null;
    final segs = routeSegments(a);
    final tab = segs.length > 1 ? segs[1] : null;
    final at = nudgeRouteTabIndex(segs.first, tab);
    switch (segs.first) {
      case 'servers':
        return SubscriptionsScreen(
          subController: _subController,
          homeController: _controller,
          autoUpdater: _autoUpdater,
        );
      case 'routing':
        return RoutingScreen(
          subController: _subController,
          homeController: _controller,
          initialTab: RoutingTab.values[at],
        );
      case 'dns':
        // §655 — DNS стал вкладкой Routing; `route:dns` из уже
        // опубликованных nudge-сообщений ведёт на неё.
        return RoutingScreen(
          subController: _subController,
          homeController: _controller,
          initialTab: RoutingTab.dns,
        );
      case 'vpn-settings':
        return SettingsScreen(
          subController: _subController,
          homeController: _controller,
          initialTab: at,
        );
      case 'app-settings':
        return AppSettingsScreen(initialTab: at);
      case 'speedtest':
        return DiagnosticsScreen(
          homeController: _controller,
          tool: DiagnosticsTool.speedTest,
        );
      case 'diagnostics':
        return DiagnosticsScreen(
          homeController: _controller,
          tool: tab == null ? null : DiagnosticsTool.values[at],
        );
      case 'stats':
        // Как пункт drawer: без поднятого туннеля данных нет — кнопку прячем.
        if (!_controller.state.tunnelUp) return null;
        return StatsScreen(
          configRaw: _controller.state.activeConfigRaw,
          subController: _subController,
          homeController: _controller,
          initialTab: StatsTab.values[at],
        );
      case 'config':
        return ConfigScreen(
          controller: _controller,
          subController: _subController,
        );
      case 'debug':
        return DebugScreen(initialTab: at);
      case 'about':
        return const AboutScreen();
      case 'profiler':
        // Семантический алиас: трафик-профайлер («куда ходят приложения») —
        // вкладка Live на Statistics (§264-266). НЕ Debug/Profiling: там
        // pprof-слепки ядра, другая фича. Гейт как у stats.
        if (!_controller.state.tunnelUp) return null;
        return StatsScreen(
          configRaw: _controller.state.activeConfigRaw,
          subController: _subController,
          homeController: _controller,
          initialTab: StatsTab.live,
        );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_welcomeVisible) {
      return ListenableBuilder(
        listenable: _subController,
        builder: (context, _) => MonetBoxOnboardingScreen(
          initialDraft: _welcomeInitialDraft,
          sources: _welcomeSourceSummary(),
          sendHwid: SubscriptionIdentity.sendHwid,
          onImport: _importFromWelcome,
          onPrivacy: _openWelcomePrivacy,
          onComplete: _completeWelcome,
        ),
      );
    }
    return ExpressiveHomeTabs(
      selectedIndex: _destination,
      onSelect: (index) => _selectDestination(index, fromDock: true),
      pages: [
        ThemeFeedbackRoleScope(
          group: ThemeFeedbackGroup.home,
          child: _buildDashboard(),
        ),
        _openedDestinations.contains(1)
            ? ThemeFeedbackRoleScope(
                group: ThemeFeedbackGroup.servers,
                child: SubscriptionsScreen(
                  subController: _subController,
                  homeController: _controller,
                  autoUpdater: _autoUpdater,
                  embedded: true,
                  addRequest: _serverAddRequest,
                  serverSlivers: [
                    DashboardRouteSlivers(
                      listenable: _controller,
                      stateOf: () => _controller.state,
                      onSelect: (tag) => unawaited(_selectLiveRoute(tag)),
                      onDetails: _openDashboardNodeDetails,
                      onManage: _openConnectionTools,
                      onLatency: () => _quickPing(_controller.state),
                      isLatencyRunning: () => _controller.massPingRunning,
                      selectionFeedbackManagedByOwner: true,
                    ),
                  ],
                ),
              )
            : const SizedBox.shrink(),
        _openedDestinations.contains(2)
            ? ThemeFeedbackRoleScope(
                group: ThemeFeedbackGroup.settings,
                child: RoutesWorkspaceScreen(
                  homeController: _controller,
                  subController: _subController,
                ),
              )
            : const SizedBox.shrink(),
        _openedDestinations.contains(3)
            ? ThemeFeedbackRoleScope(
                group: ThemeFeedbackGroup.settings,
                child: ExpressiveSettingsScreen(
                  controller: _controller,
                  subController: _subController,
                  autoUpdater: _autoUpdater,
                  buildRouteScreen: _buildNudgeScreen,
                  stopForWorkspaceSwitch: _stopForWorkspaceSwitch,
                  onOpenConnectionTools: _openConnectionTools,
                ),
              )
            : const SizedBox.shrink(),
      ],
    );
  }

  void _selectDestination(
    int index, {
    bool openAdd = false,
    bool fromDock = false,
    bool fromHeroAdd = false,
    bool suppressFeedback = false,
    bool fromRouteCard = false,
  }) {
    if (index == _destination && !openAdd) return;
    final surfaceChanged = index != _destination;
    FocusManager.instance.primaryFocus?.unfocus();
    final action = switch (index) {
      0 => ThemeFeedbackAction.navHome,
      1 => ThemeFeedbackAction.navServers,
      2 => ThemeFeedbackAction.navRoutes,
      _ => ThemeFeedbackAction.navSettings,
    };
    final binding = !fromHeroAdd && (fromDock || fromRouteCard)
        ? ThemeFeedbackScope.recordAccepted(
            context,
            action,
            stock: fromRouteCard
                ? ThemeFeedbackStockCues.selectionWithClick
                : ThemeFeedbackStockCues.selection,
            legacyMaterialTap: fromRouteCard,
          )
        : const ThemeFeedbackBinding(owned: false);
    if (!binding.owned && !suppressFeedback) HapticService.I.onSelection();
    setState(() {
      _destination = index;
      _openedDestinations.add(index);
      if (index == 1 && openAdd) _serverAddRequest++;
    });
    if (surfaceChanged) ThemeFeedbackScope.routeSurfaceChanged(context);
    if (index == 0) _onReturnToHome();
  }

  bool _showEmptyGuide(HomeState state) => showAddServerGuide(
    tunnelUp: state.tunnelUp,
    configEmpty: state.configRaw.isEmpty,
    configNodeCount: state.configModel.nodeCount,
    anyServerNodes: _subController.entries.any(
      (e) => e.nodeCount > 0 || e.list.nodes.isNotEmpty,
    ),
  );

  Widget _buildDashboard() => ListenableBuilder(
    listenable: Listenable.merge([
      _controller,
      _subController,
      CoreRejectState.I,
      themeNotifier,
    ]),
    builder: (context, _) {
      final real = _controller.state;
      // Debug preview is visual only, the configuration is not mutated.
      final state = _controller.previewEmpty
          ? real.copyWith(configRaw: '', nodes: const [])
          : real;
      final checking = CoreRejectState.I.checking && !state.tunnelUp;
      final moving = state.tunnel == TunnelStatus.connecting ||
          state.tunnel == TunnelStatus.stopping;
      final empty = (_controller.previewEmpty && !state.tunnelUp) ||
          _showEmptyGuide(state);
      final canToggle = !state.busy &&
          !moving &&
          !_startingFromHero &&
          !_heroStopConfirming &&
          !CoreRejectState.I.guardActive;
      final canRetry = canToggle && !state.tunnelUp && !empty;

      return VpnDashboardView(
        signal: themeNotifier.signalHome,
        state: state,
        needsServer: empty,
        preparing: _startingFromHero && !moving && !state.tunnelUp && !checking,
        checkingLabel: checking
            ? getLocalText.plural(
                'Checking servers… (%d disabled)',
                CoreRejectState.I.disabled.length,
              )
            : null,
        onToggle: checking || canToggle ? _toggleHero : null,
        onOpenDiagnostics: () => unawaited(Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => DiagnosticsScreen(homeController: _controller)),
        )),
        onHeroAction: (action, legacyPressAttempted) => _toggleHero(
          expectedAction: action,
          legacyPressAttempted: legacyPressAttempted,
          recordFeedback: true,
        ),
        headerAction: ExpressiveIconButton(
          feedbackAction: ThemeFeedbackAction.homeRoutingMode,
          tooltip: getLocalText.s('Routing mode'),
          icon: const Icon(Icons.alt_route_rounded),
          onPressed: _openRoutingMode,
        ),
        route: _activeRoute(state),
        traffic: state.tunnelUp
            ? TrafficBar(
                state: state,
                controller: _controller,
                subController: _subController,
                showDetails: false,
                signal: themeNotifier.signalHome,
              )
            : null,
        notices: HomeConnectionNotices(
          controller: _controller,
          subController: _subController,
          state: state,
          onRebuild: _rebuildAndClearDirty,
          canConfirmStop: () => mounted && _destination == 0 &&
              _lifecycle == AppLifecycleState.resumed && !_welcomeVisible,
          blockingOnly: true,
          attemptFailure: _startingFromHero || CoreRejectState.I.guardActive
              ? null
              : _heroAttemptError,
          onRetry: canRetry
              ? (bannerContext) => _toggleHero(
                    expectedAction: ThemeFeedbackAction.homeConnect,
                    recordFeedback: true,
                    retryContext: bannerContext,
                  )
              : null,
        ),
        secondaryNotices: HomeConnectionNotices(
          controller: _controller,
          subController: _subController,
          state: state,
          onRebuild: _rebuildAndClearDirty,
          canConfirmStop: () => mounted && _destination == 0 &&
              _lifecycle == AppLifecycleState.resumed && !_welcomeVisible,
          blockingOnly: false,
        ),
      );
    },
  );

  void _toggleHero({
    ThemeFeedbackAction? expectedAction,
    bool legacyPressAttempted = false,
    bool recordFeedback = false,
    BuildContext? retryContext,
  }) {
    if (!mounted ||
        _destination != 0 ||
        _lifecycle != AppLifecycleState.resumed ||
        _welcomeVisible) {
      return;
    }
    if (retryContext != null &&
        (!retryContext.mounted ||
            ModalRoute.of(retryContext)?.isCurrent != true ||
            _heroAttemptError == null ||
            CoreStopNotice.I.active)) {
      return;
    }
    final current = _controller.state;
    final checking = CoreRejectState.I.checking && !current.tunnelUp;
    final moving = current.tunnel == TunnelStatus.connecting ||
        current.tunnel == TunnelStatus.stopping;
    final accepted = dashboardHeroAction(
      state: current,
      checking: checking,
      preparing: _startingFromHero && !moving && !current.tunnelUp && !checking,
      needsServer: _controller.previewEmpty || _showEmptyGuide(current),
      enabled: checking ||
          (!_startingFromHero &&
              !_heroStopConfirming &&
              !current.busy &&
              !moving &&
              !CoreRejectState.I.guardActive),
    );
    if (accepted == null ||
        (expectedAction != null && expectedAction != accepted)) {
      return;
    }

    // The original pointer-down feedback is preserved for unowned actions.
    // If consent changes mid-gesture, do not replay a new cue after that raw
    // press. The accepted action itself must remain independent of feedback.
    var feedbackOwned = false;
    if (recordFeedback) {
      feedbackOwned = legacyPressAttempted
          ? ThemeFeedbackScope.ownsCurrent(
              context,
              accepted,
              stock: vpnHeroStockFeedback,
            )
          : ThemeFeedbackScope.recordAccepted(
              retryContext ?? context,
              accepted,
              stock: retryContext == null
                  ? vpnHeroStockFeedback
                  : ThemeFeedbackStockCues.materialTap,
              legacyMaterialTap: retryContext != null,
            ).owned;
    }
    if (accepted == ThemeFeedbackAction.homeCancel) {
      CoreRejectState.I.cancelRun();
      return;
    }
    if (accepted == ThemeFeedbackAction.homeDisconnect) {
      final epoch = _heroTunnelEpoch;
      bool stillConnected() => dashboardHeroStopCanConfirm(
            state: _controller.state,
            openedEpoch: epoch,
            currentEpoch: _heroTunnelEpoch,
            visible: mounted &&
                _destination == 0 &&
                _lifecycle == AppLifecycleState.resumed,
          );
      final needsConfirmation = current.traffic.activeConnections > 3;
      if (needsConfirmation) setState(() => _heroStopConfirming = true);
      unawaited(
        confirmStop(
          context,
          _controller,
          current,
          canConfirm: stillConnected,
          onConfirmed: recordFeedback
              ? (dialog) => ThemeFeedbackScope.recordAccepted(
                    dialog,
                    ThemeFeedbackAction.homeStop,
                    stock: vpnStopConfirmationStockFeedback,
                    legacyMaterialTap: true,
                  )
              : null,
        ).whenComplete(() {
          if (mounted && needsConfirmation) {
            setState(() => _heroStopConfirming = false);
          }
        }),
      );
      return;
    }
    if (accepted == ThemeFeedbackAction.sourceAdd) {
      // One accepted Add action, not an accidental connect plus nav plus
      // automatically opened source sheet. The explicit next choice is separate.
      _selectDestination(
        1,
        openAdd: true,
        fromHeroAdd: true,
        suppressFeedback: feedbackOwned,
      );
      return;
    }
    setState(() {
      _heroAttemptError = null;
      _startingFromHero = true;
    });
    unawaited(_startWithAutoRefresh().whenComplete(() {
      if (mounted) setState(() => _startingFromHero = false);
    }));
  }

  void _openRoutingMode() => unawaited(
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettingsScreen.routingMode(
        subController: _subController,
        homeController: _controller,
      ),
    )),
  );

  void _quickPing(HomeState state, {bool useAdvancedFilters = false}) {
    if (!state.tunnelUp) return;
    if (_controller.massPingRunning) {
      _controller.cancelMassPing();
    } else if (!state.busy && state.nodes.isNotEmpty) {
      unawaited(_controller.runMassUrltest(
        order: useAdvancedFilters
            ? _nodeList.computeDisplayList(state)
            : state.sortedNodes,
      ));
    }
  }

  void _openDashboardNodeDetails(String tag) => viewOutboundJson(
    context,
    tag,
    _controller.state,
    subController: _subController,
    homeController: _controller,
  );

  Widget _activeRoute(HomeState state) {
    final selection = state.activeInGroup;
    final routes = DashboardRoutes(state);
    if (!state.tunnelUp || selection == null) {
      final empty = _showEmptyGuide(state);
      return ActiveRouteCard(
        nodeName: empty
            ? getLocalText.s('No server selected')
            : state.tunnelUp
            ? getLocalText.s('No active route')
            : getLocalText.s('Browse servers'),
        subscriptionName: empty
            ? getLocalText.s(
                'Connect a subscription or add a node manually to get started.',
              )
            : state.tunnelUp
            ? null
            : getLocalText.s('No active route'),
        onSelect: empty
            ? null
            : state.tunnelUp
            ? routes.canSwitch && routes.tags.isNotEmpty && _pendingRoute == null
              ? () => unawaited(_chooseDashboardNode(state))
              : null
            : () => _selectDestination(1, fromRouteCard: true),
        feedbackManagedByOwner: !empty && !state.tunnelUp,
      );
    }
    final tag = routes.winnerOf(selection) ?? selection;
    final owner = ownerOfTag(
      tag,
      _subController.entries,
      emittedTagMap: _subController.lastEmittedTagMap,
    );
    final entry = owner == null ? null : _subController.entries[owner.entryIndex];
    final subscription = entry?.list is SubscriptionServers ? entry : null;
    final name = routes.name(tag);
    return ActiveRouteCard(
      nodeName: subscription == null
          ? name
          : TagResolver.stripPrefix(name, subscription.list.tagPrefix),
      subscriptionName: subscription?.displayName,
      latency: routes.delayOf(selection),
      approximate: routes.delayIsApproximate(selection),
      testing: routes.testing(selection),
      automatic: routes.isAutomatic(selection),
      showLatency: true,
      pendingName: _pendingRoute != null &&
              _pendingRoute!.group == state.selectedGroup &&
              _pendingRoute!.tag != state.activeInGroup &&
              state.nodeSet.contains(_pendingRoute!.tag)
          ? routes.name(_pendingRoute!.tag)
          : null,
      onSelect: _pendingRoute == null &&
              routes.canSwitch && routes.tags.isNotEmpty
          ? () => unawaited(_chooseDashboardNode(state))
          : null,
    );
  }

  Future<void> _selectLiveRoute(
    String tag, {
    String? groupAtOpen,
    bool fromPicker = false,
    bool suppressLegacyFeedback = false,
  }) async {
    final current = _controller.state;
    final outdated = (groupAtOpen != null &&
            current.selectedGroup != groupAtOpen) ||
        !current.nodeSet.contains(tag);
    if (!current.tunnelUp ||
        current.busy ||
        current.selectedGroup == null ||
        outdated ||
        _pendingRoute != null) {
      if (groupAtOpen != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(outdated
              ? getLocalText.s('Route selection changed. Open the list again.')
              : getLocalText.s('VPN is not running or is restarting. Try again.')),
          behavior: SnackBarBehavior.floating,
        ));
      }
      return;
    }
    final binding = fromPicker
        ? ThemeFeedbackBinding(owned: suppressLegacyFeedback)
        : ThemeFeedbackScope.recordAccepted(
            context,
            DashboardRoutes(current).isAutomatic(tag)
                ? ThemeFeedbackAction.nodeAutoSelect
                : ThemeFeedbackAction.nodeSelect,
            stock: ThemeFeedbackStockCues.selectionWithClick,
            legacyMaterialTap: true,
          );
    if (!binding.owned) HapticService.I.onSelection();
    setState(() => _pendingRoute = (group: current.selectedGroup!, tag: tag));
    try {
      await _controller.switchNode(tag);
    } finally {
      if (mounted) setState(() => _pendingRoute = null);
    }
  }

  Future<void> _chooseDashboardNode(HomeState state) async {
    ThemeFeedbackBinding? selectedFeedback;
    final chosen = await showExpressiveBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DashboardRoutePicker(
        listenable: _controller,
        stateOf: () => _controller.state,
        onLatency: () => _quickPing(_controller.state),
        isLatencyRunning: () => _controller.massPingRunning,
        onPickFeedback: (binding) => selectedFeedback = binding,
      ),
    );
    if (!mounted || chosen == null) return;
    await _selectLiveRoute(
      chosen,
      groupAtOpen: state.selectedGroup,
      fromPicker: true,
      suppressLegacyFeedback: selectedFeedback?.owned ?? false,
    );
  }

  void _openConnectionTools() {
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (toolsContext) => Scaffold(
        appBar: ExpressiveTopBar(title: Text(getLocalText.s('Connection tools'))),
        body: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([_controller, _subController, _filter]),
            builder: (context, _) {
              final state = _controller.state;
              final empty = _showEmptyGuide(state);
              final listVisible = HomeNodeList.showsNodeList(state, showEmptyGuide: empty);
              final tools = ConnectionTools(
                controller: _controller,
                state: state,
                busy: _subController.busy,
                onRebuild: _rebuildAndClearDirty,
                onRebuildReconnect: () => _rebuildAndConnect(reconnect: true),
                onRebuildConnect: () => _rebuildAndConnect(reconnect: false),
                onStart: _startWithAutoRefresh,
                onPing: state.tunnelUp &&
                        (!state.busy || _controller.massPingRunning) &&
                        !state.showingNetworks &&
                        state.nodes.isNotEmpty
                    ? () => _quickPing(state, useAdvancedFilters: true)
                    : null,
              );
              final header = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tools,
                  NodesHeader(
                    controller: _controller,
                    subController: _subController,
                    filter: _filter,
                    onSortLongPress: () => showSortOptionsMenu(context, _controller),
                  ),
                  const SizedBox(height: 8),
                ],
              );
              return Column(
                children: [
                  if (!listVisible) tools,
                  HomeNodeList(
                    controller: _controller,
                    subController: _subController,
                    autoUpdater: _autoUpdater,
                    filter: _filter,
                    presenter: _nodeList,
                    state: state,
                    showEmptyGuide: empty,
                    onRestoreFromBackup: () => restoreFromBackup(context),
                    onReceiveFromPhone: _isTelevision
                        ? () => unawaited(receiveFromPhone(context))
                        : null,
                    onTapToConnect: () => unawaited(_startWithAutoRefresh()),
                    rowKeyFor: _nodeRowKey,
                    onSelectServer: _scrollToNode,
                    onViewPool: _showPool,
                    onOpenConnectTap: _openOpenConnect,
                    scrollHeader: listVisible ? header : null,
                  ),
                  const ErrorsCounterRow(),
                ],
              );
            },
          ),
        ),
      ),
    )));
  }

  /// Keep the explicit connection action through the asynchronous rebuild.
  /// If a different session arrives during it, the rebuilt config stays
  /// saved but the obsolete connect/reconnect is not performed.
  Future<void> _rebuildAndConnect({required bool reconnect}) async {
    final intent = TunnelActionIntent(_controller, _controller.state);
    bool valid() => mounted &&
        (reconnect ? intent.canReconnect : intent.canConnect);
    try {
      if (!valid()) return;
      await _rebuildConfig();
      if (!mounted || _showDetourCycleSheetIfAny() || !valid()) return;
      if (reconnect) {
        await _controller.reconnect();
      } else {
        await _controller.start();
      }
    } finally {
      intent.dispose();
    }
  }

  /// §254 — если последняя генерация упала на detour-цикле, показывает
  /// bottom sheet со списком нод-виновников. true = показан (старт прервать).
  bool _showDetourCycleSheetIfAny() {
    final cycles =
        _subController.lastFatalIssues.whereType<DetourCycle>().toList();
    if (cycles.isEmpty) return false;
    unawaited(showDetourCycleSheet(context, cycles,
        onCulpritTap: _goToCulpritOwner));
    return true;
  }

  /// §255 — тап по ноде-виновнику в sheet: закрыть sheet и открыть экран
  /// владельца. Сама навигация (папка+подсветка / подписка / одиночный /
  /// Направление) — общий §258 `openTagOwner`. Владелец не найден (custom JSON) →
  /// открываем список Servers как fallback.
  void _goToCulpritOwner(String culpritTag) {
    Navigator.of(context).pop(); // закрыть sheet
    unawaited(openTagOwner(
      context,
      culpritTag,
      subController: _subController,
      homeController: _controller,
      onOwnerNotFound: () {
        if (!mounted) return;
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => SubscriptionsScreen(
            subController: _subController,
            homeController: _controller,
            autoUpdater: _autoUpdater,
          ),
        ));
      },
    ));
  }

  Future<void> _startWithAutoRefresh() async {
    final openedEpoch = _heroTunnelEpoch;
    bool stillCanStart() => mounted &&
        openedEpoch == _heroTunnelEpoch &&
        !_controller.state.busy &&
        (_controller.state.tunnel == TunnelStatus.disconnected ||
            _controller.state.tunnel == TunnelStatus.revoked ||
            _controller.state.tunnel == TunnelStatus.error);
    if (!stillCanStart()) return;
    // Если уже активен VPN другого приложения — наш старт молча отзовёт его
    // (onRevoke). Спросим подтверждение перед перебиванием чужого туннеля.
    // Только для ручного старта из UI; фоновые точки (tile/automation) не трогаем.
    // §528 — в proxy-режиме (без TUN) наш старт чужой туннель не трогает: там
    // `VpnService.prepare()` не зовётся (§192). Гейт и сам опрос native живут
    // в `confirmForeignVpnOverride` — один признак `hasTun` на оба гейта.
    if (!await confirmForeignVpnOverride(
      context: context,
      loadVpnMode: SettingsStorage.getVpnMode,
      isForeignVpnActive: _vpn.isForeignVpnActive,
    )) {
      return;
    }
    if (!stillCanStart()) return;
    // §107 гейт: pending-изменения или пересборка в полёте — сначала довести
    // конфиг на диске до актуального, потом стартовать. При ошибке сборки
    // (configDirty остаётся true) стартуем со старым конфигом — banner
    // продолжает гореть. Lock §037: generateConfig вернёт null silently,
    // стартуем с pinned-конфигом.
    final inFlight = _rebuildInFlight;
    if (inFlight != null) await inFlight;
    if (!stillCanStart()) return;
    // §565 / задача 570 — выбор члена ручной группы, сделанный вживую, лежит
    // в состоянии, а не в конфиге на диске: старт пересобирает и его.
    if (_subController.configDirty || _subController.groupDefaultsPending) {
      await _rebuildAndClearDirty();
    }
    if (!stillCanStart()) return;
    // §254 — detour-цикл в свежей пересборке → sheet + отмена старта (см.
    // _rebuildAndConnect).
    if (_showDetourCycleSheetIfAny()) return;
    // 797 — блокировка (§037) молча пропускает пересборку: сказать, что
    // стартует закреплённый конфиг, а не собранный из настроек.
    if (_subController.configDirty &&
        await SettingsStorage.getConfigLockedForDebug() &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            const ErrMsg(ErrKey.configLockedStartedWithoutRebuild).render()),
        duration: const Duration(seconds: 5),
      ));
    }
    // Обновление подписок теперь через AutoUpdater (см. services/subscription/
    // auto_updater.dart) — 4 триггера, общая логика. При Start никакого
    // синхронного HTTP-fetch'а не делаем: если подписки протухли, trigger 2
    // (VPN connected + 2 мин) подтянет их через туннель.
    // Фича 478 — реальный старт ядра идёт через страховку: отказ, назвавший
    // узел, выключает его и запускает тихий цикл checkConfig. Успешный старт
    // не платит ничего: перед обычным стартом проверок нет.
    if (!stillCanStart()) return;
    final result = await _runWithCoreRejectGuard();
    if (!mounted || !_startingFromHero) return;
    if (result != null &&
        (result.started ||
            (result.outcome == CoreRejectOutcome.stoppedByUser &&
                result.error.isEmpty))) {
      _heroAttemptError = null;
    }
    // Other failures are captured as typed UiMsg by the existing controller
    // listener, before its normal one-shot clearError.
  }

  /// Фича 478 — прогон страховки на одно нажатие Start. Дерево ветвлений —
  /// в `core_reject_guard.dart`; здесь только связка с экраном: вопрос
  /// человеку диалогом и плашка по итогу.
  ///
  /// Сам прогон живёт в `services/core_reject/core_reject_runner.dart` — его
  /// же зовёт `POST /action/start-vpn-headless?guard=true`, где экрана нет.
  /// Здесь остаётся ровно то, что без экрана невозможно: тихая пересборка со
  /// своими `mounted`-проверками и диалог предела кругов.
  Future<CoreRejectRun?> _runWithCoreRejectGuard() {
    return runCoreRejectGuard(
      home: _controller,
      sub: _subController,
      rebuildAndSave: _coreRejectRebuild,
      askPrompt: _coreRejectAsk,
    );
  }

  /// Пересборка круга — тихая: человек в это время смотрит на кнопку
  /// Start, а не на снэкбары о пересобранном конфиге.
  Future<String?> _coreRejectRebuild() async {
    final ok = await _rebuildConfig(silent: true);
    return ok ? _controller.state.configRaw : null;
  }

  Future<CoreRejectPrompt> _coreRejectAsk(int limit) async {
    if (!mounted) return CoreRejectPrompt.stop;
    // Вопрос виден и Debug API — владелец проверяет фичу без экрана.
    final viaApi = CoreRejectState.I.askPrompt(limit);
    final viaUi = showCoreRejectPrompt(context, limit);
    final answer = await Future.any([viaApi, viaUi]);
    CoreRejectState.I.answerPrompt(answer);
    return answer;
  }

  /// §107 single-flight: параллельные триггеры (возврат на home + гейт на
  /// Start) делят одну пересборку. Dirty-флаг сбрасывает только успешный
  /// generate+save внутри `_rebuildConfig`.
  ///
  /// §323 — `silent` действует только на пересборку, которую этот вызов
  /// реально запустил. Присоединиться к чужой (уже летящей) и переубедить её
  /// молчать нельзя — snackbar там уже запланирован её инициатором. Для
  /// авто-обновления это верно по смыслу: юзер в тот момент что-то нажимал,
  /// его пересборка и отчитывается.
  ///
  /// §667 Р5 — присоединившийся вызов после чужой пересборки проверяет
  /// `configDirty` ещё раз: правка, сделанная за время её полёта (Routing,
  /// vars, тумблер — любой источник), в тот конфиг не попала, а поколение
  /// dirty (§667, `SettingsStorage`) не даёт `generateConfig` погасить флаг.
  /// Тогда — своя пересборка, один раз: если к этому моменту уже летит
  /// следующая, присоединяемся к ней без дальнейших повторов.
  Future<void> _rebuildAndClearDirty({bool silent = false}) async {
    // 801 — флаг поднят только обновлением подписки или набора правил:
    // пересборка молчит (снек «Config rebuilt … restart VPN» был бы той же
    // просьбой перезапуска, что и убранная плашка). Сбой сборки виден
    // плашкой (`revealConfigDirty`).
    silent = silent ||
        (_subController.configDirty && !_subController.configDirtyVisible);
    final inFlight = _rebuildInFlight;
    if (inFlight != null) {
      await inFlight;
      if (!mounted || !_subController.configDirty) return;
      await (_rebuildInFlight ??= _runRebuild(silent: silent));
      return;
    }
    await (_rebuildInFlight = _runRebuild(silent: silent));
  }

  Future<void> _runRebuild({required bool silent}) async {
    try {
      // §338 — одно чтение флага на пересборку: и текст snackbar'а, и гейт
      // ниже должны судить по одному значению (иначе юзер прочтёт
      // «перезагружаю», а галку он снял между двумя чтениями).
      final autoReload = await SettingsStorage.getAutoReloadOnChange();
      if (!mounted) return;
      final ok = await _rebuildConfig(silent: silent, autoReload: autoReload);
      if (mounted) setState(() {});
      // §338/§667 — воронка путей пересборки (возврат на home §076,
      // retry-when-idle §107, реакция подписки §323, гейт на Start,
      // bootstrap) сообщает гейту, что конфиг сохранён. Решение «применять
      // ли к живому туннелю» — в `HomeController.applyIfAutoReload`, общее с
      // путями мимо воронки (§558, Направление с home). Галку гейт читает сам;
      // здесь она нужна только тексту снека.
      if (ok && autoReload) await _controller.applyIfAutoReload();
    } finally {
      _rebuildInFlight = null;
    }
  }

  /// §076/§107: callback зарегистрированный в `homeReturnObserver`.
  /// Срабатывает когда юзер вернулся на home (root route стал top). Если
  /// есть pending changes — пересобираем lazy (всегда автоматически;
  /// настройка `auto_rebuild` удалена в §107). Staged-кэш (§107) к этому
  /// моменту уже содержит мутации экрана — гонки с dispose-flush'ем нет.
  void _onReturnToHome() {
    if (!mounted) return;
    if (!_startupUiFinished && !_welcomeVisible) _scheduleStartupUi();
    if (!_subController.configDirty) return;
    if (_subController.busy) {
      // §107 (R3): сейчас не запустить (fetch/rebuild в полёте) — догнать,
      // когда controller освободится, не теряя триггер.
      _retryRebuildWhenIdle();
      return;
    }
    unawaited(_rebuildAndClearDirty());
  }

  /// §107 (R3): one-shot подписка — на первом `!busy` перепроверяем
  /// configDirty и догоняем pending rebuild.
  void _retryRebuildWhenIdle() {
    if (_idleRetryListener != null) return;
    void listener() {
      if (_subController.busy) return;
      _subController.removeListener(listener);
      _idleRetryListener = null;
      if (!mounted || !_subController.configDirty) return;
      unawaited(_rebuildAndClearDirty());
    }

    _idleRetryListener = listener;
    _subController.addListener(listener);
  }

  /// §323 — реакция на успешное авто-обновление подписки. Привязана в
  /// `initState` через `AutoUpdater.bindOnUpdateReaction`; зовётся один раз за
  /// проход апдейтера (не на каждую подписку).
  ///
  /// `reload=false` (режим `rebuild`, дефолт): пересобрать и записать. Туннель
  /// продолжает крутить старый конфиг, плашка «restart to apply» остаётся —
  /// применяет юзер.
  ///
  /// `reload=true` (режим `reload`): то же плюс in-place reload ядра. Гейт:
  /// reload'им ТОЛЬКО когда saved config реально разошёлся с running. Диff
  /// живёт в `saveParsedConfig` (§116) и после него виден как
  /// `configChangedNeedRestart`; провайдер, отдавший тот же список нод, даёт
  /// `changed=false` → флаг погашен → рвать туннель незачем.
  Future<void> _reactToSubscriptionUpdate({required bool reload}) async {
    if (!mounted) return;
    // Пересборка `silent`: юзер ничего не нажимал, snackbar был бы шумом.
    //
    // §331 (ревью) — чужую пересборку в полёте ждём, но своей НЕ пропускаем.
    // Чужая могла прочитать storage ДО того, как фетч записал новые ноды:
    // её generateConfig собрал старый состав и по завершении сбросил
    // configDirty — изменение подписки молча терялось, а reload ниже толкнул
    // бы ядру устаревший конфиг. Проверить это по configDirty после await
    // нельзя (сброс идёт ПОСЛЕ генерации — флаг уже чист), поэтому просто
    // пересобираем сами: если чужая всё же успела взять свежие ноды, наша
    // даст changed=false и обойдётся без побочных эффектов.
    final inFlight = _rebuildInFlight;
    if (inFlight != null) {
      await inFlight;
      if (!mounted) return;
    }
    await _rebuildAndClearDirty(silent: true);
    if (!mounted) return;
    // §338 — при включённой галке reload уже сделал гейт внутри
    // `_rebuildAndClearDirty` (и погасил флаг). Свой путь не нужен: гейт ниже
    // всё равно отсеял бы его, но зависеть от порядка гашения не хочется.
    if (!reload) return;
    // Туннель не поднят — reload'ить нечего, конфиг подхватится на Start.
    if (!_controller.state.tunnelUp) return;
    // Гейт «состав не изменился»: пересборка дала конфиг, идентичный
    // работающему. Ядро уже на нём — 3-секундный разрыв был бы ни за что.
    if (!_controller.state.configChangedNeedRestart) {
      AppLog.I.debug('§323: reload skipped — config identical to running');
      return;
    }
    // canReload внутри отсеет cooldown (3с) и не-connected состояние; сброс
    // `configChangedNeedRestart` при успехе тоже там (§323 fix).
    await _controller.reloadVpn();
  }

  /// Successful updates are events, not persistent blocks on the dashboard.
  void _announceAutoUpdate({required bool ruleSets, required bool reloaded}) {
    if (!mounted) return;
    if (reloaded) {
      showExpressiveSnack(
        context,
        ruleSets
            ? getLocalText.s('Rule sets updated, VPN reloaded')
            : getLocalText.s('Subscriptions updated, VPN reloaded'),
      );
      return;
    }
    final notice = SourceUpdateNotice.I;
    if (ruleSets) {
      notice.reportRuleSets();
    } else {
      notice.reportSubscriptions(_subController.entries
          .where((e) => e.enabled)
          .fold<int>(0, (n, e) => n + e.nodeCount));
    }
    showExpressiveSnack(context, sourceUpdateBannerText(notice));
  }

  /// Только пересборка конфига — без HTTP-fetch'а подписок. За fetch
  /// отвечает AutoUpdater (по 4 триггерам) и manual ⟳ на Servers.
  ///
  /// §107: `configDirty` сбрасывает успешная генерация (`generateConfig`,
  /// до записи на диск); если save не состоялся — восстанавливаем флаг,
  /// конфиг на диске остался старым.
  /// §323 — `silent`: пересборка не по нажатию юзера (авто-обновление
  /// подписки в фоне). Snackbar «Config rebuilt: N nodes» в этом случае —
  /// шум: юзер ничего не нажимал, а всплывашка раз в час раздражает не
  /// меньше плашки, из-за которой §323 и затевался.
  ///
  /// §338 — `autoReload`: галка «автоперезапуск при смене настроек» включена.
  /// Влияет только на ТЕКСТ snackbar'а: сам reload делает
  /// `HomeController.applyIfAutoReload` после нас. Читается вызывающим (одно
  /// чтение storage на пересборку), чтобы текст и гейт судили по одному
  /// значению.
  /// §419 — снек с причиной fatal-сборки. Detour-циклы не дублируем: их
  /// показывает sheet §254 (вызывающие проверяют `_showDetourCycleSheetIfAny`).
  void _showRebuildFailed() {
    if (_subController.lastFatalIssues.whereType<DetourCycle>().isNotEmpty) {
      return;
    }
    final err = _subController.lastError;
    if (err == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          getLocalText.s("Config rebuild failed: %s", err.render())),
      duration: const Duration(seconds: 6),
    ));
  }

  Future<bool> _rebuildConfig({
    bool silent = false,
    bool autoReload = false,
  }) async {
    final config = await _subController.generateConfig();
    if (config == null) {
      // 801 — сборка упала: тихий флаг от подписки становится видимым, плашка
      // здесь единственный сигнал (тихая пересборка снек не показывает).
      // Блокировка §037 тоже даёт null, но без ошибки — её не трогаем.
      if (_subController.lastError != null) SettingsStorage.revealConfigDirty();
      // §419 — fatal сборки виден с плашки. Раньше молчали: плашка
      // «Settings changed» оставалась, тап по ней ничего не показывал.
      if (mounted && !silent) _showRebuildFailed();
      return false;
    }
    if (!mounted) {
      _subController.configDirty = true;
      return false;
    }
    final ok = await _controller.saveParsedConfig(config,
        quiet: _subController.lastBuildQuiet);
    if (!ok) {
      _subController.configDirty = true;
      SettingsStorage.revealConfigDirty(); // 801 — сбой записи не тихий
      return false;
    }
    if (mounted && !silent) {
      final nodeCount = ParsedConfig.parse(config).nodeCount;
      // §338 — при включённой галке звать юзера перезапускать VPN нельзя: это
      // сделает `applyIfAutoReload` сразу после нас. Текст должен отчитаться о
      // применении, а не просить действия. `willAutoReload` — то же условие,
      // что в самом гейте (галка + туннель up + конфиг разошёлся с running +
      // `canReload`: §667 Д4 — в cooldown reload уйдёт лишь повтором через
      // ≤3 с, обещать «reloading» сейчас нечестно).
      //
      // §338 (device-скрин 02.08) — «restart VPN to apply» показываем ТОЛЬКО
      // при needRestart: до этого ветка (tunnelUp, !willAutoReload) звала
      // перезапускать и при changed=false — конфиг идентичен работающему,
      // применять нечего, текст врал. Ложь древняя (до §338 текст при живом
      // туннеле был безусловным), галка её лишь высветила.
      final needRestart = _controller.state.configChangedNeedRestart;
      final willAutoReload = autoReload &&
          _controller.state.tunnelUp &&
          needRestart &&
          _controller.canReload;
      // configChangedNeedRestart выставляется внутри saveParsedConfig,
      // Dashboard notices follow the existing controller flag.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !_controller.state.tunnelUp || !needRestart
                ? getLocalText.plural("Config rebuilt: %d nodes", nodeCount)
                : willAutoReload
                    ? getLocalText.plural(
                        "Config rebuilt: %d nodes — reloading VPN", nodeCount)
                    : getLocalText.plural(
                        "Config rebuilt: %d nodes — restart VPN to apply",
                        nodeCount),
          ),
        ),
      );
    }
    return true;
  }
}
