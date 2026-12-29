import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/services/config_dirty_check.dart';
import 'package:lxbox/services/backup_service.dart';
import 'package:lxbox/services/subscription/subscription_identity.dart';
import 'package:lxbox/services/payloads/request_headers.dart';
import 'package:lxbox/services/debug/context.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/debug/handlers/backup.dart';
import 'package:lxbox/services/debug/transport/request.dart';
import 'package:lxbox/services/debug/transport/response.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/lx_backup_import.dart';
import 'package:lxbox/services/pending_group_picks.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';

import '../parser/engine_test_setup.dart';
import '../storage_migration/golden_harness.dart';

/// §748 — импорт бэкапа пишет хранилище мимо контроллеров главного экрана.
///
/// Дефект: `SubscriptionController` держит снимок источников, прочитанный при
/// `init()`, и `_persist()` переписывает весь набор своим составом. Первая
/// мутация после импорта (тумблер у другого сервера) затирала импортированное.
///
/// Решение: после записи импорт зовёт
/// `WorkspaceController.remountAfterExternalWrite()` — прежний контроллер
/// становится `stale` (барьер §515) и не пишет, новый читает свежее
/// хранилище. Без вызова remount тесты ниже падают на «импортированное на
/// месте» (негативный прогон, спека 748 → «Проверка»).
void main() {
  setUpAll(loadEngineSections);
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    LocaleController.I.setting = 'en';
    await TemplateLoader.load();
  });
  tearDownAll(() {
    TemplateLoader.invalidate();
    LocaleController.I.setting = 'system';
  });

  const urlKept = 'http://x/kept';

  SubscriptionServers sub(String url) => SubscriptionServers(
    id: url.split('/').last,
    name: url.split('/').last,
    enabled: true,
    tagPrefix: '',
    detourPolicy: DetourPolicy.defaults,
    url: url,
  );

  /// LX-файл с одним сервером — то, что пользователь импортирует обратно.
  final lxFile = jsonEncode({
    'lx_backup': 2,
    'exported_by': {'app': 'lxbox', 'version': '2.25.22'},
    'exported_at': '2026-11-17T00:00:00Z',
    'sources': [
      {
        'kind': 'server',
        'id': '01SRV748000000000000000000',
        'tag': 'imported-748',
        'enabled': true,
        'body': {
          'type': 'trojan',
          'server': 'example-4.com',
          'server_port': 443,
          'password': 'testpass748',
        },
      },
    ],
  });

  /// Есть ли импортированный сервер на диске (кэш сброшен — читаем файл).
  Future<bool> importedOnDisk() async {
    await SettingsStorage.flushToDisk();
    SettingsStorage.resetCacheForTesting();
    final lists = await SettingsStorage.getServerLists();
    return lists.any((l) => l is! SubscriptionServers);
  }

  Future<SubscriptionController> initialController() async {
    await SettingsStorage.saveServerLists([sub(urlKept)]);
    final c = SubscriptionController();
    await c.init();
    await c.rehydrationDone;
    expect(c.entries, hasLength(1));
    return c;
  }

  late StorageSandbox box;
  setUp(() async {
    // Задача 811 — очередь файла пар прошлого теста сюда не тянется.
    PendingGroupPicks.resetForTesting();
    box = await StorageSandbox.create();
    ConfigDirtyCheck.resetForTesting();
  });
  tearDown(() async {
    // Задача 811 — загрузка слота и внешняя запись правят файл пар;
    // дождаться очереди до снятия моков и удаления каталогов.
    await PendingGroupPicks.read();
    PendingGroupPicks.resetForTesting();
    await box.dispose();
  });

  const donorHwid = '11111111111111111111111111111111';
  const localHwid = '22222222222222222222222222222222';

  Future<BackupContents> donorBackup({
    String hwid = donorHwid,
    bool sendHwid = true,
  }) async {
    return BackupContents(
      storage: {
        'storage_version': 3,
        'sources': [
          {
            'kind': 'subscription',
            'id': 'donor',
            'name': 'Donor',
            'url': 'https://example.invalid/sub',
            'enabled': false,
          },
          {
            'kind': 'subscription',
            'id': 'donor-2',
            'name': 'Donor 2',
            'url': 'https://example.invalid/another',
            'enabled': false,
          },
        ],
        'vars': {
          SubscriptionIdentity.varHwid: hwid,
          SubscriptionIdentity.varSendHwid: sendHwid.toString(),
          SubscriptionIdentity.varUserAgent: 'Donor/1',
          SubscriptionIdentity.varDeviceOs: 'android',
          SubscriptionIdentity.varVerOs: '13',
          SubscriptionIdentity.varDeviceModel: 'Donor phone',
        },
      },
    );
  }

  Future<void> seedIdentity({bool custom = false, bool withSub = false}) async {
    await SettingsStorage.setVar(SubscriptionIdentity.varHwid, localHwid);
    if (custom) {
      await SubscriptionIdentity.saveProfile(
        const SubscriptionIdentityOverride(
          hwid: localHwid,
          sendHwid: false,
          userAgent: 'Local/1',
          deviceOs: 'android',
          verOs: '15',
          deviceModel: 'Local phone',
        ),
      );
    }
    if (withSub) await SettingsStorage.saveServerLists([sub(urlKept)]);
    await SubscriptionIdentity.init();
    expect(SubscriptionIdentity.hwid, localHwid);
  }

  for (final (merge, custom, withSub, expected) in [
    (true, false, false, donorHwid),
    (true, false, true, localHwid),
    (true, true, false, localHwid),
    (true, true, true, localHwid),
    (false, true, true, donorHwid),
  ]) {
    test(
      'backup identity merge=$merge custom=$custom existing=$withSub',
      () async {
        await seedIdentity(custom: custom, withSub: withSub);
        final file = await donorBackup();
        final workspace = WorkspaceController.I;
        final generation = workspace.generation;
        Map<String, String>? headersAtRemount;
        // The first listener to see the new generation sees the new identity
        // before HomeScreen can start an automatic subscription refresh.
        void listener() {
          if (workspace.generation != generation) {
            headersAtRemount = SubscriptionIdentity.fetchHeaders();
          }
        }

        workspace.addListener(listener);
        addTearDown(() => workspace.removeListener(listener));
        const service = BackupService();
        final preview = await service.previewMerge(file);
        final result = await workspace.runExternalWrite(
          () => service.applyImport(
            file,
            merge: merge,
            include: {BackupCategory.serverLists, BackupCategory.appSettings},
          ),
        );
        expect(result.errors, isEmpty);
        expect(
          await SettingsStorage.getVar(SubscriptionIdentity.varHwid, ''),
          expected,
        );
        expect(SubscriptionIdentity.hwid, expected);
        expect(workspace.generation, generation + 1);
        expect(
          headersAtRemount!['x-hwid'],
          custom && merge ? isNull : expected,
        );
        final headers = await resolveSubscriptionIdentityHeaders(null, null);
        if (custom && merge) {
          expect(headers, {'User-Agent': 'Local/1'});
          // The bundled adapter is loaded locally, never fetched from network.
          expect(
            await resolveSubscriptionIdentityHeaders(null, 'happ-android'),
            {'User-Agent': 'Local/1'},
          );
          expect(SubscriptionIdentity.deviceModelOverride, 'Local phone');
          expect(SubscriptionIdentity.verOsOverride, '15');
        } else if (expected == donorHwid) {
          expect(headers['User-Agent'], 'Donor/1');
          expect(headers['x-device-model'], 'Donor phone');
          expect(headers['x-ver-os'], '13');
        } else {
          expect(SubscriptionIdentity.userAgentOverride, isEmpty);
          expect(SubscriptionIdentity.deviceOsOverride, isEmpty);
          expect(SubscriptionIdentity.verOsOverride, isEmpty);
          expect(SubscriptionIdentity.deviceModelOverride, isEmpty);
        }
        if (merge && !custom && !withSub) {
          expect(preview[BackupCategory.appSettings]!.added, greaterThan(0));
        }
        expect(await SettingsStorage.getServerLists(),
            hasLength(merge && withSub ? 3 : 2));
        // A custom subscription's independently saved identity is not replaced
        // by the newly restored global profile.
        final perSub = await resolveSubscriptionIdentityHeaders(
          const SubscriptionIdentityOverride(
            hwid: 'per-sub',
            sendHwid: true,
            userAgent: 'PerSub/1',
            deviceOs: 'android',
            verOs: '12',
            deviceModel: 'Independent',
          ),
          null,
        );
        expect(perSub['x-hwid'], 'per-sub');
        expect(perSub['User-Agent'], 'PerSub/1');
      },
    );
  }

  test('restore opted-out donor with cleared HWID keeps HTTP privacy', () async {
    await seedIdentity();
    const service = BackupService();
    final file = await donorBackup(hwid: '', sendHwid: false);
    await WorkspaceController.I.runExternalWrite(
      () => service.applyImport(
        file,
        merge: true,
        include: {BackupCategory.serverLists, BackupCategory.appSettings},
      ),
    );
    expect(SubscriptionIdentity.hwid, localHwid);
    expect(SubscriptionIdentity.sendHwid, isFalse);
    expect(SubscriptionIdentity.fetchHeaders(), isEmpty);
    final headers = await resolveSubscriptionIdentityHeaders(null, 'happ-android');
    expect(headers.keys, ['User-Agent']);
  });

  test('merge only selected server lists does not import identity', () async {
    await seedIdentity();
    const service = BackupService();
    final file = await donorBackup();
    await WorkspaceController.I.runExternalWrite(
      () => service.applyImport(
        file,
        merge: true,
        include: {BackupCategory.serverLists},
      ),
    );
    expect(SubscriptionIdentity.hwid, localHwid);
    expect(SubscriptionIdentity.userAgentOverride, isEmpty);
  });

  test('workspace switch reloads identity including opt-out', () async {
    final workspace = WorkspaceController.I;
    await seedIdentity(custom: true);
    await workspace.saveAs('Local profile');
    await SubscriptionIdentity.saveProfile(
      const SubscriptionIdentityOverride(
        hwid: donorHwid,
        sendHwid: true,
        userAgent: 'Donor/1',
        deviceOs: 'android',
        verOs: '13',
        deviceModel: 'Donor phone',
      ),
    );
    await workspace.saveAs('Donor profile');
    // All writes owned by this file are awaited. Fail before starting a
    // scene swap if a test fixture has leaked unfinished I/O.
    expect(SettingsStorage.hasPendingIoForTesting, isFalse);
    expect(
      await workspace.load('Local profile', stopVpn: () async => false),
      WorkspaceLoadOutcome.loaded,
    );
    expect(SubscriptionIdentity.hwid, localHwid);
    expect(await resolveSubscriptionIdentityHeaders(null, null), {
      'User-Agent': 'Local/1',
    });
  });

  test('restore without HWID generates a new persisted identity', () async {
    await seedIdentity();
    await WorkspaceController.I.runExternalWrite(
      () => SettingsStorage.replaceRaw({
        'storage_version': 3,
        'vars': {SubscriptionIdentity.varSendHwid: 'true'},
      }),
    );
    final generated = SubscriptionIdentity.hwid;
    expect(generated, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(generated, isNot(localHwid));
    expect(
      await SettingsStorage.getVar(SubscriptionIdentity.varHwid, ''),
      generated,
    );
  });

  test(
    'LX-импорт: тумблер прежнего контроллера не затирает импортированное',
    () async {
      final old = await initialController();

      // Экраны поверх корня закрываются ДО пересоздания (их контроллеры
      // устарели бы, а правки на них молча не писались бы).
      final genAtHook = <int>[];
      WorkspaceController.I.onExternalRemount = () =>
          genAtHook.add(WorkspaceController.I.generation);
      addTearDown(() => WorkspaceController.I.onExternalRemount = null);
      final genBefore = WorkspaceController.I.generation;

      const importer = LxBackupImportService();
      await importer.apply(await importer.prepare(lxFile));
      await WorkspaceController.I.remountAfterExternalWrite();
      expect(genAtHook, [genBefore], reason: 'хук один раз, до generation++');

      // Шаг 3 воспроизведения: мутация в списке Servers до перезапуска.
      await old.toggleAt(0);

      expect(
        await importedOnDisk(),
        isTrue,
        reason: 'импортированный сервер остался в хранилище',
      );
      expect(old.stale, isTrue, reason: 'прежний контроллер больше не владеет');

      // Новый HomeScreen — новый контроллер: импортированное видно сразу.
      final fresh = SubscriptionController();
      await fresh.init();
      await fresh.rehydrationDone;
      expect(fresh.entries.map((e) => e.list.enabled), [
        true,
        true,
      ], reason: 'и свой сервер, и импортированный; тумблер старого не лёг');
      expect(
        SettingsStorage.configDirty,
        isTrue,
        reason: 'новый HomeScreen пересоберёт конфиг',
      );
    },
  );

  test('POST /backup/import: тот же remount, мутация прежнего контроллера '
      'не затирает импортированное', () async {
    // Файл экспорта: свой сервер + пользовательский; затем пользовательский
    // удалён, и контроллер видит только свой.
    await SettingsStorage.saveServerLists([
      sub(urlKept),
      UserServer(
        id: 'srv-748',
        name: '',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        rawBody:
            'vless://11111111-1111-1111-1111-111111111111'
            '@198.51.100.1:443?type=ws&security=tls#Imported',
      ),
    ]);
    await SettingsStorage.flushToDisk();
    final storage =
        jsonDecode(box.settingsFile.readAsStringSync()) as Map<String, dynamic>;
    final old = await initialController();
    DebugRegistry.I.sub = old;
    addTearDown(() => DebugRegistry.I.sub = null);

    final genBefore = WorkspaceController.I.generation;
    final r = await backupHandler(
      DebugRequest.forTest(
        method: 'POST',
        path: '/backup/import',
        body: utf8.encode(jsonEncode({'storage': storage})),
      ),
      DebugContext(
        registry: DebugRegistry.I,
        appStartedAt: DateTime.utc(2026, 11, 17),
      ),
    );
    await old.toggleAt(0);

    expect(
      await importedOnDisk(),
      isTrue,
      reason: 'импортированный сервер остался в хранилище',
    );
    final applied = ((r as JsonResponse).body as Map)['applied'] as Map;
    expect(applied['remounted'], isTrue);
    expect(
      WorkspaceController.I.generation,
      genBefore + 1,
      reason: 'сцена пересоздаётся после записи',
    );
    expect(old.stale, isTrue);
  });
}
