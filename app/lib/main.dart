import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/theme_profile.dart';
import 'models/home_design.dart';
import 'ui/theme/client_design.dart';
import 'services/theme_studio/portable_theme_codec.dart';
import 'services/theme_studio/theme_feedback_consent.dart';
import 'services/haptic_service.dart';
import 'ui/theme/theme_feedback_runtime.dart';
import 'ui/theme/theme_feedback_scope.dart';
import 'services/theme_studio/theme_profile_repository.dart';
import 'services/theme_studio/theme_workspace_selection_store.dart';
import 'ui/theme/theme_profile_resolver.dart';
import 'screens/home_screen.dart';
import 'services/app_log.dart';
import 'services/background_update/background_pass.dart';
import 'services/background_update/background_update_bridge.dart';
import 'widgets/app_theme_seed.dart';
import 'widgets/expressive/expressive_theme.dart';
import 'services/l10n/locale_controller.dart';
import 'services/assistant/assistant_gateway.dart';
import 'services/automation/automation_dispatcher.dart';
import 'services/automation/automation_sync.dart';
import 'services/clash_log_pump.dart';
import 'services/contract/registry.dart';
import 'services/parser/engine/section_loader.dart';
import 'services/parser/mappers/draft_sections.dart';
import 'services/crash_banner_state.dart';
import 'services/install_source.dart';
import 'services/oom_reports.dart';
import 'services/stderr_reader.dart';
import 'services/subscription/subscription_identity.dart';
import 'services/debug/bootstrap.dart' as debug_bootstrap;
import 'widgets/home_return_observer.dart';
import 'services/nudges/nudge_nav.dart' show kAiChatRouteName;
import 'services/settings_storage.dart';
import 'services/first_run_welcome.dart';
import 'services/taildrop_tags_sync.dart' show migrateLegacyTaildropPrefs;
import 'services/template_loader.dart';
import 'services/url_launcher.dart';
import 'services/usage_stats/usage_counters.dart';
import 'services/usage_stats/usage_events.dart';
import 'services/version_info.dart';
import 'services/snapshots/snapshot_service.dart';
import 'services/snapshots/snapshot_store.dart';
import 'services/workspaces/workspace_controller.dart';
import 'services/workspaces/workspace_store.dart';
import 'services/startup_timing.dart';
import 'services/wifi_history_listener.dart';
import 'ui/app_brand.dart';
import 'ui/theme/theme_backdrop.dart';
import 'widgets/mouse_drag_scroll_behavior.dart';
import 'widgets/dpad_text_field_exit.dart';

export 'models/home_design.dart';

/// 027F — точка входа прохода обновления без окна (будильник
/// `BackgroundUpdateJobService` поднимает движок без Activity).
@pragma('vm:entry-point')
Future<void> backgroundUpdateMain() => runBackgroundUpdatePass();

