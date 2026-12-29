// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/screens/home/home_menus.dart';
import 'package:lxbox/screens/onboarding/onboarding_appearance.dart';
import 'package:lxbox/screens/onboarding/onboarding_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:lxbox/widgets/export_action_sheet.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

import '../real_io_pump.dart';

// Standalone visual audit on real widget entrypoints. No production code,
// no real server/network, no permanent app storage, no release side-effects.
const frameKey = ValueKey('a11y-cross-cutting-frame');
Finder control(String name) => find.byKey(ValueKey('onboarding-$name'));

class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('com.leadaxe.lxbox/methods');
  late Directory storage;
  late PathProviderPlatform previousPathProvider;
  setUpAll(() async {
    final onest = FontLoader('Onest');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      onest.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await onest.load();
    final iconFile = File(
      'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    );
    if (iconFile.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(iconFile.readAsBytesSync())),
          ))
          .load();
    }
  });
  setUp(() async {
    storage = await Directory.systemTemp.createTemp('monetbox_cross_a11y_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TempPathProvider(storage.path);
    messenger.setMockMethodCallHandler(methods, (_) async => null);
    SettingsStorage.resetCacheForTesting();
    LocaleController.I.resetForTesting();
    await TemplateLoader.load();
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(methods, null);
    SettingsStorage.resetCacheForTesting();
    LocaleController.I.resetForTesting();
    PathProviderPlatform.instance = previousPathProvider;
    if (storage.existsSync()) await storage.delete(recursive: true);
  });

  Future<void> size(
    WidgetTester t,
    Size dimensions, {
    String lang = 'en',
  }) async {
    await t.runAsync(() => LocaleController.I.bootstrap(lang));
    t.view.physicalSize = dimensions;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(t.view.reset);
  }

  Widget wrap(
    Widget home,
    double scale, {
    String lang = 'en',
    bool dark = false,
    bool rtl = false,
  }) => RepaintBoundary(
    key: frameKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: expressiveTheme(
        brightness: dark ? Brightness.dark : Brightness.light,
        amoled: dark,
      ),
      locale: Locale(lang),
      supportedLocales: LocaleController.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: navigator!,
        ),
      ),
      home: home,
    ),
  );
  Future<void> frame(WidgetTester t, String label) async {
    final out = Platform.environment['MONETBOX_A11Y_CAPTURE'];
    if (out == null) return;
    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(frameKey),
    );
    await t.runAsync(() async {
      final img = await boundary.toImage(pixelRatio: 1.5);
      try {
        final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
        Directory(out).createSync(recursive: true);
        File('$out/$label.png').writeAsBytesSync(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } finally {
        img.dispose();
      }
    });
  }

  Future<void> settle(WidgetTester t) async => t.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 4),
  );
  Future<void> cleanup(WidgetTester t) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
  }

  for (final (label, dimensions, factor, rules, lang) in [
    ('export-rules-narrow', const Size(320, 640), 2.0, true, 'ru'),
    ('export-backup-landscape', const Size(740, 360), 1.0, false, 'en'),
    ('export-backup-narrow', const Size(320, 568), 2.0, false, 'en'),
  ]) {
    testWidgets(label, (t) async {
      await size(t, dimensions, lang: lang);
      await t.pumpWidget(
        wrap(
          Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showExportActionSheet(
                  context,
                  canSaveToFile: true,
                  canSaveToDownloads: true,
                  linkLength: rules ? 245 : null,
                  linkMaxLength: 9000,
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
          factor,
          lang: lang,
        ),
      );
      await t.tap(find.text('OPEN'));
      await settle(t);
      final problem = t.takeException();
      final last = find.widgetWithText(
        ListTile,
        getLocalText.s(rules ? 'Copy as link' : 'Share'),
      );
      if (problem == null) {
        await t.ensureVisible(last);
        await settle(t);
      }
      final hit = last.hitTestable().evaluate().isNotEmpty;
      debugPrint(
        'A11Y $label error=$problem lastRect=${t.getRect(last)} lastHit=$hit scrollables=${find.byType(Scrollable).evaluate().length}',
      );
      await frame(t, label);
      if (problem == null && hit) {
        await t.tap(last);
        await settle(t);
        expect(
          last,
          findsNothing,
          reason: 'Selecting export action closes the sheet',
        );
      }
      await cleanup(t);
      expect(problem, isNull, reason: 'modal sheet overflows viewport');
      expect(hit, isTrue, reason: 'last valid action must be reachable');
    });
  }

  testWidgets('ping-settings-small-ime', (t) async {
    await size(t, const Size(360, 640));
    await t.pumpWidget(
      wrap(
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showPingSettings(
                context,
                null,
                shared: (url: 'https://example.invalid/204', timeoutMs: 3000),
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
        1.0,
      ),
    );
    await t.tap(find.text('OPEN'));
    for (
      var i = 0;
      i < 100 && find.widgetWithText(TextField, 'Test URL').evaluate().isEmpty;
      i++
    ) {
      await realIoStep(t, fakeTime: const Duration(milliseconds: 30));
    }
    await settle(t);
    expect(find.widgetWithText(TextField, 'Test URL'), findsOneWidget);
    final before = t.takeException();
    await frame(t, 'ping-before-ime');
    await t.tap(find.widgetWithText(TextField, 'Test URL'));
    await t.showKeyboard(find.widgetWithText(TextField, 'Test URL'));
    t.view.viewInsets = const FakeViewPadding(bottom: 290);
    t.view.padding = const FakeViewPadding(top: 24);
    await t.pump();
    await settle(t);
    final problem = t.takeException();
    final save = find.widgetWithText(FilledButton, 'Save');
    if (problem == null) {
      await t.ensureVisible(save);
      await settle(t);
    }
    final hit = save.hitTestable().evaluate().isNotEmpty;
    debugPrint(
      'A11Y ping-before=$before after=$problem saveRect=${t.getRect(save)} saveHit=$hit keyboardTop=${640 - 290} scrollables=${find.byType(Scrollable).evaluate().length}',
    );
    await frame(t, 'ping-ime');
    t.view.viewInsets = const FakeViewPadding();
    await cleanup(t);
    expect(before, isNull);
    expect(
      problem,
      isNull,
      reason: 'IME should not overflow Ping Settings sheet',
    );
    expect(hit, isTrue, reason: 'Save must remain reachable through scroll');
  });

  testWidgets('sort-options-compact', (t) async {
    await size(t, const Size(320, 640), lang: 'ru');
    final controller = HomeController();
    addTearDown(controller.dispose);
    await t.pumpWidget(
      wrap(
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showSortOptionsMenu(context, controller),
              child: const Text('OPEN'),
            ),
          ),
        ),
        1.7,
        lang: 'ru',
        dark: true,
      ),
    );
    await t.tap(find.text('OPEN'));
    await settle(t);
    final problem = t.takeException();
    final last = find.widgetWithText(
      CheckboxListTile,
      getLocalText.s('Re-sort on manual ping'),
    );
    if (problem == null) {
      await t.ensureVisible(last);
      await settle(t);
    }
    final hit = last.hitTestable().evaluate().isNotEmpty;
    debugPrint(
      'A11Y sort error=$problem lastRect=${t.getRect(last)} lastHit=$hit scrollables=${find.byType(Scrollable).evaluate().length}',
    );
    await frame(t, 'sort-options-compact');
    if (problem == null && hit) {
      final was = controller.state.resortOnManualPing;
      await t.tap(last);
      await settle(t);
      expect(controller.state.resortOnManualPing, !was);
      expect(last, findsOneWidget, reason: 'Sort sheet remains open');
    }
    await cleanup(t);
    expect(problem, isNull, reason: 'sort options should not overflow');
    expect(hit, isTrue);
  });

  for (final (label, dimensions, lang, rtl) in [
    ('onboarding-ru-narrow-2x', const Size(320, 640), 'ru', false),
    ('onboarding-rtl-landscape-2x', const Size(740, 360), 'en', true),
  ]) {
    testWidgets(label, (t) async {
      await size(t, dimensions, lang: lang);
      var completeCount = 0;
      await t.pumpWidget(
        wrap(
          MonetBoxOnboardingScreen(
            initialDraft: const OnboardingAppearanceDraft(
              appearance: ExpressiveAppearance.amoled,
              dynamicColor: false,
            ),
            sendHwid: false,
            onImport: (_, __, ___) async => const OnboardingSourceSummary(
              sourceCount: 1,
              nodeCount: 3,
              failedCount: 0,
            ),
            onPrivacy: (_) async {},
            onComplete: (_) async {
              completeCount++;
            },
          ),
          2.0,
          lang: lang,
          dark: true,
          rtl: rtl,
        ),
      );
      Future<void> tap(String name) async {
        await t.ensureVisible(control(name));
        await settle(t);
        expect(control(name).hitTestable(), findsOneWidget, reason: name);
        await t.tap(control(name));
        await settle(t);
        expect(t.takeException(), isNull);
      }

      await settle(t);
      expect(t.takeException(), isNull);
      await frame(t, '$label-01-welcome');
      await tap('next');
      await frame(t, '$label-02-appearance');
      await tap('appearance-amoled');
      await tap('next');
      await frame(t, '$label-03-import');
      await tap('other-methods');
      await tap('file');
      await t.ensureVisible(control('review-sources'));
      await settle(t);
      await frame(t, '$label-04-saved');
      await tap('finish');
      expect(completeCount, 1);
      await cleanup(t);
    });
  }
}
