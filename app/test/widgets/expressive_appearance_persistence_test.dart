import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  const path = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  test(
    'appearance commits both existing preferences as one snapshot',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'lxbox_appearance_',
      );
      final notifier = ThemeNotifier();
      messenger.setMockMethodCallHandler(path, (_) async => directory.path);
      SettingsStorage.resetCacheForTesting();
      final writes = <(String?, String?)>[];
      SettingsStorage.saveObserver = (settings) => writes.add((
        (settings['native_prefs'] as Map?)?['app_theme_mode'] as String?,
        (settings['vars'] as Map?)?['amoled_dark'] as String?,
      ));
      addTearDown(() async {
        await SettingsStorage.settleSavesForTesting();
        SettingsStorage.saveObserver = null;
        SettingsStorage.resetCacheForTesting();
        messenger.setMockMethodCallHandler(path, null);
        notifier.dispose();
        await directory.delete(recursive: true);
      });

      final generation = SettingsStorage.nativePrefsGeneration.value;
      final first = notifier.setAppearanceMode(ExpressiveAppearance.amoled);
      expect(notifier.appearanceMode, ExpressiveAppearance.amoled);
      await first;
      expect(writes, [('dark', 'true')]);

      final second = notifier.setAppearanceMode(ExpressiveAppearance.system);
      final third = notifier.setAppearanceMode(ExpressiveAppearance.light);
      expect(notifier.appearanceMode, ExpressiveAppearance.light);
      await Future.wait([second, third]);
      expect(writes, [
        ('dark', 'true'),
        ('system', 'false'),
        ('light', 'false'),
      ]);
      expect(SettingsStorage.nativePrefsGeneration.value, generation);
      SettingsStorage.resetCacheForTesting();
      expect(await SettingsStorage.getNativeThemeMode(), 'light');
      expect(await SettingsStorage.getVar('amoled_dark', 'true'), 'false');
    },
  );
}
