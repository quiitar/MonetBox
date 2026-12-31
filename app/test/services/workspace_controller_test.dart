import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/pending_group_picks.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';

/// §417 — оркестрация загрузки: стоп-колбэк, generation для пересоздания
/// HomeScreen, одноразовый флаг автозапуска, no-op на current.
void main() {
  late Directory docs;
  late Directory support;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final ws = WorkspaceController.I;

  setUp(() async {
    // Задача 811 — очередь файла пар прошлого теста сюда не тянется.
    PendingGroupPicks.resetForTesting();
    TestWidgetsFlutterBinding.ensureInitialized();
    docs = await Directory.systemTemp.createTemp('lxbox_wsctl_docs_');
    support = await Directory.systemTemp.createTemp('lxbox_wsctl_support_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getApplicationDocumentsDirectory':
        case 'getApplicationDocumentsPath':
          return docs.path;
        case 'getApplicationSupportDirectory':
        case 'getApplicationSupportPath':
          return support.path;
      }
      return null;
    });
    SettingsStorage.resetCacheForTesting();
    await File('${docs.path}/lxbox_settings.json')
        .writeAsString('{"vars":{"scene":"a"}}');
    // Синглтон держит справочник прошлого теста — перечитать пустой.
    await ws.refresh();
  });

  Future<String> sceneTag() async {
    final j = jsonDecode(
        await File('${docs.path}/lxbox_settings.json').readAsString()) as Map;
    return (j['vars'] as Map)['scene'] as String;
  }

  tearDown(() async {
    // Задача 811 — загрузка слота и внешняя запись правят файл пар;
    // дождаться очереди до снятия моков и удаления каталогов.
    await PendingGroupPicks.read();
    PendingGroupPicks.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    for (final d in [docs, support]) {
      try {
        if (d.existsSync()) await d.delete(recursive: true);
      } on FileSystemException {
        // AppLog пишет persistent-лог в docs async — race с delete.
      }
    }
  });

  test('load current → alreadyCurrent: стоп не зовётся, generation прежний',
      () async {
    final gen = ws.generation;
    var stopCalls = 0;
    final outcome = await ws.load(WorkspaceStore.defaultName, stopVpn: () async {
      stopCalls++;
      return true;
    });
    expect(outcome, WorkspaceLoadOutcome.alreadyCurrent);
    expect(stopCalls, 0);
    expect(ws.generation, gen);
    expect(ws.takePendingAutoConnect(), isFalse);
  });

  test('load другого: стоп → файлы → generation+1 → флаг автозапуска один раз',
      () async {
    await ws.saveAs('Home');
    await File('${docs.path}/lxbox_settings.json')
        .writeAsString('{"vars":{"scene":"b"}}');
    await ws.saveAs('Work');
    final gen = ws.generation;
    var stopCalls = 0;

    final outcome = await ws.load('Home', stopVpn: () async {
      stopCalls++;
      return true;
    });

    expect(outcome, WorkspaceLoadOutcome.loaded);
    expect(stopCalls, 1);
    expect(ws.generation, gen + 1);
    expect(ws.current, 'Home');
    expect(ws.busy, isFalse);
    // После загрузки состояние перечитано: миграции (Направления) прошли по
    // новой сцене и переписали файл — сравниваем разобранный JSON.
    expect(await sceneTag(), 'a');
    expect(await File('${docs.path}/lxbox_settings.json').readAsString(),
        contains('"directions"'),
        reason: 'миграции бутстрапа прошли по загруженной сцене');
    expect(ws.takePendingAutoConnect(), isTrue);
    expect(ws.takePendingAutoConnect(), isFalse, reason: 'одноразовый');
  });

  test(
    'load projects each workspace node-list layout before generation changes',
    () async {
      await SettingsStorage.setNodeListTwoColumns(true);
      await ws.saveAs('Home');
      await SettingsStorage.setNodeListTwoColumns(false);
      await ws.saveAs('Work');
      expect(SettingsStorage.nodeListTwoColumns.value, isFalse);

      final projections = <bool>[];
      var generation = ws.generation;
      void onSceneChanged() {
        if (generation == ws.generation) return;
        generation = ws.generation;
        projections.add(SettingsStorage.nodeListTwoColumns.value);
      }

      ws.addListener(onSceneChanged);
      try {
        for (final (name, enabled) in [
          ('Home', true),
          ('Work', false),
          ('Home', true),
        ]) {
          expect(
            await ws.load(name, stopVpn: () async => false),
            WorkspaceLoadOutcome.loaded,
          );
          expect(SettingsStorage.nodeListTwoColumns.value, enabled);
          final json = jsonDecode(
            await File('${docs.path}/lxbox_settings.json').readAsString(),
          );
          expect(json['vars']['node_list_two_columns'], enabled.toString());
        }
        expect(projections, [true, false, true]);
      } finally {
        ws.removeListener(onSceneChanged);
        SettingsStorage.nodeListTwoColumns.value = true;
      }
    },
  );

  test(
    'legacy layout default is projected without storing a new preference',
    () async {
      await ws.saveAs('Legacy');
      await SettingsStorage.setNodeListTwoColumns(false);
      await ws.saveAs('Work');
      try {
        await ws.load('Legacy', stopVpn: () async => false);
        expect(SettingsStorage.nodeListTwoColumns.value, isTrue);
        final json = jsonDecode(
          await File('${docs.path}/lxbox_settings.json').readAsString(),
        );
        expect(json['vars'], isNot(contains('node_list_two_columns')));
      } finally {
        SettingsStorage.nodeListTwoColumns.value = true;
      }
    },
  );

  test(
    'failed workspace swap keeps previous projection until successful retry',
    () async {
      await SettingsStorage.setNodeListTwoColumns(false);
      await ws.saveAs('Work');
      await SettingsStorage.setNodeListTwoColumns(true);
      await ws.saveAs('Home');
      final generation = ws.generation;
      final store = WorkspaceStore.I;
      store.debugAfterSlotToScene = () async =>
          throw const FileSystemException('simulated manifest failure');
      try {
        await expectLater(
          ws.load('Work', stopVpn: () async => false),
          throwsA(isA<FileSystemException>()),
        );
        expect(ws.generation, generation);
        expect(ws.recoveryRequired, isTrue);
        expect(SettingsStorage.nodeListTwoColumns.value, isTrue);
      } finally {
        store.debugAfterSlotToScene = null;
      }
      try {
        expect(
          await ws.load('Work', stopVpn: () async => false),
          WorkspaceLoadOutcome.loaded,
        );
        expect(ws.generation, generation + 1);
        expect(SettingsStorage.nodeListTwoColumns.value, isFalse);
      } finally {
        SettingsStorage.nodeListTwoColumns.value = true;
      }
    },
  );

  test(
    'external remount reads stored layout without Appearance opening',
    () async {
      await SettingsStorage.setNodeListTwoColumns(true);
      final generation = ws.generation;
      try {
        await ws.runExternalWrite(
          () => SettingsStorage.setVar('node_list_two_columns', 'false'),
        );
        expect(ws.generation, generation + 1);
        expect(SettingsStorage.nodeListTwoColumns.value, isFalse);
        expect(
          await SettingsStorage.getVar('node_list_two_columns', 'true'),
          'false',
        );
      } finally {
        SettingsStorage.nodeListTwoColumns.value = true;
      }
    },
  );

  test('external write owns the scene until its remount completes', () async {
    await ws.saveAs('Home');
    await ws.saveAs('Work');
    final entered = Completer<void>();
    final release = Completer<void>();
    final write = ws.runExternalWrite(() async {
      entered.complete();
      await release.future;
    });
    await entered.future;
    try {
      expect(await ws.load('Home', stopVpn: () async => false), WorkspaceLoadOutcome.busy);
      await expectLater(ws.copyTo('Conflicting snapshot'), throwsStateError);
      await expectLater(ws.runExternalWrite(() async {}), throwsStateError);
      expect(ws.current, 'Work');
    } finally {
      release.complete();
      await write;
    }
    expect(ws.busy, isFalse);
    expect(ws.switching, isFalse);
    expect(await ws.load('Home', stopVpn: () async => false), WorkspaceLoadOutcome.loaded);
  });

  test('retry through workspace controller preserves the old slot after a late failure', () async {
    final store = WorkspaceStore.I;
    await ws.saveAs('Home');
    await File('${docs.path}/lxbox_settings.json').writeAsString('{"vars":{"scene":"b"}}');
    await ws.saveAs('Work');
    final generation = ws.generation;
    store.debugAfterSlotToScene = () async => throw const FileSystemException('simulated manifest failure');
    try {
      await expectLater(ws.load('Home', stopVpn: () async => false), throwsA(isA<FileSystemException>()));
      expect(ws.busy, isFalse);
      expect(ws.switching, isTrue);
      expect(ws.recoveryRequired, isTrue);
      await expectLater(ws.runExternalWrite(() async {}), throwsStateError);
      await expectLater(ws.saveAs('Cannot save a mixed scene'), throwsStateError);
    } finally {
      store.debugAfterSlotToScene = null;
    }
    expect(await ws.load('Home', stopVpn: () async => false), WorkspaceLoadOutcome.loaded);
    expect(ws.switching, isFalse);
    expect(ws.recoveryRequired, isFalse);
    expect(ws.generation, generation + 1);
    expect(await sceneTag(), 'a');
    final previous = File('${(await store.slotDirForTesting('Work')).path}/lxbox_settings.json');
    expect(jsonDecode(await previous.readAsString())['vars']['scene'], 'b');
  });

  test('VPN был опущен → автозапуска нет', () async {
    await ws.saveAs('Home');
    await ws.saveAs('Work');
    await ws.load('Home', stopVpn: () async => false);
    expect(ws.takePendingAutoConnect(), isFalse);
  });

  test('load несуществующего → WorkspaceError, busy снят', () async {
    await ws.saveAs('Home');
    await expectLater(
      ws.load('Nope', stopVpn: () async => false),
      throwsA(isA<WorkspaceError>()),
    );
    expect(ws.busy, isFalse);
    expect(ws.current, 'Home');
  });

  test('saveAs обновляет справочник контроллера', () async {
    expect(ws.slots, isEmpty);
    await ws.saveAs('Home');
    expect(ws.current, 'Home');
    expect(ws.slots.map((s) => s.name), ['Home']);
  });
}
