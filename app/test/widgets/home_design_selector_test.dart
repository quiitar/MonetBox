import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show themeNotifier;
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Appearance exposes an exclusive reversible home design choice', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync(
      'monetbox_signal_selector_',
    );
    const path = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(path, (_) async => directory.path);
    SharedPreferences.setMockInitialValues({});
    SettingsStorage.resetCacheForTesting();
    await tester.runAsync(() => themeNotifier.load());
    addTearDown(() async {
      themeNotifier.detachForTesting();
      await SettingsStorage.settleSavesForTesting();
      SettingsStorage.resetCacheForTesting();
      messenger.setMockMethodCallHandler(path, null);
      await directory.delete(recursive: true);
    });
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: navigator!,
        ),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: themeNotifier,
            builder: (_, _) => AppearanceTab(
              loaded: true,
              allowRotation: false,
              nodeListTwoColumns: false,
              padding: const EdgeInsets.all(16),
              onAllowRotationChanged: (_) {},
              onNodeListTwoColumnsChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    final standard = find.byKey(const ValueKey('home-design-standard'));
    final signal = find.byKey(const ValueKey('home-design-signal'));
    final editorial = find.byKey(const ValueKey('home-design-editorial'));
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(signal, 140, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(signal.hitTestable(), findsOneWidget);
    expect(tester.widget<RadioListTile<HomeDesign>>(standard).selected, isTrue);
    expect(tester.widget<RadioListTile<HomeDesign>>(signal).selected, isFalse);
    await tester.runAsync(() async {
      await tester.tap(signal);
    });
    await tester.pumpAndSettle();
    expect(tester.widget<RadioListTile<HomeDesign>>(signal).selected, isTrue);
    expect(
      tester.widget<RadioListTile<HomeDesign>>(standard).selected,
      isFalse,
    );
    await tester.ensureVisible(standard);
    await tester.pumpAndSettle();
    expect(standard.hitTestable(), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(standard);
    });
    await tester.pumpAndSettle();
    expect(tester.widget<RadioListTile<HomeDesign>>(standard).selected, isTrue);
    await tester.scrollUntilVisible(editorial, 160, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(editorial.hitTestable(), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(editorial);
    });
    await tester.pumpAndSettle();
    expect(themeNotifier.homeDesign, HomeDesign.editorial);
    expect(
      tester.widget<RadioListTile<HomeDesign>>(editorial).selected,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
