import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show themeNotifier;
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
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
    await tester.runAsync(() => LocaleController.I.bootstrap('en'));
    await tester.runAsync(() => themeNotifier.load());
    addTearDown(() async {
      themeNotifier.detachForTesting();
      LocaleController.I.resetForTesting();
      await SettingsStorage.settleSavesForTesting();
      SettingsStorage.resetCacheForTesting();
      messenger.setMockMethodCallHandler(path, null);
      await directory.delete(recursive: true);
    });
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app() => MaterialApp(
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
    );
    await tester.pumpWidget(app());
    final standard = find.byKey(const ValueKey('home-design-standard'));
    final signal = find.byKey(const ValueKey('home-design-signal'));
    final editorial = find.byKey(const ValueKey('home-design-editorial'));
    final scroll = find.byType(Scrollable).first;
    Future<void> select(Finder target, HomeDesign expected) async {
      await tester.runAsync(() async {
        await tester.tap(target);
      });
      String? persisted;
      for (var attempt = 0; attempt < 160; attempt++) {
        await tester.pump(const Duration(milliseconds: 16));
        persisted = await tester.runAsync(
          () => SettingsStorage.getVar('home_design', ''),
        );
        if (persisted == expected.name) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      expect(
        persisted,
        expected.name,
        reason: 'Selection must persist, not merely appear optimistic',
      );
      await tester.pumpAndSettle();
    }

    await tester.scrollUntilVisible(signal, 140, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(signal.hitTestable(), findsOneWidget);
    expect(tester.widget<RadioListTile<HomeDesign>>(standard).selected, isTrue);
    expect(tester.widget<RadioListTile<HomeDesign>>(signal).selected, isFalse);
    await select(signal, HomeDesign.signal);
    expect(tester.widget<RadioListTile<HomeDesign>>(signal).selected, isTrue);
    expect(
      tester.widget<RadioListTile<HomeDesign>>(standard).selected,
      isFalse,
    );
    await tester.ensureVisible(standard);
    await tester.pumpAndSettle();
    expect(standard.hitTestable(), findsOneWidget);
    await select(standard, HomeDesign.standard);
    expect(tester.widget<RadioListTile<HomeDesign>>(standard).selected, isTrue);
    await tester.scrollUntilVisible(editorial, 160, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(editorial.hitTestable(), findsOneWidget);
    await select(editorial, HomeDesign.editorial);
    expect(themeNotifier.homeDesign, HomeDesign.editorial);
    expect(
      tester.widget<RadioListTile<HomeDesign>>(editorial).selected,
      isTrue,
    );
    final instrument = find.byKey(const ValueKey('home-design-instrument'));
    final mosaic = find.byKey(const ValueKey('home-design-mosaic'));
    await tester.scrollUntilVisible(instrument, 120, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(find.text('Control panel'), findsOneWidget);
    await select(instrument, HomeDesign.instrument);
    expect(themeNotifier.homeDesign, HomeDesign.instrument);
    await tester.scrollUntilVisible(mosaic, 120, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(find.text('Form'), findsOneWidget);
    await select(mosaic, HomeDesign.mosaic);
    expect(themeNotifier.homeDesign, HomeDesign.mosaic);
    expect(
      await tester.runAsync(() => SettingsStorage.getVar('home_design', '')),
      'mosaic',
    );
    await tester.scrollUntilVisible(editorial, -120, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(find.text('Atlas'), findsOneWidget);
    // Expand the viewport for a complete inventory after exercising the
    // real 320dp / 170% selector. A list's lazy cache alone would not prove
    // that retired choices are absent.
    tester.view.physicalSize = const Size(700, 4000);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(standard, -150, scrollable: scroll);
    await tester.pumpAndSettle();
    final choiceRows = tester.widgetList<RadioListTile<HomeDesign>>(
      find.byType(RadioListTile<HomeDesign>),
    );
    expect(choiceRows.map((row) => row.value).toList(), [
      HomeDesign.standard,
      HomeDesign.signal,
      HomeDesign.editorial,
      HomeDesign.instrument,
      HomeDesign.mosaic,
    ]);
    for (final (language, names) in [
      ('ru', ['Атлас', 'Пульт', 'Форма']),
      ('zh', ['图册', '控制台', '造型']),
    ]) {
      await tester.runAsync(() => LocaleController.I.bootstrap(language));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      for (final name in names) {
        expect(find.text(name), findsOneWidget, reason: language);
      }
    }
    expect(tester.takeException(), isNull);
  });
}
