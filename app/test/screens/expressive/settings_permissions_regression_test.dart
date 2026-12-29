import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/app_settings_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/wifi_permission_dialog.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const methods = MethodChannel(PlatformChannels.methods);
  const utils = MethodChannel(PlatformChannels.utils);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('round2-settings-permission');
    messenger.setMockMethodCallHandler(paths, (_) async => tmp.path);
    SettingsStorage.resetAbandonedIoForTesting();
    SettingsStorage.resetCacheForTesting();
    await SettingsStorage.getVpnMode();
    await LocaleController.I.bootstrap('en');
  });
  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(utils, null);
    await LocaleController.I.bootstrap('en');
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });
  testWidgets(
    'notification runtime permission must resolve before fallback settings',
    (tester) async {
      final calls = <String>[];
      bool awaitingUser = false;
      int settingsBeforeChoice = 0;
      messenger.setMockMethodCallHandler(
        methods,
        (c) async => switch (c.method) {
          'areNotificationsEnabled' ||
          'isIgnoringBatteryOptimizations' => false,
          _ => null,
        },
      );
      messenger.setMockMethodCallHandler(utils, (c) async {
        switch (c.method) {
          case 'checkNotificationPermission':
            calls.add('check:$awaitingUser');
            return false;
          case 'requestNotificationPermission':
            awaitingUser = true;
            calls.add('request');
            // Exact MainActivity.kt contract: requestPermissions() starts an OS prompt
            // and returns result.success(null) before the user chooses.
            return null;
          case 'openAppSettings':
            calls.add('settings:$awaitingUser');
            if (awaitingUser) settingsBeforeChoice++;
            return true;
          case 'isTelevision':
            return false;
          case 'checkBackgroundLocationPermission':
          case 'checkNearbyWifiPermission':
            return true;
          case 'networkCountry':
            return 'us';
          case 'getCurrentWifiInfo':
            return <String, dynamic>{'error': 'no_wifi'};
          default:
            return null;
        }
      });
      tester.view.physicalSize = const Size(412, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.dark),
          home: const AppSettingsScreen(initialTab: 3),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      final title = find.text('Notifications');
      expect(title, findsOneWidget);
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(calls, contains('request'));
      expect(
        awaitingUser,
        true,
        reason: 'OS permission prompt not yet resolved by user',
      );
      // No OS interaction; all calls intercepted. A fallback navigation is unsafe
      // while Android is still asking the user.
      expect(
        settingsBeforeChoice,
        0,
        reason: 'opening Settings before the user response competes with the Android permission dialog',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  for (final lang in ['ru', 'zh']) {
    testWidgets('Wi-Fi permission instructions are localized in $lang', (
      tester,
    ) async {
      await tester.runAsync(() => LocaleController.I.bootstrap(lang));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => WifiPermissionDialog.show(
                  c,
                  missing: const ['android.permission.NEARBY_WIFI_DEVICES'],
                ),
                child: const Text('Open test permission help'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open test permission help'));
      await tester.pumpAndSettle();
      expect(
        find.text(getLocalText.s('Wi-Fi rules need permissions')),
        findsOneWidget,
      );
      final english = find.textContaining(
        'Your sing-box config uses Wi-Fi-based rules',
      );
      final englishFooter = find.textContaining(
        'Tap "Allow Wi-Fi info" to grant via system prompt',
      );
      final englishCount = english.evaluate().length;
      final footerCount = englishFooter.evaluate().length;
      await tester.tap(find.text(getLocalText.s('Cancel')));
      await tester.pumpAndSettle();
      expect(
        englishCount + footerCount,
        0,
        reason: 'permission explainer heading/button localization does not localize instructional text',
      );
    });
  }
}