void main() async {
  // Задача 772 — строка времени холодного старта: отсчёт от первой строки.
  StartupTiming.I.start();
  WidgetsFlutterBinding.ensureInitialized();

  // §141 P1.9b — error boundary ставим ПЕРВЫМ делом, до init-await'ов. Раньше
  // он стоял после 4 await (VersionInfo/Identity/AppLog/...): брось любой из
  // них — краш до установки boundary, ошибка нигде не залогирована. Теперь
  // boundary активен с самого старта. AppLog.I пишет в in-memory ring и до
  // initPersistent, так что логирование здесь безопасно.
  //
  // Top-level error boundary (night T2-1). Любой uncaught Flutter-error
  // (build/layout/paint) и async error роутятся в AppLog как error-entry,
  // чтобы были видны на DebugScreen и в /logs endpoint'е. Red-screen
  // заменён на компактный fallback чтобы юзер видел описание, а не голый
  // stacktrace.
  final prevOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    AppLog.I.error(
      'Flutter error: ${details.exceptionAsString()}'
      '${details.context != null ? " @ ${details.context}" : ""}',
    );
    if (kDebugMode) prevOnError?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    // Статистика использования: необработанное исключение (1400).
    usageEvent(1400, split: true);
    AppLog.I.error('Uncaught async: $error');
    return true;
  };
  ErrorWidget.builder = (details) => _FallbackErrorWidget(details: details);

  // §141 P1.9b — init-await'ы обёрнуты: краш одного из них больше не валит
  // запуск целиком. Логируем и продолжаем best-effort — UI поднимется и
  // покажет диагностику (лучше частично-инициализированного app, чем чёрный
  // экран). Порядок сохранён (зависимости: Identity ← VersionInfo).
  var showWelcome = false;
  try {
    // 027F — до первого чтения хранилища: идущий проход обновления без окна
    // останавливается, окно ждёт его конца; его итог — плашкой.
    await BackgroundUpdateBridge.awaitIdle();
    await BackgroundUpdateBridge.restoreNotice();
    // VersionInfo загружает PackageInfo → sync доступ к версии для About /
    // UpdateChecker (см. §066). Раньше версия дублировалась hardcoded const'ом
    // в AboutScreen — поднимать вручную легко забыть (произошло на v1.8.0).
    await VersionInfo.I.init();
    // §460 — реестр контракта (схема тела узла + тексты кодов) из assets.
    // Своим try/catch: сбой загрузки не должен ронять старт — без реестра
    // санитайзер сборки просто пропускает записи, приложение работает как до
    // §460. До runApp, потому что первая же сборка конфига идёт с гардом.
    try {
      await ContractRegistry.I.load();
    } catch (e) {
      AppLog.I.warning('Contract registry not loaded: $e');
    }
    // §480 — ЧЕРНОВЫЕ секции-мапперы. Загружаются ПОСЛЕ реестра: секция
    // берётся из контракта, если она там исполняемая, и только иначе из
    // черновика. Своим try/catch по той же причине — сбой не роняет старт;
    // схема без секции идёт прежним рукописным маппером.
    try {
      await MapperSections.I.loadDrafts(files: kDraftFiles);
    } catch (e) {
      AppLog.I.warning('Draft mapper sections not loaded: $e');
    }
    // §390 — Канал установки (GitHub / Play / F-Droid). До runApp: от него
    // зависит адрес «где взять новую версию», а снек об апдейте показывается
    // на первом кадре. Резолв дешёвый — dart-define, иначе один native-вызов.
    await InstallSourceResolver.init();
    // §038 — подгружаем persistent warning+error entries предыдущей сессии
    // (из обоих файлов applog.txt + corelog.txt — §043) до runApp, чтобы
    // Debug-экран сразу видел pre-crash JVM-events. ДО recover ниже: его
    // warning запишет applog.txt одной текущей сессией, и записи сессии,
    // убитой посреди загрузки, пропали бы до чтения.
    await AppLog.I.initPersistent();
    // §417 — доводка загрузки workspace, убитой посреди копирования (журнал
    // `pending` в workspaces.json). ДО первого чтения SettingsStorage (в том
    // числе SubscriptionIdentity.init): `_load` кладёт сцену в кэш и там же
    // мигрирует форму хранения (§439), так что прочитанная раньше старая
    // сцена первым же сохранением легла бы поверх доведённого слота.
    // Без справочника — один exists(). Порядок держит
    // test/contract/startup_order_contract_test.dart.
    final workspaceRecovered = await WorkspaceStore.I.recover();
    // §447 — доведённая загрузка слота: конфиг от прежнего слота. Флаг явно,
    // mtime-признак первые же записи бутстрапа ниже выровняли бы.
    // Возврат снапшота, убитый посреди файлов, — тоже до чтения настроек.
    final snapshotDirty = await SnapshotStore.I.recover();
    if (workspaceRecovered || (snapshotDirty ?? false)) {
      SettingsStorage.markConfigDirty();
    }
    // Classify before the first normal settings read or write, after recovery.
    // The device-local pending marker survives interrupted bootstrap.
    showWelcome = await FirstRunWelcomeStore.prepare(
      recoveredExisting: workspaceRecovered || snapshotDirty != null,
    );
    // §118 — идентичность фетча подписок (UA override + HWID + device-meta).
    // После VersionInfo (UA дефолт зависит от версии) и recover (читает
    // SettingsStorage), до runApp — `_fetch` читает значения синхронно.
    await SubscriptionIdentity.init();
    // §189 — native_prefs: первый старт seed'ит JSON из native (bootstrap),
    // последующие — sync JSON⇒native (диск-истина перезаливает оперативку).
    // ДО UI (UI читает native-тумблеры из JSON-зеркала) и ДО возможного
    // авто-старта VPN. best-effort: ошибка не валит запуск (try выше).
    // §707 итер. 9 H — старые файлы prefs rc.3 удаляются без переноса
    // (контракт 1.1.159: умолчание новых полей — «включено»).
    await migrateLegacyTaildropPrefs();
    await SettingsStorage.bootstrapAndSyncNativePrefs();
    // §707 итер. 9 — тема из хранилища (перенос из SharedPreferences один
    // раз) ДО первого кадра.
    await themeNotifier.load();
    SettingsStorage.nativePrefsGeneration
        .addListener(() => unawaited(applyAllowRotationSetting()));
    // §279 — язык приложения: применить сохранённую настройку ДО runApp
    // (первый кадр локализован) и ДО seed-миграций ниже (seed-time метки
    // резолвятся через активную локаль — TemplateLoader.load() кладёт кэш
    // под effectiveTag). Observer ловит смену языка устройства при
    // setting=='system' (didChangeLocales). best-effort (try выше).
    await LocaleController.I.bootstrap(await SettingsStorage.getAppLanguage());
    WidgetsBinding.instance.addObserver(LocaleController.I);
    // §279 Phase 5 — intl date-symbols для ru (format_utils.formatTime и др.
    // используют DateFormat под Intl.defaultLocale). ДО первого кадра, чтобы
    // DateFormat('ru') не бросил до того, как flutter_localizations прогреет
    // локаль сам. best-effort (try выше).
    await initializeDateFormatting('ru');
    // §125 F0 — one-shot миграция enabled_groups[] → directions[] (seed состава
    // Направлений из template на первом запуске). Идемпотентна. ДО первого билда
    // конфига, чтобы билдер (после F1) читал directions[] как source-of-truth.
    // best-effort: ошибка не валит запуск (try выше).
    final directionsTemplate = await TemplateLoader.load();
    await SettingsStorage.migrateDirectionsIfNeeded(
      directionsTemplate.groupTemplates,
      // §327 — `@urltest_*` в шаблоне auto-Направления резолвятся по default_value.
      varDefaults: {
        for (final v in directionsTemplate.vars) v.name: v.defaultValue,
      },
    );
    // §644 — первый seed дефолтных пресетов шаблона (`default: true`), один
    // раз на установку, ДО первого билда: Connect без открытия Routing.
    await SettingsStorage.seedDefaultPresets(directionsTemplate);
    // §612 — one-shot: passive_check (§611) true/отсутствует → автовыбор
    // least_test становится failover. ПОСЛЕ seed Направлений (чистая
    // установка получает failover и у засеянных) и ДО первого билда.
    await SettingsStorage.migrateUrltestModeIfNeeded();
    // §143 §9 — one-shot: снятый тумблер interrupt-on-switch → галки
    // Направлений. ПОСЛЕ seed Направлений и ДО первого билда.
    await SettingsStorage.migrateInterruptOnSwitchIfNeeded();
    // §757 — one-shot: рукописные ссылки rule_set на прежние теги наборов
    // правил → теги контракта 1.1.182. ПОСЛЕ seed пресетов и ДО первого билда.
    await SettingsStorage.migrateRuleSetTagRefsIfNeeded(directionsTemplate);
    // 782 — one-shot: узлы автовыбора папок «все узлы» удаляются (решение
    // владельца 01.12.2026). ДО первого билда.
    await SettingsStorage.migrateFolderAllAutoNodesIfNeeded();
    // §229 — вызов one-shot ремапа preset_id (§228) убран: миграция удалена,
    // отработала у всех, кто обновлялся начиная с v2.10.0.
    // §043 — pump sing-box logs из Kotlin EventChannel "lxbox/coreLog" в
    // AppLog как DebugSource.core. Идемпотентно (повторный attach no-op).
    ClashLogPump.I.attach();
    // §051 Phase 3 — register handler для native `onWifiSeen` events.
    // Если `auto_record_wifi_history` ON в storage — sync'нёт state с
    // native observer'ом (start callback). Default OFF, no-op до toggle.
    unawaited(WifiHistoryListener.I.init());
    // §047 — register incoming automation-intent dispatcher (native
    // LxBoxIntentReceiver → этот handler → shared action-handlers). Пассивен
    // пока receiver disabled. Подгружаем emit-gates из storage (default OFF).
    registerAutomationBridge();
    // §750 — шлюз ассистента к Debug API (native `assistantCall`). Только
    // приём вызова: на старте ничего не считается.
    registerAssistantGatewayBridge();
    // 027F — будильник обновления при закрытом окне: ставится при уходе
    // окна в фон, просьбу будильника о проходе выполняет окно.
    BackgroundUpdateWindowObserver.I.attach();
    // §605 — вместе с гейтами выставляем receiver'ы по сохранённому тумблеру:
    // бэкап/набор прошлых версий могли развести их с системой.
    unawaited(syncAutomationFromStorage());
    // §316 — краш-репорты ядра. Ротация архива (ядро только докладывает
    // файлы и размер папки не ограничивает) + проверка «падало ли в прошлый
    // раз» для плашки на главном. Не блокируем старт: обе операции —
    // чтение/удаление файлов, к первому кадру отношения не имеют.
    unawaited(CrashReports.prune().then((removed) {
      if (removed > 0) AppLog.I.info('Pruned $removed old crash report(s)');
      return CrashBannerState.I.refresh();
    }));
    // §318 — OOM-снимки ядра. Ядро не ограничивает их ни числом, ни
    // размером (один снимок ~750 КБ), и на тест-устройстве папка доросла до
    // 427 МБ. Чистим на старте по той же причине, что и краши: в
    // Diagnostics пользователь может не заходить годами. Баннера тут нет —
    // OOM-снимок штатен и внимания не требует (§318 §3).
    unawaited(OomReports.prune().then((removed) {
      if (removed > 0) AppLog.I.info('Pruned $removed old OOM report(s)');
    }));
    // Первый read `appStartedAt` фиксирует момент старта для /device и /ping.
    // ignore: unused_local_variable
    final _ = debug_bootstrap.appStartedAt;
  } catch (e, st) {
    showWelcome = false;
    AppLog.I.error('Startup init failed (continuing best-effort): $e\n$st');
  }

  // §220 — ориентация: default портрет (как всегда было), toggle «Allow
  // rotation» в App Settings → General снимает фиксацию. Планшетный фидбэк.
  await applyAllowRotationSetting();
  // §541 — тумблер двух колонок списка узлов: поднять в notifier до первого
  // кадра, чтобы главный экран не мигал раскладкой по умолчанию.
  try {
    await SettingsStorage.getNodeListTwoColumns();
  } catch (_) {
    // Storage недоступен — остаётся дефолт (true).
  }
  // §748 — сцену пересоздаёт импорт бэкапа: экраны поверх корня держат
  // контроллеры прежнего HomeScreen (устаревший список, правки молча не
  // пишутся), поэтому закрываются до пересоздания.
  WorkspaceController.I.onExternalRemount =
      () => _rootNavigatorKey.currentState?.popUntil((r) => r.isFirst);
  // Возврат снапшота: по той же причине, но чат остаётся — он контроллеров
  // главного экрана не держит, а откатывает изменения именно он.
  WorkspaceController.I.onSceneRestored = () => _rootNavigatorKey.currentState
      ?.popUntil((r) => r.isFirst || r.settings.name == kAiChatRouteName);
  // Статистика использования — начало суточного счёта (пишется один раз,
  // без ожидания: старт не задерживает).
  unawaited(() async {
    try {
      await (await UsageCounterFiles.locate())?.ensureSince(DateTime.now());
    } catch (_) {}
  }());
  StartupTiming.I.mark('runApp');
  runApp(LxBoxApp(showWelcome: showWelcome));
  unawaited(SnapshotService.I.finishPending().catchError((Object e) {
    AppLog.I.error('snapshot: unfinished restore: $e');
  }));
}

