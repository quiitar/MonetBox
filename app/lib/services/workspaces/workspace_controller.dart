import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_log.dart';
import '../automation/automation_sync.dart';
import '../l10n/locale_controller.dart';
import '../pending_group_picks.dart';
import '../settings_storage.dart';
import '../subscription/subscription_identity.dart';
import '../template_loader.dart';
import 'workspace_store.dart';

/// §417 — оркестрация Workspaces над [WorkspaceStore]: справочник для UI,
/// цикл загрузки и Save as.
///
/// Загрузка (спека §417 п. 2.3): стоп VPN (колбэк `HomeScreen`, он владеет
/// контроллером) → flush стораджа → файлы ([WorkspaceStore.load]) →
/// перечитать состояние ([_reloadStateFromDisk]) → [generation]++ →
/// `LxBoxApp` пересоздаёт `HomeScreen` со всеми его контроллерами → новый
/// `HomeScreen` на bootstrap'е видит «грязно», пересобирает конфиг и, если
/// VPN был поднят ([takePendingAutoConnect]), поднимает его снова.
///
/// Перезапуск процесса не нужен (спека п. 2.6): всё живое состояние либо
/// принадлежит `HomeScreen`, либо восстанавливается статическими вызовами
/// бутстрапа, либо от workspace не зависит.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController._();

  static final WorkspaceController I = WorkspaceController._();

  WorkspaceStore get _store => WorkspaceStore.I;

  WorkspaceManifest _manifest = WorkspaceManifest.initial();

  /// Последний прочитанный справочник. Обновляется [refresh] и после каждой
  /// операции.
  WorkspaceManifest get manifest => _manifest;
  String get current => _manifest.current;
  List<WorkspaceSlot> get slots => _manifest.slots;

  int _generation = 0;

  /// Ключ `HomeScreen` в `LxBoxApp`: инкремент = пересоздать экран и все
  /// контроллеры, которыми он владеет.
  int get generation => _generation;

  bool _busy = false;
  bool get busy => _busy;

  /// Возвращается снапшот: файлы уже на месте, но VPN ещё поднимается.
  /// Другое пространство в это время не загрузить.
  bool restoring = false;

  bool _switching = false;

  /// §515 — идёт смена сцены: от остановки VPN до [generation]++ (или до
  /// отказа). Контроллеры прежнего `HomeScreen` считают себя `stale` уже
  /// с этого момента, а не только после инкремента. Снимается на всех
  /// ветках, в том числе без смены слота: живой экран снова пишет.
  bool get switching => _switching || _manifest.pending != null;

  /// A failed file swap may have left the scene in the target workspace.
  /// Only retrying load (or startup recovery) may resolve that journal.
  bool get recoveryRequired => _manifest.pending != null;

  String? _loadingName;

  /// Имя загружаемого слота на время операции (для прогресса в UI).
  String? get loadingName => _loadingName;

  bool _pendingAutoConnect = false;
  bool _pendingSubscriptionRefresh = false;

  /// §748 — закрыть экраны поверх корня перед [remountAfterExternalWrite].
  /// Ставит `main()`: навигатором владеет `LxBoxApp`.
  void Function()? onExternalRemount;

  /// Закрыть экраны поверх AI-чата (без него — все) перед [runSceneRestore].
  void Function()? onSceneRestored;

  /// Одноразовый флаг «VPN был поднят до загрузки — поднять снова». Читает
  /// новый `HomeScreen` после bootstrap-пересборки.
  /// Сброс к состоянию свежего процесса — между тест-файлами в общей сборке.
  @visibleForTesting
  void resetForTesting() {
    _manifest = WorkspaceManifest.initial();
    _generation = 0;
    _busy = false;
    _switching = false;
    restoring = false;
    _loadingName = null;
    _pendingAutoConnect = false;
    _pendingSubscriptionRefresh = false;
  }

  bool takePendingAutoConnect() {
    final v = _pendingAutoConnect;
    _pendingAutoConnect = false;
    return v;
  }

  Future<void> refresh() async {
    _manifest = await _store.readManifest();
    notifyListeners();
  }

  /// Загрузить слот [name]. [stopVpn] — колбэк экрана: остановить пробы и
  /// туннель, вернуть «был ли туннель поднят».
  Future<WorkspaceLoadOutcome> load(
    String name, {
    required Future<bool> Function() stopVpn,
  }) async {
    if (_busy || restoring || _switching) return WorkspaceLoadOutcome.busy;
    final target = name.trim();
    _busy = true;
    _loadingName = target;
    notifyListeners();
    try {
      final before = await _store.readManifest();
      if (before.current == target && before.pending == null) {
        return WorkspaceLoadOutcome.alreadyCurrent;
      }
      final wasUp = await stopVpn();
      _switching = true;
      // A pending load has saved (or is saving) the old workspace and may
      // already have installed target files. Do not flush a stale live cache.
      if (before.pending == null) await SettingsStorage.flushToDisk();
      // Задача 811 — пары выбора групп относились к прежнему слоту; выбор
      // ручных групп нового слота ядро не видит — его засеет сборка, а
      // конфиг прежнего слота до неё грязный и после смерти процесса.
      // Отметка — ДО копирования: смерть процесса между ними не оставит
      // сцену нового слота без неё. Несостоявшаяся смена стоит одной
      // лишней пересборки.
      await PendingGroupPicks.settingsReplaced(workspace: target);
      // §515 — на время копирования `_save()` не пишет: в `_cache` прежний
      // слот. Удержание снимается до перечитывания — его шаги пишут законно.
      await SettingsStorage.holdWritesForSceneSwap();
      var changed = false;
      var copied = false;
      try {
        changed = await _store.load(target);
        copied = true;
      } finally {
        SettingsStorage.releaseWritesAfterSceneSwap(
            dropCache: changed || !copied);
      }
      if (!changed) return WorkspaceLoadOutcome.alreadyCurrent;
      // §447 — на сцене настройки другого слота, конфиг от прежнего: флаг
      // поднимается явно, ДО перечитывания. Одного mtime-признака (шаг 8)
      // мало: flush выше выровнял mtime конфига в ту же секунду, что и touch
      // настроек, а любой `_save()` при снятом флаге выравнивает его снова —
      // новый HomeScreen видел «чисто» и стартовал с конфигом прежнего слота.
      SettingsStorage.markConfigDirty();
      await _reloadStateFromDisk();
      _manifest = await _store.readManifest();
      _pendingAutoConnect = wasUp;
      _generation++;
      return WorkspaceLoadOutcome.loaded;
    } catch (_) {
      // Preserve the pending journal in the controller too. Old scene
      // owners now remain stale until a successful retry; no import/save-as
      // can run against these potentially mixed files.
      _manifest = await _store.readManifest();
      rethrow;
    } finally {
      _busy = false;
      _switching = false;
      _loadingName = null;
      // Один notify: новый generation и снятый busy приходят вместе —
      // пересозданный HomeScreen сразу без индикатора загрузки.
      notifyListeners();
    }
  }

  /// §748 — сцену переписали в обход контроллеров `HomeScreen` (импорт LX
  /// Backup, restore, `POST /backup/import`). Перечитать всё тем же путём,
  /// что загрузка слота: статические шаги + [generation]++ → `HomeScreen`
  /// и его контроллеры пересоздаются и читают хранилище заново, а прежние
  /// становятся `stale` и не пишут (барьер §515) — их снимок в памяти
  /// затёр бы импортированное первой же мутацией.
  ///
  /// VPN не останавливается: меняются настройки, а не слот. Поднятый
  /// `configDirty` заставляет новый `HomeScreen` пересобрать конфиг.
  ///
  /// Экраны поверх `HomeScreen` (Servers, Backup…) получили контроллеры
  /// прежнего: их список устарел, а правки молча не пишутся (stale). Их
  /// закрывает [onExternalRemount]. У загрузки слота хука нет: она идёт с
  /// главного экрана и сама закрывает свой диалог прогресса.
  Future<void> remountAfterExternalWrite() =>
      _exclusiveMutation(_remountAfterExternalWrite, switching: true);

  Future<void> _remountAfterExternalWrite() async {
    SettingsStorage.markConfigDirty();
    await SettingsStorage.flushToDisk();
    await PendingGroupPicks.settingsReplaced();
    await _reloadStateFromDisk();
    onExternalRemount?.call();
    _pendingSubscriptionRefresh = true;
    _generation++;
  }

  /// Import/restore and slot mutations own the same scene lease as load.
  /// Reject a competing operation before its first await: waiting would
  /// apply an edit intended for the old workspace to a newly loaded one.
  Future<T> _exclusiveMutation<T>(Future<T> Function() body,
      {bool switching = false}) async {
    if (_busy || this.switching || restoring) {
      throw StateError('Workspace is busy or requires load recovery');
    }
    _busy = true;
    _switching = switching;
    notifyListeners();
    try {
      // The on-disk journal is authoritative even if a background operation
      // changed the manifest since the UI last refreshed.
      _manifest = await _store.readManifest();
      if (recoveryRequired) throw StateError('Workspace load recovery required');
      return await body();
    } finally {
      _switching = false;
      _busy = false;
      notifyListeners();
    }
  }

  /// 781 — единственный вход для записи хранилища в обход контроллеров
  /// `HomeScreen`: восстановление и импорт бэкапа с любого экрана, приём с
  /// телефона, `POST /backup/import`.
  ///
  /// Прежние контроллеры становятся `stale` ДО записи (их тумблер или фетч
  /// посреди импорта лёг бы поверх импортированного), `configDirty`
  /// поднимается ДО записи (mtime конфига не выравнивается), после записи —
  /// [remountAfterExternalWrite], даже если [write] бросил: часть могла лечь
  /// на диск. Сама запись идёт вне зоны владельца сцены, барьер её не режет.
  Future<T> runExternalWrite<T>(Future<T> Function() write) =>
      _exclusiveMutation(() async {
        SettingsStorage.markConfigDirty();
        try {
          await PendingGroupPicks.settingsReplaced();
          return await write();
        } finally {
          await _remountAfterExternalWrite();
        }
      }, switching: true);

  /// Сцена возвращается из снапшота: [copy] кладёт файлы и отвечает, отстал ли
  /// конфиг от настроек (`true` — пересобрать). Тот же путь, что у загрузки
  /// слота, — удержание записей, перечитывание, [generation]++, — но VPN не
  /// останавливается, конфиг вернулся вместе с настройками, а чат на экране
  /// остаётся. Перечитывание идёт, даже если [copy] бросил: часть могла лечь.
  Future<void> runSceneRestore(Future<bool> Function() copy) async {
    if (recoveryRequired) throw StateError('Workspace load recovery required');
    while (_busy || _switching) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (recoveryRequired) throw StateError('Workspace load recovery required');
    _busy = true;
    _switching = true;
    notifyListeners();
    var dirty = true;
    try {
      await SettingsStorage.holdWritesForSceneSwap();
      try {
        dirty = await copy();
      } finally {
        SettingsStorage.releaseWritesAfterSceneSwap(dropCache: true);
        SettingsStorage.configDirty = dirty;
        SettingsStorage.takeHealedOnLoad();
        await _reloadStateFromDisk();
        SettingsStorage.configDirty =
            SettingsStorage.takeHealedOnLoad() || dirty;
        _manifest = await _store.readManifest();
        onSceneRestored?.call();
        _generation++;
      }
    } finally {
      _busy = false;
      _switching = false;
      notifyListeners();
    }
  }

  /// 781 — одноразовый запрос нового `HomeScreen`: после внешней записи
  /// принудительно скачать подписки. Бэкап несёт `lastUpdated`, но не узлы
  /// (они в HTTP-кэше устройства) — обычный проход `appStart` пропустил бы
  /// подписку как свежую, и главная осталась бы пустой до интервала.
  bool takePendingSubscriptionRefresh() {
    final v = _pendingSubscriptionRefresh;
    _pendingSubscriptionRefresh = false;
    return v;
  }

  /// Скопировать сцену в слот [name] и сделать его `current`.
  Future<void> saveAs(String name) => _exclusiveMutation(() async {
    await SettingsStorage.flushToDisk();
    await _store.saveAs(name);
    await refresh();
  });

  /// Скопировать сцену в новый слот [name], оставаясь в текущем.
  Future<void> copyTo(String name) => _exclusiveMutation(() async {
    await SettingsStorage.flushToDisk();
    await _store.copyTo(name);
    await refresh();
  });

  Future<void> rename(String oldName, String newName) =>
      _exclusiveMutation(() async {
        await _store.rename(oldName, newName);
        await refresh();
      });

  Future<void> delete(String name) => _exclusiveMutation(() async {
    await _store.delete(name);
    await refresh();
  });

  /// Статические шаги бутстрапа (`main.dart`), которые читают сторадж и
  /// не принадлежат `HomeScreen`. Каждый best-effort — как и в `main()`:
  /// провал одного не должен оставить сцену наполовину перечитанной.
  static Future<void> _reloadStateFromDisk() async {
    // Первое чтение после сброса кэша идёт через `_load()`: файл слота формы
    // 2.23.2 мигрирует там же (§439 §3.3).
    SettingsStorage.clearCache();
    await _step('native prefs', SettingsStorage.bootstrapAndSyncNativePrefs);
    await _step('locale', LocaleController.I.reloadFromStorage);
    await _step('node list layout', SettingsStorage.getNodeListTwoColumns);
    await _step('directions migration', () async {
      final t = await TemplateLoader.load();
      await SettingsStorage.migrateDirectionsIfNeeded(
        t.groupTemplates,
        varDefaults: {for (final v in t.vars) v.name: v.defaultValue},
      );
      // §757 — слот без маркера несёт ссылки на прежние теги наборов правил.
      await SettingsStorage.migrateRuleSetTagRefsIfNeeded(t);
    });
    // §605 — гейты + receiver'ы: набор мог принести другой тумблер приёма.
    await _step('automation', syncAutomationFromStorage);
    // The global HTTP identity must match the restored workspace before
    // HomeScreen can start fetching subscriptions after generation changes.
    try {
      await SubscriptionIdentity.init();
    } catch (_) {
      // Never let a failing reload reuse the previous workspace's identity.
      // Avoid logging the underlying error, which may contain profile values.
      SubscriptionIdentity.apply(
        sendHwid: false,
        hwid: '',
        userAgentOverride: '',
        deviceOsOverride: '',
        verOsOverride: '',
        deviceModelOverride: '',
      );
      AppLog.I.error('workspaces: reload step "subscription identity" failed');
    }
  }

  static Future<void> _step(String what, Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      AppLog.I.error('workspaces: reload step "$what" failed: $e');
    }
  }
}

enum WorkspaceLoadOutcome { loaded, alreadyCurrent, busy }
