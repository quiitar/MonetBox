import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show ThemeNotifier;
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/android_tonal_palette_fixture.dart';

void main() {
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const utils = MethodChannel(PlatformChannels.utils);
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const accent40 = 0xFF006A60;
  final tonal = androidTonalPaletteFixture(const Color(accent40));
  final lightPrimary = Color(tonal['accent1']!['40']!);
  final darkPrimary = Color(tonal['accent1']!['80']!);

  Future<ThemeNotifier> fixture() async {
    final directory = await Directory.systemTemp.createTemp(
      'monetbox_setup_appearance_',
    );
    final n = ThemeNotifier();
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    messenger.setMockMethodCallHandler(utils, (call) async {
      if (call.method == 'systemAccentColor') return accent40;
      if (call.method == 'systemTonalPalettes') return tonal;
      return null;
    });
    SettingsStorage.resetCacheForTesting();
    addTearDown(() async {
      n.dispose();
      SettingsStorage.saveObserver = null;
      SettingsStorage.resetCacheForTesting();
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(utils, null);
      await directory.delete(recursive: true);
    });
    await n.load();
    return n;
  }

  test(
    'wallpaper preview uses the raw device palette before any save',
    () async {
      final n = await fixture();
      final writes = <Object>[];
      SettingsStorage.saveObserver = (settings) => writes.add(settings);
      expect(n.dynamicColorAvailable, isTrue);
      expect(n.dynamicColor, isFalse);
      expect(n.palettes, isNull);

      final light = n.previewTheme(
        appearance: ExpressiveAppearance.light,
        dynamicColor: true,
        platformBrightness: Brightness.dark,
      );
      expect(light.brightness, Brightness.light);
      expect(light.colorScheme.primary, lightPrimary);

      final system = n.previewTheme(
        appearance: ExpressiveAppearance.system,
        dynamicColor: true,
        platformBrightness: Brightness.dark,
      );
      expect(system.brightness, Brightness.dark);
      expect(system.colorScheme.primary, darkPrimary);

      final amoled = n.previewTheme(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: false,
        platformBrightness: Brightness.light,
      );
      expect(amoled.colorScheme.surface, Colors.black);
      expect(n.appearanceMode, ExpressiveAppearance.system);
      expect(n.dynamicColor, isFalse);
      expect(writes, isEmpty);
    },
  );

  test(
    'finishing applies all three appearance fields in one snapshot',
    () async {
      final n = await fixture();
      final writes = <(String?, String?, String?)>[];
      SettingsStorage.saveObserver = (settings) => writes.add((
        (settings['native_prefs'] as Map?)?['app_theme_mode'] as String?,
        (settings['vars'] as Map?)?['amoled_dark'] as String?,
        (settings['vars'] as Map?)?['dynamic_color'] as String?,
      ));
      final finished = n.applyAppearanceDraft(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: true,
      );
      expect(n.appearanceMode, ExpressiveAppearance.system);
      await finished;
      expect(writes, [('dark', 'true', 'true')]);
      expect(n.appearanceMode, ExpressiveAppearance.amoled);
      expect(n.dynamicColor, isTrue);
      SettingsStorage.resetCacheForTesting();
      expect(await SettingsStorage.getNativeThemeMode(), 'dark');
      expect(await SettingsStorage.getVar('amoled_dark', 'false'), 'true');
      expect(await SettingsStorage.getDynamicColor(), isTrue);
    },
  );

  test(
    'failed appearance commit leaves previous runtime and disk values',
    () async {
      final n = await fixture();
      var writes = 0;
      SettingsStorage.saveObserver = (_) {
        if (++writes == 1) throw StateError('intentional save failure');
      };
      await expectLater(
        n.applyAppearanceDraft(
          appearance: ExpressiveAppearance.amoled,
          dynamicColor: true,
        ),
        throwsStateError,
      );
      expect(n.appearanceMode, ExpressiveAppearance.system);
      expect(n.dynamicColor, isFalse);
      SettingsStorage.resetCacheForTesting();
      expect(await SettingsStorage.getNativeThemeMode(), 'system');
      expect(await SettingsStorage.getVar('amoled_dark', 'false'), 'false');
      expect(await SettingsStorage.getDynamicColor(), isFalse);
    },
  );
}