/// §220 — применяет сохранённый `allow_rotation`-флаг к preferred
/// orientations. OFF (default) — жёсткий portraitUp, прежнее поведение.
/// ON — пустой список = «нет предпочтений»: ориентацию решает система по
/// своему auto-rotate (уважает системный rotation-lock). Вызывается на
/// старте (до runApp) и из App Settings при переключении toggle'а —
/// применяется мгновенно, рестарт не нужен.
///
/// §679 — на TV фиксации нет никогда, флаг не читается и не пишется. Признак
/// TV ждём до `setPreferredOrientations`: на старте вызов идёт до runApp,
/// поэтому портретной колонки на TV не бывает и на первом кадре.
Future<void> applyAllowRotationSetting() async {
  final tv = await UrlLauncher.isTelevision();
  var allow = false;
  if (!tv) {
    try {
      allow = await SettingsStorage.getAllowRotation();
    } catch (_) {
      // Storage недоступен — безопасный дефолт (портрет).
    }
  }
  await SystemChrome.setPreferredOrientations(
    preferredOrientationsFor(allowRotation: allow, isTelevision: tv),
  );
}

/// §220/§679 — список предпочтений ориентации: пустой (решает система) на TV
/// и при включённом «Allow rotation», иначе portraitUp.
@visibleForTesting
List<DeviceOrientation> preferredOrientationsFor({
  required bool allowRotation,
  required bool isTelevision,
}) =>
    isTelevision || allowRotation
        ? const <DeviceOrientation>[]
        : const [DeviceOrientation.portraitUp];

/// Fallback-widget для UI-ошибок (replace Flutter's red screen).
/// Показывает краткое описание + подсказку открыть Debug → Logs.
class _FallbackErrorWidget extends StatelessWidget {
  final FlutterErrorDetails details;
  const _FallbackErrorWidget({required this.details});

