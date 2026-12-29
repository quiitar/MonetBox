import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  test(
    'latest language must win when a prior dictionary I/O finishes late',
    () async {
      final tmp = Directory.systemTemp.createTempSync('settings_locale_race_');
      messenger.setMockMethodCallHandler(paths, (_) async => tmp.path);
      SettingsStorage.resetCacheForTesting();
      TemplateLoader.invalidate();
      LocaleController.I.resetForTesting();
      rootBundle.clear();
      await SettingsStorage.getAppLanguage();
      await LocaleController.I.bootstrap('en');
      final readStarted = Completer<void>();
      final allowRussianRead = Completer<void>();
      const ruPath = 'assets/l10n/ru/ui.json';
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        final key = utf8.decode(
          message!.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ),
        );
        if (key == ruPath) {
          if (!readStarted.isCompleted) readStarted.complete();
          await allowRussianRead.future;
        }
        final f = File(key);
        if (!f.existsSync()) return null;
        return ByteData.sublistView(f.readAsBytesSync());
      });
      try {
        final firstTap = LocaleController.I.set('ru');
        await readStarted.future.timeout(const Duration(seconds: 8));
        final secondTap = LocaleController.I.set('en');
        await secondTap.timeout(const Duration(seconds: 8));
        expect(LocaleController.I.setting, 'en');
        expect(getLocalText.s('Cancel'), 'Cancel');
        allowRussianRead.complete();
        await firstTap.timeout(const Duration(seconds: 8));
        expect(await SettingsStorage.getAppLanguage(), 'en');
        expect(LocaleController.I.effectiveTag, 'en');
        // Deliberately fail if the superseded dictionary replaces latest UI.
        expect(
          getLocalText.s('Cancel'),
          'Cancel',
          reason: 'older language tap cannot publish a stale dictionary',
        );
      } finally {
        if (!allowRussianRead.isCompleted) allowRussianRead.complete();
        messenger.setMockMessageHandler('flutter/assets', null);
        messenger.setMockMethodCallHandler(paths, null);
        await SettingsStorage.settleSavesForTesting();
        SettingsStorage.resetCacheForTesting();
        TemplateLoader.invalidate();
        LocaleController.I.resetForTesting();
        rootBundle.clear();
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      }
    },
  );
}
