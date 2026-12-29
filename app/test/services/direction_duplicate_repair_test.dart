import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/direction.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/settings_storage_keys.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';

import '../storage_migration/golden_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(TemplateLoader.load);

  const first = Direction(tag: 'vpn-1', label: 'VPN ①');
  const repeated = Direction(tag: 'vpn-4', label: 'VPN ④');
  final edited = repeated.copyWith(nodeFilter: 'DE');
  final named = repeated.copyWith(label: 'Germany');

  Map<String, dynamic> document(List<Direction> directions) => {
    kStorageVersionKey: kStorageVersion,
    'directions': [for (final d in directions) d.toJson()],
  };

  late StorageSandbox box;
  setUp(() async => box = await StorageSandbox.create());
  tearDown(() => box.dispose());

  List<String> tags(List<Direction> dirs) => [for (final d in dirs) d.tag];

  test('duplicate on disk heals at load and triggers config rebuild', () async {
    box.settingsFile.writeAsStringSync(
      jsonEncode(document([first, edited, repeated])),
    );
    SettingsStorage.resetCacheForTesting();
    final directions = await SettingsStorage.getDirections();
    expect(tags(directions), ['vpn-1', 'vpn-4']);
    expect(directions.last.nodeFilter, 'DE');
    expect(SettingsStorage.configDirty, isTrue);
    final persisted = jsonDecode(box.settingsFile.readAsStringSync()) as Map;
    expect(persisted['directions'], hasLength(2));
  });

  test('custom name and nondefault settings survive immediately', () async {
    box.settingsFile.writeAsStringSync(
      jsonEncode(document([first, named, edited])),
    );
    SettingsStorage.resetCacheForTesting();
    final last = (await SettingsStorage.getDirections()).last;
    expect((last.tag, last.label, last.nodeFilter), ('vpn-4', 'Germany', 'DE'));
  });

  for (final merge in [false, true]) {
    test('restore duplicated direction: merge=$merge', () async {
      await SettingsStorage.replaceRaw(
        document([first, repeated, edited, named]),
        merge: merge,
      );
      final dirs = await SettingsStorage.getDirections();
      expect(tags(dirs), ['vpn-1', 'vpn-4']);
      expect(dirs.last.nodeFilter, 'DE');
      expect(dirs.last.label, 'Germany');
    });
  }

  test('bulk write cannot persist duplicate tags', () async {
    await SettingsStorage.setDirections([first, repeated, edited, named]);
    final dirs = await SettingsStorage.getDirections();
    expect(tags(dirs), ['vpn-1', 'vpn-4']);
    expect(dirs.last.nodeFilter, 'DE');
    expect(dirs.last.label, 'Germany');
  });

  test(
    'restoring an apparently clean scene still rebuilds a repaired config',
    () async {
      await WorkspaceController.I.runSceneRestore(() async {
        final restored = document([first, edited, named]);
        restored['directions_migrated'] = true;
        await box.settingsFile.writeAsString(jsonEncode(restored));
        return false; // snapshot metadata originally claimed config was current
      });
      final dirs = await SettingsStorage.getDirections();
      expect(tags(dirs), ['vpn-1', 'vpn-4']);
      expect(dirs.last.nodeFilter, 'DE');
      expect(SettingsStorage.configDirty, isTrue);
    },
  );

  test('already-unique records and order are not changed', () async {
    final raw = jsonEncode(document([first, named]));
    box.settingsFile.writeAsStringSync(raw);
    SettingsStorage.resetCacheForTesting();
    expect(tags(await SettingsStorage.getDirections()), ['vpn-1', 'vpn-4']);
    expect(box.settingsFile.readAsStringSync(), raw);
    expect(SettingsStorage.configDirty, isFalse);
  });
}
