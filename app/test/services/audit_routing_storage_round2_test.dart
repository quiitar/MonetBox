import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/backup_service.dart';
import 'package:lxbox/screens/backup_screen/restore_summary.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/settings_storage_keys.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/pending_group_picks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory docs;
  late Directory support;
  const path = MethodChannel('plugins.flutter.io/path_provider');
  final store = WorkspaceStore.I;
  setUp(() async {
    docs = await Directory.systemTemp.createTemp('audit-routing-docs-');
    support = await Directory.systemTemp.createTemp('audit-routing-support-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(path, (call) async {
      switch(call.method) {
        case 'getApplicationDocumentsDirectory':
        case 'getApplicationDocumentsPath': return docs.path;
        case 'getApplicationSupportDirectory':
        case 'getApplicationSupportPath': return support.path;
      }
      return null;
    });
    SettingsStorage.resetCacheForTesting();
    store.resetForTesting();
    WorkspaceController.I.resetForTesting();
    PendingGroupPicks.resetForTesting();
  });
  tearDown(() async {
    await PendingGroupPicks.read();
    PendingGroupPicks.resetForTesting();
    SettingsStorage.saveObserver = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(path, null);
    SettingsStorage.resetCacheForTesting();
    store.resetForTesting();
    for (final d in [docs, support]) {
      try {
        await d.delete(recursive: true);
      } on FileSystemException {
        // Temporary test folders may already have been removed.
      }
    }
  });
  test('invalid split-tunnel packages from backup must not poison settings', () async {
    await SettingsStorage.setTunApps(const TunAppsConfig(mode:'allow', packages:['com.working']));
    const service = BackupService();
    final contents = await service.parseImport(jsonEncode({'app':'lxbox','kind':'backup','storage':{
      'storage_version':kStorageVersion,'tun_apps':{'mode':'allow','packages':'com.example'}
    }}));
    expect(contents.availableCategories(), contains(BackupCategory.routing));
    final result=await service.applyImport(contents, merge:false, include:{BackupCategory.routing});
    expect(result.droppedKeys, contains('tun_apps'));
    expect(result.errors, isEmpty);
    SettingsStorage.resetCacheForTesting();
    final config = await SettingsStorage.getTunApps();
    expect(config.packages, ['com.working']);
  });
  test('replace with split-tunnel settings but no rules reports a real import', () async {
    await SettingsStorage.setTunApps(const TunAppsConfig(mode: 'off', packages: []));
    const service = BackupService();
    final contents = await service.parseImport(jsonEncode({'app': 'lxbox', 'kind': 'backup', 'storage': {
      'storage_version': kStorageVersion, 'tun_apps': {'mode': 'deny', 'packages': ['com.example']}
    }}));
    final result = await service.applyImport(contents, merge: false, include: {BackupCategory.routing});
    expect((await SettingsStorage.getTunApps()).packages, ['com.example']);
    expect(result.errors, isEmpty);
    expect(result.routingApplied, 0, reason: 'there are no custom rules');
    expect(restoreAppliedAnything(result), isTrue);
    expect(restoreSummaryText(result), isNot(contains('Nothing imported')));
  });
  for (final merge in [false, true]) {
    test('failed backup import (${merge ? 'merge' : 'replace'}) is not silently persisted by remount', () async {
      await SettingsStorage.setTunApps(
          const TunAppsConfig(mode: 'deny', packages: ['com.previous']));
      const service = BackupService();
      final contents = await service.parseImport(jsonEncode({
        'app': 'lxbox', 'kind': 'backup', 'storage': {
          'storage_version': kStorageVersion,
          'tun_apps': {'mode': 'deny', 'packages': ['com.incoming']},
          if (merge) 'sources': [
            {'kind': 'subscription', 'id': 'imported', 'name': 'Imported',
             'url': 'https://example.invalid/sub', 'enabled': false},
          ],
        },
      }));
      var writes = 0;
      SettingsStorage.saveObserver = (_) {
        if (++writes == (merge ? 2 : 1)) {
          throw const FileSystemException('simulated one-time write failure');
        }
      };
      final result = await WorkspaceController.I.runExternalWrite(() => service.applyImport(
          contents, merge: merge, include: {BackupCategory.routing, if (merge) BackupCategory.serverLists}));
      expect(result.errors, isNotEmpty);
      expect((await SettingsStorage.getTunApps()).packages, ['com.previous']);
      if (merge) {
        expect(result.serverListsApplied, 1);
        expect((await SettingsStorage.getServerLists()).map((s) => s.id), ['imported']);
      }
      SettingsStorage.resetCacheForTesting();
      expect((await SettingsStorage.getTunApps()).packages, ['com.previous']);
      if (merge) expect((await SettingsStorage.getServerLists()).map((s) => s.id), ['imported']);
    });
  }

  test('failed backup import cannot roll back a newer save reservation', () async {
    await SettingsStorage.setTunApps(const TunAppsConfig(mode: 'deny', packages: ['com.previous']));
    final badRoot = Directory('${docs.path}/blocked');
    await Directory('${badRoot.path}/lxbox_settings.json').create(recursive: true);
    final entered = Completer<void>();
    final release = Completer<void>();
    final newerEnqueued = Completer<void>();
    var gate = false;
    var writes = 0;
    SettingsStorage.saveObserver = (_) {
      writes++;
      if (writes == 1) gate = true;
      if (writes == 2) newerEnqueued.complete();
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(path, (call) async {
        switch (call.method) {
          case 'getApplicationDocumentsDirectory':
          case 'getApplicationDocumentsPath':
            if (gate) {
              gate = false;
              entered.complete();
              await release.future;
              return badRoot.path;
            }
            return docs.path;
          case 'getApplicationSupportDirectory':
          case 'getApplicationSupportPath':
            return support.path;
        }
        return null;
      });
    final first = SettingsStorage.replaceRaw({
      'storage_version': kStorageVersion,
      'tun_apps': {'mode': 'deny', 'packages': ['com.incoming']},
    });
    final firstFailure = expectLater(first, throwsA(isA<FileSystemException>()));
    Future<void>? newer;
    try {
      await entered.future.timeout(const Duration(seconds: 5));
      newer = SettingsStorage.setVar('log_level', 'debug');
      await newerEnqueued.future.timeout(const Duration(seconds: 5));
    } finally {
      release.complete();
      await firstFailure;
      await newer;
    }
    SettingsStorage.resetCacheForTesting();
    expect(await SettingsStorage.getVar('log_level', 'info'), 'debug');
  });

  test('a failed settings save cannot poison subsequent cache reload after disk recovery', () async {
    await SettingsStorage.setVar('alpha','1');
    final main = File('${docs.path}/lxbox_settings.json');
    final old = await main.readAsBytes();
    await main.delete();
    final collision = Directory(main.path);
    await collision.create();
    await expectLater(SettingsStorage.setVar('alpha','2'), throwsA(isA<FileSystemException>()));
    await collision.delete();
    await main.writeAsBytes(old, flush:true);
    expect(await main.readAsBytes(), old);
    SettingsStorage.clearCache(); // production path, not test-only reset of the failed future
    expect(await SettingsStorage.getVar('alpha','default'), '1');
  });
  test('retry after late workspace load failure must preserve previous workspace', () async {
    await SettingsStorage.setVar('scene','a');
    await store.saveAs('Home');
    await SettingsStorage.setVar('scene','b');
    await store.saveAs('Work');
    store.debugAfterSlotToScene = () async => throw const FileSystemException('simulated manifest-write failure');
    await expectLater(store.load('Home'), throwsA(isA<FileSystemException>()));
    expect((await store.readManifest()).pending?.sceneSaved, isTrue);
    expect(await store.currentName(), 'Work');
    store.debugAfterSlotToScene = null;
    // Real UI permits retry (WorkspaceController clears busy on exception).
    await store.load('Home');
    final archivedWork = File('${(await store.slotDirForTesting('Work')).path}/lxbox_settings.json');
    expect(jsonDecode(await archivedWork.readAsString())['vars']['scene'], 'b');
  });
}
