// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/first_run_welcome.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => '${root.path}/docs';

  @override
  Future<String?> getApplicationSupportPath() async => '${root.path}/support';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late PathProviderPlatform previousPaths;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('monetbox-first-run-');
    await Directory('${root.path}/docs').create();
    await Directory('${root.path}/support').create();
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(root);
    SharedPreferences.setMockInitialValues({});
    FirstRunWelcomeStore.resetForTesting();
  });
  tearDown(() async {
    PathProviderPlatform.instance = previousPaths;
    await root.delete(recursive: true);
  });

  Future<bool> prepare({bool recoveredExisting = false}) =>
      FirstRunWelcomeStore.prepare(recoveredExisting: recoveredExisting);

  test('pending is saved before bootstrap and survives interruption', () async {
    expect(await prepare(), isTrue);
    expect(await FirstRunWelcomeStore.isPending(), isTrue);
    await File('${root.path}/docs/lxbox_settings.json').writeAsString('{}');
    expect(await prepare(), isTrue);
    await FirstRunWelcomeStore.complete();
    expect(await FirstRunWelcomeStore.isPending(), isFalse);
    expect(await prepare(), isFalse);
  });

  for (final name in [
    'lxbox_settings.json',
    'lxbox_settings.json.bak',
    'lxbox_settings.json.v0.bak',
    'workspaces.json',
  ]) {
    test(
      'existing or corrupted $name bypasses welcome without editing',
      () async {
        final file = File('${root.path}/docs/$name');
        await file.writeAsString('not a valid JSON document');
        expect(await prepare(), isFalse);
        expect(await FirstRunWelcomeStore.isPending(), isFalse);
        expect(await file.readAsString(), 'not a valid JSON document');
      },
    );
  }

  test('saved native core config bypasses first launch', () async {
    final config = File('${root.path}/support/singbox_config.json');
    await config.writeAsString('{}');
    expect(await prepare(), isFalse);
    expect(await config.readAsString(), '{}');
  });

  test('legacy theme choice bypasses', () async {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'dark'});
    expect(await prepare(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_mode'), 'dark');
  });

  test('restored existing settings invalidate interrupted setup', () async {
    expect(await prepare(), isTrue);
    expect(await prepare(recoveredExisting: true), isFalse);
    expect(await prepare(), isFalse);
  });

  test('unknown marker does not overwrite existing state', () async {
    SharedPreferences.setMockInitialValues({
      FirstRunWelcomeStore.markerKey: 'future-format',
    });
    expect(await prepare(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(FirstRunWelcomeStore.markerKey), 'future-format');
  });
}