  @override
  Widget build(BuildContext context) {
    // В release сборке showDialog недоступен из ErrorWidget.builder
    // (context может быть без Material ancestor). Рендерим minimal UI.
    return Container(
      color: const Color(0xFF2A1515),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Colors.white70, size: 40),
          const SizedBox(height: 12),
          // getLocalText (не Localizations.of): ErrorWidget.builder может
          // рендерить без Localizations-ancestor'а (краш до/вне MaterialApp).
          Text(
            getLocalText.s("Something went wrong in this section.\nCheck Debug → Logs."),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 14),
          ),
          if (kDebugMode) ...[
            const SizedBox(height: 12),
            Text(
              details.exceptionAsString(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

typedef _ThemePreferences = ({
  ThemeMode mode,
  bool amoled,
  bool dynamicColor,
  AccentPreset preset,
  HomeDesign homeDesign,
});

typedef _ThemeSceneScope = ({
  ThemeWorkspaceGeneration generation,
  int manifestEpoch,
});

enum ThemeProfileSelectionIssue {
  none,
  corruptPointer,
  unavailableRevision,
  incompatibleProfile,
  workspaceUnavailable,
}

final class ThemeArchiveResult {
  const ThemeArchiveResult({
    required this.clearedSelection,
    required this.archived,
    this.failure,
  });
  final bool clearedSelection;
  final bool archived;
  final ThemeStorageFailure? failure;
}

/// A single immutable scene appearance payload. A pointer may be present
/// but unresolved; in that case the legacy preferences remain effective and
/// the UI exposes a diagnostic instead of silently rewriting the pointer.
final class _ThemeProfileState {
  const _ThemeProfileState({
    this.selectedRef,
    this.profile,
    this.light,
    this.dark,
    this.amoled,
    this.lightImage,
    this.darkImage,
    this.issue = ThemeProfileSelectionIssue.none,
  });
  final ThemeProfileRef? selectedRef;
  final ThemeProfile? profile;
  final ResolvedThemeAppearance? light;
  final ResolvedThemeAppearance? dark;
  final ResolvedThemeAppearance? amoled;
  final MemoryImage? lightImage;
  final MemoryImage? darkImage;
  final ThemeProfileSelectionIssue issue;

  bool get applied => light != null && dark != null && amoled != null;

  @override
  bool operator ==(Object other) =>
      other is _ThemeProfileState &&
      selectedRef == other.selectedRef &&
      profile == other.profile &&
      light == other.light &&
      dark == other.dark &&
      amoled == other.amoled &&
      issue == other.issue;

  @override
  int get hashCode =>
      Object.hash(selectedRef, profile, light, dark, amoled, issue);
}

/// Global theme notifier — allows changing theme from anywhere.
/// Appearance preferences are scoped to the current workspace. Settings taps
/// publish immediately; onboarding publishes only after its single save.
class ThemeNotifier extends ChangeNotifier with WidgetsBindingObserver {
  ThemeNotifier({
    Future<ThemeProfileRepository> Function()? profileRepository,
    ThemeWorkspaceSelectionStore? selectionStore,
    Future<ThemeFeedbackConsentStore> Function()? feedbackConsent,
  }) : _repositoryFactory = profileRepository ?? _privateThemeRepository,
       _feedbackFactory = feedbackConsent ?? _privateFeedbackConsent,
       _selectionStore =
           selectionStore ??
           ThemeWorkspaceSelectionStore(
             documents: getApplicationDocumentsDirectory,
             generation: _sceneGeneration,
           );

  final Future<ThemeProfileRepository> Function() _repositoryFactory;
  final Future<ThemeFeedbackConsentStore> Function() _feedbackFactory;
  final ThemeWorkspaceSelectionStore _selectionStore;
  ThemeFeedbackLocalState _feedbackState = ThemeFeedbackLocalState.defaults;
  ThemeFeedbackLocalState _storedFeedback = ThemeFeedbackLocalState.defaults;
  ThemeWorkspaceLease? _publishedFeedbackLease;
  ThemeWorkspaceLease? _storedFeedbackLease;
  int _feedbackMutations = 0;

  /// Synchronous, fail-closed projection consumed by feedback delivery and
  /// Studio. No proposal media reaches the dispatcher without exact consent.
  ThemeFeedbackLocalState get feedbackState {
    final lease = _publishedFeedbackLease;
    if (_disposed ||
        _feedbackMutations != 0 ||
        lease == null ||
        !_publishedInLiveScene ||
        !_selectionStore.isCurrent(lease)) {
      return _feedbackState.withoutApproval();
    }
    return _feedbackState;
  }

  static Future<ThemeFeedbackConsentStore> _privateFeedbackConsent() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(
      Platform.isAndroid
          ? '${support.parent.path}/no_backup/monetbox_feedback_local'
          : '${support.path}/monetbox_feedback_local',
    );
    return ThemeFeedbackConsentStore(directory);
  }

  Future<ThemeProfileRepository>? _repository;
  _ThemeProfileState _profileState = const _ThemeProfileState();
  _ThemeProfileState _storedProfileState = const _ThemeProfileState();
  int _reloadRequest = 0;
  _ThemeSceneScope? _storedScope;
  _ThemeSceneScope? _publishedScope;
  _ThemeSceneScope? _initialOptimisticScope;

  static _ThemeSceneScope _sceneScope() => (
    generation: _sceneGeneration(),
    manifestEpoch: WorkspaceStore.I.manifestEpoch,
  );

  // Save as / rename retain the exact same scene. Only actual native or
  // controller generation changes invalidate a previously painted profile.
  bool get _publishedInLiveScene {
    final previous = _publishedScope?.generation;
    final now = _sceneGeneration();
    return previous?.nativePrefs == now.nativePrefs &&
        previous?.workspace == now.workspace;
  }

  static ThemeWorkspaceGeneration _sceneGeneration() => (
    nativePrefs: SettingsStorage.nativePrefsGeneration.value,
    workspace: WorkspaceController.I.generation,
    unavailable:
        WorkspaceController.I.busy ||
        WorkspaceController.I.switching ||
        WorkspaceController.I.restoring,
  );

  static Future<ThemeProfileRepository> _privateThemeRepository() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(
      Platform.isAndroid
          ? '${support.parent.path}/no_backup/monetbox_theme_studio'
          : '${support.path}/monetbox_theme_studio',
    );
    return ThemeProfileRepository(
      directory,
      validator: PortableThemeCodec.decode,
    );
  }

  Future<ThemeProfileRepository> get themeProfileRepository {
    final existing = _repository;
    if (existing != null) return existing;
    late final Future<ThemeProfileRepository> opening;
    opening = Future.sync(_repositoryFactory).then(
      (value) => value,
      onError: (Object _, StackTrace _) {
        if (identical(_repository, opening)) _repository = null;
        throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
      },
    );
    _repository = opening;
    return opening;
  }

  ThemeProfileRef? get selectedProfileRef =>
      _publishedInLiveScene ? _profileState.selectedRef : null;
  ThemeProfileRef? get activeProfileRef =>
      _publishedInLiveScene && _profileState.applied
      ? _profileState.selectedRef
      : null;
  ThemeProfile? get activeProfile =>
      _publishedInLiveScene && _profileState.applied
      ? _profileState.profile
      : null;
  ThemeProfileSelectionIssue get profileSelectionIssue => _publishedInLiveScene
      ? _profileState.issue
      : ThemeProfileSelectionIssue.workspaceUnavailable;

  ResolvedThemeAppearance? resolvedProfileFor(
    Brightness brightness, {
    bool amoled = false,
  }) {
    if (!_publishedInLiveScene) return null;
    return brightness == Brightness.light
        ? _profileState.light
        : amoled
        ? _profileState.amoled
        : _profileState.dark;
  }

  /// Product appearance uses only the existing brightness and palette
  /// preferences. Stored Studio revisions remain private and intact, but
  /// never participate in the live application's material.
  ThemeData standardThemeFor(Brightness brightness, {bool amoled = false}) {
    final theme = expressiveTheme(
      brightness: brightness,
      seed: seed,
      palettes: palettes,
      amoled: amoled,
    );
    return theme.copyWith(extensions: [
      ...theme.extensions.values,
      ClientDesign(homeDesign),
    ]);
  }

  /// Retained profile renderer for compatibility and internal Studio tests.
  /// The product shell must use [standardThemeFor] instead.
  ThemeData themeFor(Brightness brightness, {bool amoled = false}) =>
      expressiveTheme(
        brightness: brightness,
        seed: seed,
        palettes: palettes,
        amoled: amoled,
        resolved: resolvedProfileFor(brightness, amoled: amoled),
      );

  /// Only already-validated canonical bytes reach the app backdrop.
  MemoryImage? profileBackdropFor(
    Brightness brightness, {
    bool amoled = false,
  }) {
    if (!_publishedInLiveScene) return null;
    return brightness == Brightness.light
        ? _profileState.lightImage
        : amoled
        ? null
        : _profileState.darkImage;
  }

  ThemeProfile createStudioDraft(String name) {
    final current = activeProfile;
    if (current != null) return current.copyWith(name: name);
    final fallback =
        appThemeSeed(
          dynamicColor: false,
          systemAccent: null,
          preset: accentPreset,
        ).toARGB32() &
        0xffffff;
    final base = ThemeVariant(
      source: dynamicColor ? ThemeColorSource.device : ThemeColorSource.seed,
      seed: fallback,
    );
    return ThemeProfile(
      name: name,
      appearance: ThemeAppearance.legacy,
      light: base,
      dark: base,
    );
  }

  /// Editor previews never publish state or consult the network. Device colors
  /// are a cached snapshot independent of the legacy accent-source selection.
  ResolvedThemeAppearance resolveStudioPreview(
    ThemeProfile profile,
    Brightness brightness, {
    bool amoled = false,
  }) => resolveThemeProfile(
    profile,
    brightness: brightness,
    amoled: amoled,
    devicePalettes: _palettes,
    deviceAccent: _systemAccent,
  );

  _ThemeProfileState _resolveProfile(
    ThemeProfileRef ref,
    ThemeProfile profile, {
    _ThemeProfileState? reuse,
  }) {
    try {
      // Validate *all* effective variants before a profile can be applied.
      // An invalid currently invisible mode must not become a future hazard.
      final light = resolveStudioPreview(profile, Brightness.light);
      final dark = resolveStudioPreview(profile, Brightness.dark);
      final black = resolveStudioPreview(
        profile,
        Brightness.dark,
        amoled: true,
      );
      MemoryImage? image(ThemeBackground? descriptor) {
        if (descriptor == null) return null;
        if (reuse?.profile?.light.background?.sha256 == descriptor.sha256) {
          final previous = reuse?.lightImage;
          if (previous != null) return previous;
        }
        if (reuse?.profile?.dark.background?.sha256 == descriptor.sha256) {
          final previous = reuse?.darkImage;
          if (previous != null) return previous;
        }
        return MemoryImage(base64Decode(descriptor.data));
      }

      final lightImage = image(light.background);
      final darkImage =
          dark.background != null &&
              dark.background?.sha256 == light.background?.sha256
          ? lightImage
          : image(dark.background);
      return _ThemeProfileState(
        selectedRef: ref,
        profile: profile,
        light: light,
        dark: dark,
        amoled: black,
        lightImage: lightImage,
        darkImage: darkImage,
      );
    } catch (_) {
      return _ThemeProfileState(
        selectedRef: ref,
        profile: profile,
        issue: ThemeProfileSelectionIssue.incompatibleProfile,
      );
    }
  }

  Future<_ThemeProfileState> _readProfileState(
    ThemeWorkspaceLease lease,
  ) async {
    final selection = lease.selection;
    if (selection.kind == ThemeWorkspaceSelectionKind.corrupt) {
      return const _ThemeProfileState(
        issue: ThemeProfileSelectionIssue.corruptPointer,
      );
    }
    final ref = selection.ref;
    if (ref == null) return const _ThemeProfileState();
    try {
      final revision = await (await themeProfileRepository).prepareRestore(ref);
      return _resolveProfile(ref, revision.profile, reuse: _storedProfileState);
    } catch (_) {
      return _ThemeProfileState(
        selectedRef: ref,
        issue: ThemeProfileSelectionIssue.unavailableRevision,
      );
    }
  }

  Future<ThemeWorkspaceLease> captureStudioLease() async {
    try {
      if (_disposed) throw _staleStudio;
      return await _selectionStore.captureLease();
    } on ThemeStorageException {
      rethrow;
    } catch (_) {
      throw const ThemeStorageException(ThemeStorageFailure.staleWorkspace);
    }
  }

  /// True only while this editor/library lease belongs to the live scene.
  /// The captured pointer itself is compared separately under the CAS lock.
  bool isStudioLeaseCurrent(ThemeWorkspaceLease lease) =>
      !_disposed && _selectionStore.isCurrent(lease);

  ThemeStorageException get _staleStudio =>
      const ThemeStorageException(ThemeStorageFailure.staleWorkspace);

  Future<T> _enqueueStudio<T>(
    ThemeWorkspaceLease lease,
    Future<T> Function(bool Function() isLatest) action,
  ) {
    late final Future<void> tail;
    final result = _appearanceWrites.then((_) async {
      bool isLatest() => identical(_appearanceWrites, tail);
      try {
        if (_disposed || !_selectionStore.isCurrent(lease)) throw _staleStudio;
        return await action(isLatest);
      } on ThemeStorageException catch (error) {
        final scope = _sceneScope();
        if (error.failure == ThemeStorageFailure.commitUncertain ||
            error.failure == ThemeStorageFailure.selectionChanged) {
          // A rename may have committed. Reconcile the complete disk snapshot
          // *inside this queue operation* so a newer legacy tap cannot use
          // the old profile after a committed-but-uncertain selection.
          try {
            final reconciled = await _readStoredScene(scope);
            if (!reconciled) unawaited(_reload());
          } catch (_) {
            unawaited(_reload());
          }
        } else if (error.failure == ThemeStorageFailure.staleWorkspace) {
          unawaited(_reload());
        }
        if (isLatest() && !_disposed && _storedScope == _sceneScope()) {
          _publish(_storedPreferences, profile: _storedProfileState);
        }
        rethrow;
      } catch (_) {
        if (isLatest() && !_disposed && _storedScope == _sceneScope()) {
          _publish(_storedPreferences, profile: _storedProfileState);
        }
        throw const ThemeStorageException(ThemeStorageFailure.writeFailed);
      }
    });
    tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _appearanceWrites = tail;
    return result;
  }

  Future<T> _feedbackMutation<T>(Future<T> Function() action) async {
    final wasApproved = feedbackState.approved;
    _feedbackMutations++;
    if (wasApproved && !_disposed) notifyListeners();
    try {
      return await action();
    } catch (_) {
      // Do not continue delivering from an uncertain or rejected operation.
      // A later validated reload can reconcile a durable exact selection.
      _feedbackState = _feedbackState.withoutApproval();
      _storedFeedback = _storedFeedback.withoutApproval();
      rethrow;
    } finally {
      _feedbackMutations--;
      if (_feedbackMutations == 0 && !_disposed) notifyListeners();
    }
  }

  Future<ThemeFeedbackLocalState> _readFeedback(
    ThemeWorkspaceLease lease,
    _ThemeProfileState profile,
  ) async {
    try {
      final storage = await _feedbackFactory();
      final proposal =
          profile.applied && profile.selectedRef == lease.selection.ref
          ? profile.profile?.feedback
          : null;
      return await _selectionStore.withFeedbackAccess(
        lease,
        (binding, _) => storage.read(binding, proposal),
      );
    } catch (_) {
      return ThemeFeedbackLocalState.unavailable;
    }
  }

  Future<void> _refreshFeedbackAfterChange(_ThemeProfileState profile) async {
    final lease = await _selectionStore.captureLease();
    if (lease.selection.ref != profile.selectedRef && profile.applied) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    final read = await _readFeedback(lease, profile);
    if (!_selectionStore.isCurrent(lease)) throw _staleStudio;
    _storedFeedback = read;
    _storedFeedbackLease = lease;
  }

  Future<void> enableStudioFeedback(
    ThemeWorkspaceLease lease,
    ThemeProfileRef expectedRef,
    String expectedFeedbackDigest,
  ) => _feedbackMutation(
    () => _enqueueStudio(lease, (isLatest) async {
      if (lease.selection.ref != expectedRef ||
          _storedProfileState.selectedRef != expectedRef ||
          _storedScope != _sceneScope() ||
          !_storedProfileState.applied) {
        throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
      }
      final verified = await (await themeProfileRepository).prepareRestore(
        expectedRef,
      );
      final proposal = verified.profile.feedback;
      if (proposal.isEmpty ||
          themeFeedbackDigest(proposal) != expectedFeedbackDigest) {
        throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
      }
      // Resolve all modes again: an unavailable/corrupt appearance cannot
      // authorize a cue merely because its old ref matches the review UI.
      if (!_resolveProfile(
        expectedRef,
        verified.profile,
        reuse: _storedProfileState,
      ).applied) {
        throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
      }
      final storage = await _feedbackFactory();
      await _selectionStore.withFeedbackAccess(
        lease,
        (binding, guard) => storage.enable(binding!, proposal, guard),
        activation: ThemeFeedbackActivation.renew,
        verified: verified,
      );
      await _refreshFeedbackAfterChange(_storedProfileState);
      if (!_storedFeedback.approved) {
        throw const ThemeStorageException(ThemeStorageFailure.commitUncertain);
      }
      if (isLatest()) {
        _publish(_storedPreferences, profile: _storedProfileState);
      }
    }),
  );

  Future<void> disableStudioFeedback(ThemeWorkspaceLease lease) =>
      _feedbackMutation(
        () => _enqueueStudio(lease, (isLatest) async {
          final storage = await _feedbackFactory();
          // Strip activation *before* touching consent storage. Any stale grant
          // on disk remains permanently ineffective after this pointer commit.
          await _selectionStore.withFeedbackAccess(
            lease,
            (_, guard) => storage.disable(guard),
            activation: ThemeFeedbackActivation.clear,
          );
          await _refreshFeedbackAfterChange(_storedProfileState);
          if (isLatest()) {
            _publish(_storedPreferences, profile: _storedProfileState);
          }
        }),
      );

  Future<void> setStudioFeedbackMasters(
    ThemeWorkspaceLease lease, {
    bool? soundEnabled,
    bool? hapticEnabled,
  }) => _feedbackMutation(
    () => _enqueueStudio(lease, (isLatest) async {
      final current = await _readProfileState(lease);
      final proposal = current.applied ? current.profile?.feedback : null;
      final storage = await _feedbackFactory();
      await _selectionStore.withFeedbackAccess(
        lease,
        (binding, guard) => storage.setMasters(
          binding,
          proposal,
          guard,
          soundEnabled: soundEnabled,
          hapticEnabled: hapticEnabled,
        ),
      );
      await _refreshFeedbackAfterChange(current);
      if ((soundEnabled != null &&
              _storedFeedback.soundEnabled != soundEnabled) ||
          (hapticEnabled != null &&
              _storedFeedback.hapticEnabled != hapticEnabled)) {
        throw const ThemeStorageException(ThemeStorageFailure.commitUncertain);
      }
      if (isLatest()) {
        _publish(_storedPreferences, profile: _storedProfileState);
      }
    }),
  );

  Future<ThemeWorkspaceCommit> applyProfile(
    ThemeProfileRef ref,
    ThemeWorkspaceLease lease,
    ThemeProfileRef? expectedActiveRef,
  ) => _feedbackMutation(
    () => _enqueueStudio(lease, (isLatest) async {
      Future<ThemeWorkspaceCommit> commit(
        VerifiedThemeRevision revision,
      ) async {
        if (!isStudioLeaseCurrent(lease)) throw _staleStudio;
        final next = _resolveProfile(
          ref,
          revision.profile,
          reuse: _storedProfileState,
        );
        if (!next.applied) {
          throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
        }
        return _commitProfileSelection(
          lease,
          expectedActiveRef,
          revision,
          next,
          isLatest,
        );
      }

      final repository = await themeProfileRepository;
      // Keeping the exact current pointer is not a new library selection.
      // A dormant workspace may legitimately have restored a historical ref.
      if (expectedActiveRef == ref && lease.selection.ref == ref) {
        return commit(await repository.prepareRestore(ref));
      }
      return repository.withVisibleRevision(ref, commit);
    }),
  );

  Future<ThemeWorkspaceCommit> clearProfile(
    ThemeWorkspaceLease lease,
    ThemeProfileRef? expectedActiveRef,
  ) => _feedbackMutation(
    () => _enqueueStudio(
      lease,
      (isLatest) => _commitProfileSelection(
        lease,
        expectedActiveRef,
        null,
        const _ThemeProfileState(),
        isLatest,
      ),
    ),
  );

  Future<ThemeWorkspaceCommit> _commitProfileSelection(
    ThemeWorkspaceLease lease,
    ThemeProfileRef? expectedActiveRef,
    VerifiedThemeRevision? verified,
    _ThemeProfileState next,
    bool Function() isLatest,
  ) async {
    final preferences = await _readPreferences();
    if (_disposed || !_selectionStore.isCurrent(lease)) throw _staleStudio;
    final result = await _selectionStore.compareAndSet(
      lease,
      expectedActiveRef,
      verified,
    );
    if (result == ThemeWorkspaceCommit.committedWorkspaceChanged ||
        !_selectionStore.isCurrent(lease)) {
      unawaited(_reload());
      return result == ThemeWorkspaceCommit.unchanged
          ? ThemeWorkspaceCommit.unchanged
          : ThemeWorkspaceCommit.committedWorkspaceChanged;
    }
    // Update the durable full snapshot even with a later appearance write
    // queued. The final operation publishes both halves together.
    // Device palettes may refresh while the pointer write is in flight.
    // Resolve against the latest known colors before publishing, retaining
    // the already validated bytes and safe fallback on composition failure.
    try {
      await _refreshFeedbackAfterChange(next);
    } catch (_) {
      _storedFeedback = _storedFeedback.withoutApproval();
      _storedFeedbackLease = null;
    }
    if (!_selectionStore.isCurrent(lease)) {
      unawaited(_reload());
      return result == ThemeWorkspaceCommit.unchanged
          ? ThemeWorkspaceCommit.unchanged
          : ThemeWorkspaceCommit.committedWorkspaceChanged;
    }
    final resolved = next.profile != null && next.selectedRef != null
        ? _resolveProfile(next.selectedRef!, next.profile!, reuse: next)
        : next;
    _storedPreferences = preferences;
    _storedProfileState = resolved;
    _storedScope = _sceneScope();
    if (isLatest()) _publish(preferences, profile: resolved);
    return result;
  }

  Future<ThemeArchiveResult> archiveProfile(
    ThemeProfileRef revision,
    ThemeWorkspaceLease lease,
    ThemeProfileRef? expectedActiveRef,
  ) => _feedbackMutation(
    () => _enqueueStudio(lease, (isLatest) async {
      final current = await _selectionStore.captureLease();
      if (!_selectionStore.isCurrent(lease)) throw _staleStudio;
      if (lease.selection.ref != expectedActiveRef ||
          !current.selection.sameSelection(lease.selection)) {
        throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
      }
      final repository = await themeProfileRepository;
      // Reject already stale/archived revisions before clearing the active
      // pointer. A concurrent later edit still gets a truthful partial result.
      await repository.checkCurrentRevision(revision);
      if (_disposed || !_selectionStore.isCurrent(lease)) throw _staleStudio;
      var cleared = false;
      if (expectedActiveRef?.profileId == revision.profileId) {
        final result = await _commitProfileSelection(
          lease,
          expectedActiveRef,
          null,
          const _ThemeProfileState(),
          isLatest,
        );
        cleared = result != ThemeWorkspaceCommit.unchanged;
        if (result == ThemeWorkspaceCommit.committedWorkspaceChanged) {
          return const ThemeArchiveResult(
            clearedSelection: true,
            archived: false,
            failure: ThemeStorageFailure.staleWorkspace,
          );
        }
      }
      try {
        await repository.archive(revision);
        return ThemeArchiveResult(clearedSelection: cleared, archived: true);
      } on ThemeStorageException catch (error) {
        if (!cleared) rethrow;
        return ThemeArchiveResult(
          clearedSelection: true,
          archived: false,
          failure: error.failure,
        );
      }
    }),
  );

  _ThemePreferences _preferences = (
    mode: ThemeMode.system,
    amoled: false,
    dynamicColor: false,
    preset: AccentPreset.copper,
    homeDesign: HomeDesign.standard,
  );

  _ThemePreferences _storedPreferences = (
    mode: ThemeMode.system,
    amoled: false,
    dynamicColor: false,
    preset: AccentPreset.copper,
    homeDesign: HomeDesign.standard,
  );

  ThemeMode get mode => _preferences.mode;
  bool get amoled => _preferences.amoled;
  bool get dynamicColor => _preferences.dynamicColor;
  AccentPreset get accentPreset => _preferences.preset;
  HomeDesign get homeDesign => _preferences.homeDesign;
  bool get signalHome => homeDesign == HomeDesign.signal;

  bool _hooked = false;
  bool _disposed = false;
  int _accentRequest = 0;
  Color? _systemAccent;
  AndroidTonalPalettes? _palettes;
  Future<void> _appearanceWrites = Future<void>.value();

  ExpressiveAppearance get appearanceMode => switch (mode) {
    ThemeMode.system => ExpressiveAppearance.system,
    ThemeMode.light => ExpressiveAppearance.light,
    ThemeMode.dark =>
      amoled ? ExpressiveAppearance.amoled : ExpressiveAppearance.dark,
  };

  AndroidTonalPalettes? get palettes => dynamicColor ? _palettes : null;

  /// A saved wallpaper preference is independent of platform availability.
  bool get dynamicColorAvailable => _systemAccent != null || _palettes != null;

  Color get seed => appThemeSeed(
    dynamicColor: dynamicColor,
    systemAccent: _systemAccent,
    preset: accentPreset,
  );

  static const _legacyKey = 'app_theme_mode';

  static ThemeMode _fromWire(String v) => switch (v) {
    AppThemeModeSetting.light => ThemeMode.light,
    AppThemeModeSetting.dark => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static String _toWire(ThemeMode mode) => switch (mode) {
    ThemeMode.light => AppThemeModeSetting.light,
    ThemeMode.dark => AppThemeModeSetting.dark,
    ThemeMode.system => AppThemeModeSetting.system,
  };

  static ThemeMode _modeForAppearance(ExpressiveAppearance appearance) =>
      switch (appearance) {
        ExpressiveAppearance.system => ThemeMode.system,
        ExpressiveAppearance.light => ThemeMode.light,
        ExpressiveAppearance.dark ||
        ExpressiveAppearance.amoled => ThemeMode.dark,
      };

  Future<_ThemePreferences> _readPreferences() async => (
    mode: _fromWire(await SettingsStorage.getNativeThemeMode()),
    amoled: await SettingsStorage.getVar('amoled_dark', 'false') == 'true',
    dynamicColor: await SettingsStorage.getDynamicColor(),
    preset: AccentPreset.fromWire(
      await SettingsStorage.getVar('theme_accent_preset', ''),
    ),
    homeDesign: HomeDesign.fromWire(
      await SettingsStorage.getVar('home_design', ''),
    ),
  );

  void _publish(
    _ThemePreferences preferences, {
    _ThemeProfileState? profile,
    bool force = false,
  }) {
    final nextProfile = profile ?? _profileState;
    final nextScope = profile == null ? _publishedScope : _storedScope;
    final nextFeedback = profile == null ? _feedbackState : _storedFeedback;
    if (profile != null) _publishedFeedbackLease = _storedFeedbackLease;
    if (_disposed ||
        (!force &&
            preferences == _preferences &&
            nextProfile == _profileState &&
            nextFeedback == _feedbackState &&
            nextScope == _publishedScope)) {
      return;
    }
    _preferences = preferences;
    _profileState = nextProfile;
    _feedbackState = nextFeedback;
    _publishedScope = nextScope;
    notifyListeners();
  }

  /// Legacy SharedPreferences migration, then read the current workspace
  /// without rewriting unknown palette IDs or older mode/AMOLED combinations.
  Future<void> load() async {
    if (_disposed) return;
    if (!_hooked) {
      _hooked = true;
      SettingsStorage.nativePrefsGeneration.addListener(_reload);
      WorkspaceController.I.addListener(_workspaceChanged);
      WidgetsBinding.instance.addObserver(this);
    }
    if (!await SettingsStorage.hasNativeThemeMode()) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final old = prefs.getString(_legacyKey);
        if (old != null) {
          await SettingsStorage.setNativeThemeMode(old);
          await prefs.remove(_legacyKey);
        }
      } catch (_) {
        // Preferences unavailable; keep the defaults.
      }
    }
    await _refreshAccent(notify: false);
    await _reload(force: true);
  }

  /// Read both halves under one scene lease. The asynchronous repository
  /// read must not update durable caches after a newer queue operation or
  /// scene replacement supersedes it.
  Future<bool> _readStoredScene(
    _ThemeSceneScope scope, {
    _ThemePreferences? preferences,
    bool Function()? stillCurrent,
  }) async {
    bool current() =>
        !_disposed &&
        !scope.generation.unavailable &&
        scope == _sceneScope() &&
        (stillCurrent?.call() ?? true);
    if (!current()) return false;
    ThemeWorkspaceLease? lease;
    try {
      lease = await _selectionStore.captureLease();
    } catch (_) {
      // Legacy installations continue to work even if a custom workspace
      // cannot be identified safely; never publish an old scene's profile.
    }
    if (!current()) return false;
    final prefs = preferences ?? await _readPreferences();
    final profile = lease == null
        ? const _ThemeProfileState(
            issue: ThemeProfileSelectionIssue.workspaceUnavailable,
          )
        : await _readProfileState(lease);
    final feedback = lease == null
        ? ThemeFeedbackLocalState.unavailable
        : await _readFeedback(lease, profile);
    if (!current() || (lease != null && !_selectionStore.isCurrent(lease))) {
      return false;
    }
    _storedFeedback = feedback;
    _storedFeedbackLease = lease;
    _storedPreferences = prefs;
    _storedProfileState = profile;
    _storedScope = scope;
    return true;
  }

  /// Older reads must not replace a new tap or a switched workspace.
  Future<void> _reload({bool force = false}) async {
    _publishFeedbackInvalidation();
    final request = ++_reloadRequest;
    final scope = _sceneScope();
    final writes = _appearanceWrites;
    await writes;
    bool current() =>
        !_disposed &&
        request == _reloadRequest &&
        identical(writes, _appearanceWrites) &&
        scope == _sceneScope() &&
        !scope.generation.unavailable;
    if (!current()) return;
    if (await _readStoredScene(scope, stillCurrent: current) && current()) {
      _publish(_storedPreferences, profile: _storedProfileState, force: force);
    }
  }

  void _publishFeedbackInvalidation() {
    final lease = _publishedFeedbackLease;
    if (!_disposed &&
        _feedbackState.approved &&
        (lease == null || !_selectionStore.isCurrent(lease))) {
      _feedbackState = _feedbackState.withoutApproval();
      notifyListeners();
    }
  }

  void _workspaceChanged() {
    _publishFeedbackInvalidation();
    if (!_sceneGeneration().unavailable) unawaited(_reload());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshAccent());
    }
  }

  @override
  void didChangeAccessibilityFeatures() {
    if (!_disposed) notifyListeners();
  }

  /// Raw platform colors are cached independently of the selected source.
  /// A delayed response from an earlier resume cannot replace newer colors.
  Future<void> _refreshAccent({bool notify = true}) async {
    final request = ++_accentRequest;
    try {
      final accent = await UrlLauncher.systemAccentColor();
      final palettes = acceptedAndroidTonalPalettes(
        await UrlLauncher.systemTonalPalettes(),
      );
      if (_disposed || request != _accentRequest) return;
      if (accent == _systemAccent &&
          const DeepCollectionEquality().equals(palettes, _palettes)) {
        return;
      }
      _systemAccent = accent;
      _palettes = palettes;
      _ThemeProfileState refresh(_ThemeProfileState state) {
        final ref = state.selectedRef;
        final profile = state.profile;
        return ref == null || profile == null
            ? state
            : _resolveProfile(ref, profile, reuse: state);
      }

      _storedProfileState = refresh(_storedProfileState);
      _profileState = refresh(_profileState);
      if (notify) notifyListeners();
    } on Exception catch (error) {
      AppLog.I.warning('Could not refresh system palette: $error');
    }
  }

  /// Queue *changes*, not copies of optimistic state: the next change builds
  /// on the actual stored result of the previous operation, even if a draft
  /// was not published yet or an earlier write failed. The latest settings
  /// selection remains visible while earlier writes complete.
  Future<void> _changeAppearance(
    _ThemePreferences Function(_ThemePreferences) change, {
    bool optimistic = true,
  }) {
    final scope = _sceneScope();
    final generation = scope.generation.nativePrefs;
    bool sameWorkspace() =>
        !_disposed && !scope.generation.unavailable && scope == _sceneScope();
    late final Future<void> queueTail;
    Future<void>? refresh;
    final write = _appearanceWrites.then((_) async {
      if (!sameWorkspace()) {
        if (optimistic) return;
        throw StateError('Appearance draft belongs to a different workspace');
      }

      final _ThemePreferences previous;
      try {
        previous = await _readPreferences();
      } catch (error, stack) {
        if (!sameWorkspace() && optimistic) return;
        if (sameWorkspace() && identical(_appearanceWrites, queueTail)) {
          if (_storedScope == scope) {
            _publish(_storedPreferences, profile: _storedProfileState);
          } else {
            if (_storedScope == null && _publishedScope == null &&
                _initialOptimisticScope == scope) {
              _publish(_storedPreferences);
            }
            unawaited(_reload());
          }
        }
        Error.throwWithStackTrace(error, stack);
      }
      if (!sameWorkspace()) {
        if (optimistic) return;
        throw StateError('Appearance draft belongs to a different workspace');
      }

      // A settings tap may overtake an async workspace reload. Resolve the
      // active profile of this scene inside the serialized queue before
      // writing/publishing its legacy mode. Never reuse the old scene cache.
      if (_storedScope != scope &&
          !await _readStoredScene(scope, preferences: previous)) {
        if (optimistic) return;
        throw StateError('Appearance draft belongs to a different workspace');
      }
      _storedPreferences = previous;
      final next = change(previous);
      final changedMode =
          previous.mode != next.mode || previous.amoled != next.amoled;
      final changedPalette =
          previous.dynamicColor != next.dynamicColor ||
          previous.preset != next.preset;

      final changedHomeDesign = previous.homeDesign != next.homeDesign;

      if (changedMode || changedPalette || changedHomeDesign) {
        try {
          await SettingsStorage.saveThemePreferences(
            generation: generation,
            mode: changedMode ? _toWire(next.mode) : null,
            amoled: changedMode ? next.amoled : null,
            dynamicColor: changedPalette ? next.dynamicColor : null,
            accentPreset: changedPalette ? next.preset.name : null,
            homeDesign: changedHomeDesign ? next.homeDesign.name : null,
          );
        } catch (error, stack) {
          if (!sameWorkspace() && optimistic) return;
          if (sameWorkspace() && identical(_appearanceWrites, queueTail)) {
            _publish(previous, profile: _storedProfileState);
          }
          Error.throwWithStackTrace(error, stack);
        }
      }

      if (sameWorkspace()) _storedPreferences = next;
      if (sameWorkspace() && identical(_appearanceWrites, queueTail)) {
        _publish(next, profile: _storedProfileState);
        if (next.dynamicColor && changedPalette) {
          refresh = _refreshAccent();
        }
      } else if (!sameWorkspace() && !optimistic) {
        throw StateError('Appearance draft belongs to a different workspace');
      }
    });

    queueTail = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _appearanceWrites = queueTail;
    // A freshly constructed notifier has no previously published profile.
    // Preserve the original immediate response to a first local preference
    // tap, but never let that provisional scene follow a workspace change.
    final pristineScene =
        _storedScope == null &&
        _publishedScope == null &&
        (_initialOptimisticScope == null || _initialOptimisticScope == scope);
    if (optimistic && sameWorkspace() && (_storedScope == scope || pristineScene)) {
      if (pristineScene) _initialOptimisticScope = scope;
      _publish(change(_preferences));
    }
    // The calling UI may wait for a fresh wallpaper result, but the
    // persistence queue is free to handle a newer selection immediately.
    return write.then((_) async {
      final pendingRefresh = refresh;
      if (pendingRefresh != null) await pendingRefresh;
    });
  }

  Future<void> setAppearanceMode(ExpressiveAppearance appearance) =>
      _changeAppearance(
        (previous) => (
          mode: _modeForAppearance(appearance),
          amoled: appearance == ExpressiveAppearance.amoled,
          dynamicColor: previous.dynamicColor,
          preset: previous.preset,
          homeDesign: previous.homeDesign,
        ),
      );

  Future<void> setMode(ThemeMode mode) => _changeAppearance(
    (previous) => (
      mode: mode,
      amoled: previous.amoled,
      dynamicColor: previous.dynamicColor,
      preset: previous.preset,
      homeDesign: previous.homeDesign,
    ),
  );

  Future<void> setAmoled(bool enabled) => _changeAppearance(
    (previous) => (
      mode: previous.mode,
      amoled: enabled,
      dynamicColor: previous.dynamicColor,
      preset: previous.preset,
      homeDesign: previous.homeDesign,
    ),
  );

  /// Persist only the Home composition, keeping the rest of Appearance intact.
  Future<void> setSignalHome(bool enabled) =>
      setHomeDesign(enabled ? HomeDesign.signal : HomeDesign.standard);

  Future<void> setHomeDesign(HomeDesign design) => _changeAppearance(
    (previous) => (
      mode: previous.mode,
      amoled: previous.amoled,
      dynamicColor: previous.dynamicColor,
      preset: previous.preset,
      homeDesign: design,
    ),
  );

  /// Wallpaper retains a manual fallback; selecting a manual palette passes
  /// dynamicColor:false. Both fields share a single ordered snapshot.
  Future<void> setAccentPalette({
    required bool dynamicColor,
    required AccentPreset preset,
  }) => _changeAppearance(
    (previous) => (
      mode: previous.mode,
      amoled: previous.amoled,
      dynamicColor: dynamicColor,
      preset: preset,
      homeDesign: previous.homeDesign,
    ),
  );

  Future<void> setDynamicColor(bool enabled) => _changeAppearance(
    (previous) => (
      mode: previous.mode,
      amoled: previous.amoled,
      dynamicColor: enabled,
      preset: previous.preset,
      homeDesign: previous.homeDesign,
    ),
  );

  /// Build a local onboarding preview, even for an unsaved wallpaper
  /// selection. The fallback is the same remembered seed used in the shell.
  ThemeData previewTheme({
    required ExpressiveAppearance appearance,
    required bool dynamicColor,
    required Brightness platformBrightness,
    AccentPreset? accentPreset,
  }) => expressiveTheme(
    brightness: switch (appearance) {
      ExpressiveAppearance.system => platformBrightness,
      ExpressiveAppearance.light => Brightness.light,
      ExpressiveAppearance.dark ||
      ExpressiveAppearance.amoled => Brightness.dark,
    },
    amoled: appearance == ExpressiveAppearance.amoled,
    seed: appThemeSeed(
      dynamicColor: dynamicColor,
      systemAccent: _systemAccent,
      preset: accentPreset ?? this.accentPreset,
    ),
    palettes: dynamicColor ? _palettes : null,
  );

  /// Apply a confirmed onboarding draft in one snapshot. Older callers
  /// without an accent selection retain a latent unavailable wallpaper
  /// preference; the new picker can explicitly replace it with a manual one.
  Future<void> applyAppearanceDraft({
    required ExpressiveAppearance appearance,
    required bool dynamicColor,
    AccentPreset? accentPreset,
  }) => _changeAppearance(
    (previous) => (
      mode: _modeForAppearance(appearance),
      amoled: appearance == ExpressiveAppearance.amoled,
      dynamicColor: accentPreset != null || dynamicColorAvailable
          ? dynamicColor
          : previous.dynamicColor,
      preset: accentPreset ?? previous.preset,
      homeDesign: previous.homeDesign,
    ),
    optimistic: false,
  );

  void _detachObservers() {
    _accentRequest++;
    _reloadRequest++;
    if (_hooked) {
      SettingsStorage.nativePrefsGeneration.removeListener(_reload);
      WorkspaceController.I.removeListener(_workspaceChanged);
      WidgetsBinding.instance.removeObserver(this);
      _hooked = false;
    }
  }

  /// A test using the real singleton must not attach observers to later
  /// unrelated fixture workspaces. A subsequent load may attach them again.
  @visibleForTesting
  void detachForTesting() => _detachObservers();

  @override
  void dispose() {
    _disposed = true;
    _detachObservers();
    super.dispose();
  }
}

final themeNotifier = ThemeNotifier();

/// §748 — корневой навигатор: [WorkspaceController.onExternalRemount]
/// закрывает экраны поверх `HomeScreen`.
final _rootNavigatorKey = GlobalKey<NavigatorState>();

class LxBoxApp extends StatefulWidget {
  const LxBoxApp({super.key, this.showWelcome = false});

  final bool showWelcome;

  @override
  State<LxBoxApp> createState() => _LxBoxAppState();
}

class _LxBoxAppState extends State<LxBoxApp> with WidgetsBindingObserver {
  late final ThemeFeedbackRuntime _feedback;
  late Object _feedbackScene;

  Object _sceneStamp() => (
    SettingsStorage.nativePrefsGeneration.value,
    WorkspaceController.I.generation,
    WorkspaceController.I.busy,
    WorkspaceController.I.switching,
    WorkspaceController.I.restoring,
    WorkspaceStore.I.manifestEpoch,
  );

  void _feedbackSceneChanged() {
    final next = _sceneStamp();
    if (next == _feedbackScene) return;
    _feedbackScene = next;
    _feedback.sceneChanged();
  }

  @override
  void initState() {
    super.initState();
    _feedback = ThemeFeedbackRuntime(
      // The former Studio approval and master overrides remain on disk,
      // but are suspended in the product. Stock feedback still follows the
      // existing app HapticService and OS policy.
      localState: () => ThemeFeedbackLocalState.defaults,
      legacyHapticEnabled: () => HapticService.I.enabled,
      foreground:
          WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    _feedbackScene = _sceneStamp();
    WorkspaceController.I.addListener(_feedbackSceneChanged);
    SettingsStorage.nativePrefsGeneration.addListener(_feedbackSceneChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _feedback.setForeground(state == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SettingsStorage.nativePrefsGeneration.removeListener(_feedbackSceneChanged);
    WorkspaceController.I.removeListener(_feedbackSceneChanged);
    _feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // §279 — merged Listenable: смена локали = механизм themeNotifier
    // (rebuild единственного MaterialApp, без remount и подъёма контроллеров).
    return AnimatedBuilder(
      animation: Listenable.merge([
        themeNotifier,
        LocaleController.I,
        WorkspaceController.I,
      ]),
      builder: (context, _) {
        // §285 — getLocalText отслеживает применяемую локаль через
        // LocaleController._applyLocale (dict-reload на каждую смену); отдельного
        // per-build присваивания активного локализатора не требуется.
        return MaterialApp(
          navigatorKey: _rootNavigatorKey,
          title: kAppName,
          theme: themeNotifier.standardThemeFor(Brightness.light),
          darkTheme: themeNotifier.standardThemeFor(
            Brightness.dark,
            amoled: themeNotifier.amoled,
          ),
          themeMode: themeNotifier.mode,
          // Theme roles are a contrast-checked pair. In particular a light
          // surface/onSurface pair and a dark pair must never blend through
          // the same middle gray. Apply the new scheme atomically; spatial
          // motion belongs to the controls, not to unverified color pairs.
          themeAnimationDuration: Duration.zero,
          // §736 — списки тянутся и указателем-«мышью» (пульт TV, issue #220).
          scrollBehavior: const MouseDragScrollBehavior(),
          // §746 — пульт TV уходит из любого текстового поля стрелками, когда
          // каретка на краю; слой глубже DefaultTextEditingShortcuts.
          builder: (context, child) => ThemeFeedbackScope(
            dispatcher: _feedback.dispatcher,
            refresh: _feedback.refresh,
            surfaceChanged: _feedback.surfaceChanged,
            child: ThemeBackgroundSurface(
              child: DpadTextFieldExit(child: child ?? const SizedBox.shrink()),
            ),
          ),
          // §279 — ВСЕГДА подаём явную локаль (effective уже резолвит
          // 'system' по языку устройства через PlatformDispatcher). Ранее
          // 'system' давал locale: null, и Flutter полагался на собственный
          // резолв null-локали; при runtime-переходе явная→null (напр. ru →
          // «как в системе» на устройстве с English) Localizations не
          // пересчитывал локаль — UI застревал на прежнем русском. Явное
          // значение форсит пересборку Localizations на каждую смену.
          locale: LocaleController.I.effective,
          supportedLocales: LocaleController.supportedLocales,
          // §285 — только Flutter-встроенные делегаты (Material/Widgets/
          // Cupertino chrome). Строки приложения идут через getLocalText,
          // не через Localizations-делегат.
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // §076: global observer срабатывает на возврат на home (root)
          // — auto-rebuild config'а если configDirty.
          navigatorObservers: [homeReturnObserver, _feedback.navigatorObserver],
          // §417 — смена generation после загрузки workspace пересоздаёт
          // HomeScreen со всеми контроллерами, которыми он владеет: это и
          // есть «перечитать всё» без перезапуска процесса.
          home: HomeScreen(
            key: ValueKey(WorkspaceController.I.generation),
            showWelcome: widget.showWelcome,
          ),
        );
      },
    );
  }
}
