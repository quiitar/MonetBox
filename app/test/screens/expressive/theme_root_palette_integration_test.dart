// ignore_for_file: depend_on_referenced_packages

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show LxBoxApp, themeNotifier;
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/screens/home_screen.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/first_run_welcome.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/android_tonal_palette_fixture.dart';

final _capture = Platform.environment['MONETBOX_THEME_CAPTURE'] ?? '';
const _captureKey = ValueKey('theme-qa-render-root');

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';

  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';

  @override
  Future<String?> getTemporaryPath() async => path;
}

Finder _key(String name) => find.byKey(ValueKey(name));

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
  expect(tester.takeException(), isNull);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

Future<void> _until(
  WidgetTester tester,
  bool Function() ready, {
  required String reason,
}) async {
  for (var i = 0; i < 160 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
  }
  expect(ready(), isTrue, reason: reason);
  await _idle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await _idle(tester);
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await _idle(tester);
}

Future<void> _frame(WidgetTester tester, String name) async {
  if (_capture.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    Directory(_capture).createSync(recursive: true);
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_capture/$name.png').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

void _rootMatches(WidgetTester tester, Finder visible, ThemeData preview) {
  final actual = Theme.of(tester.element(visible));
  expect(actual.colorScheme, preview.colorScheme);
  expect(actual.scaffoldBackgroundColor, preview.scaffoldBackgroundColor);
  expect(actual.textTheme.titleLarge?.fontFamily, 'Onest');
  final c = actual.colorScheme;
  expect(_contrast(c.primary, c.onPrimary), greaterThanOrEqualTo(4.5));
  expect(
    _contrast(c.secondaryContainer, c.onSecondaryContainer),
    greaterThanOrEqualTo(4.5),
  );
  expect(_contrast(c.surface, c.onSurface), greaterThanOrEqualTo(4.5));
  expect(
    _contrast(c.surfaceContainerHigh, c.onSurfaceVariant),
    greaterThanOrEqualTo(4.5),
  );
}

void main() {
  testWidgets(
    'onboarding palette preview is the root theme; recolors retain Home and drafts',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('monetbox_theme_qa_');
      final root = temp.path;
      Directory('$root/docs').createSync();
      Directory('$root/support').createSync();
      final oldPaths = PathProviderPlatform.instance;
      final oldUsageOverride = UsageStatsStore.debugOverride;
      final original = (await tester.runAsync(
        () async => (
          mode: themeNotifier.mode,
          amoled: themeNotifier.amoled,
          dynamicColor: themeNotifier.dynamicColor,
          preset: themeNotifier.accentPreset,
          palette: themeNotifier.palettes,
          seed: themeNotifier.seed,
        ),
      ))!;
      final originalMode = original.mode;
      final originalAmoled = original.amoled;
      final originalDynamic = original.dynamicColor;
      final originalAccent = original.preset;
      final originalPalette = original.palette;
      final originalSeed = original.seed;
      final oldBanner = WidgetsApp.debugAllowBannerOverride;

      final warm = androidTonalPaletteFixture(const Color(0xffa9542e));
      final cool = androidTonalPaletteFixture(const Color(0xff275e96));
      // Native Android usually delivers signed Java Color ints; test those
      // through the real wire parser, then unsigned values on the next resume.
      AndroidTonalPalettes? wallpaper = {
        for (final group in warm.entries)
          group.key: {
            for (final tone in group.value.entries)
              tone.key: tone.value.toSigned(32),
          },
      };
      int? accent = const Color(0xffa9542e).toARGB32().toSigned(32);
      final messenger = tester.binding.defaultBinaryMessenger;
      const methods = MethodChannel(PlatformChannels.methods);
      const utils = MethodChannel(PlatformChannels.utils);
      const streams = [
        MethodChannel(PlatformChannels.statusEvents),
        MethodChannel(PlatformChannels.ccOpenConnect),
      ];
      final nativeCalls = <String>[];
      final usage = UsageStatsStore(Directory('$root/usage'));

      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      addTearDown(() async {
        // Never await a theme reload from package:test's teardown zone. V2
        // reads a real workspace sidecar via a serial Future; a continuation
        // from the widget test's FakeAsync clock can otherwise park forever.
        themeNotifier.detachForTesting();
        WidgetsApp.debugAllowBannerOverride = oldBanner;
        PathProviderPlatform.instance = oldPaths;
        UsageStatsStore.debugOverride = oldUsageOverride;
        SettingsStorage.resetCacheForTesting();
        WorkspaceController.I.resetForTesting();
        WorkspaceStore.I.resetForTesting();
        FirstRunWelcomeStore.resetForTesting();
        SharedPreferences.setMockInitialValues({});
        LocaleController.I.resetForTesting();
        DebugRegistry.I
          ..home = null
          ..sub = null
          ..autoUpdater = null
          ..ruleSetAutoUpdater = null;
        for (final channel in [methods, utils, ...streams]) {
          messenger.setMockMethodCallHandler(channel, null);
        }
        temp.deleteSync(recursive: true);
      });

      PathProviderPlatform.instance = _LocalPaths(root);
      UsageStatsStore.debugOverride = usage;
      SharedPreferences.setMockInitialValues({
        FirstRunWelcomeStore.markerKey: FirstRunWelcomeStore.pending,
      });
      messenger.setMockMethodCallHandler(methods, (call) async {
        nativeCalls.add(call.method);
        return switch (call.method) {
          'getConfig' => '{}',
          'getVpnStatus' => 'Stopped',
          'isIgnoringBatteryOptimizations' => true,
          'requestAddTile' => 'unsupported',
          'saveConfig' => true,
          _ => null,
        };
      });
      messenger.setMockMethodCallHandler(
        utils,
        (call) async => switch (call.method) {
          'checkNotificationPermission' => true,
          'hasCamera' => false,
          'systemAccentColor' => accent,
          'systemTonalPalettes' => wallpaper,
          _ => null,
        },
      );
      for (final channel in streams) {
        messenger.setMockMethodCallHandler(channel, (_) async => null);
      }

      WidgetsApp.debugAllowBannerOverride = false;
      await tester.pump();
      await tester.runAsync(() async {
        // The workspace lock is a serial Future. Initialize it in the real
        // I/O zone, just like the V2 root acceptance fixture, not FakeAsync.
        WorkspaceStore.I.resetForTesting();
        WorkspaceController.I.resetForTesting();
        SettingsStorage.resetCacheForTesting();
        FirstRunWelcomeStore.resetForTesting();
        await usage.write(const UsageStatsState(asked: true));
        await SettingsStorage.setVar(
          SettingsStorage.updateCheckPromptVar,
          '1',
          flush: false,
        );
        await SettingsStorage.setVar(
          SettingsStorage.addTilePromptVar,
          '1',
          flush: false,
        );
        await LocaleController.I.bootstrap('en');
        await themeNotifier.load();
        if (_capture.isNotEmpty) {
          final fonts = FontLoader('Onest');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            fonts.addFont(
              Future.value(
                ByteData.sublistView(
                  File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
                ),
              ),
            );
          }
          await fonts.load();
          final icons = FontLoader('MaterialIcons')
            ..addFont(
              Future.value(
                ByteData.sublistView(
                  File(
                    'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
                  ).readAsBytesSync(),
                ),
              ),
            );
          await icons.load();
        }
      });

      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.platformDispatcher.textScaleFactorTestValue = 1.7;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await tester.pumpWidget(
        const RepaintBoundary(
          key: _captureKey,
          child: LxBoxApp(showWelcome: true),
        ),
      );
      await _idle(tester);
      final home = find.byType(HomeScreen, skipOffstage: false);
      final homeState = tester.state(home);
      final hero = _key('expressive-vpn-button');
      final setupNext = _key('onboarding-next');

      // The local preview changes with the actual radio tiles; the app-wide
      // notifier remains untouched until the explicit Finish.
      await _tap(tester, setupNext);
      await _tap(tester, _key('onboarding-appearance-amoled'));
      await _tap(tester, _key('accent-palette-iris'));
      expect(themeNotifier.accentPreset, AccentPreset.copper);
      expect(themeNotifier.appearanceMode, ExpressiveAppearance.system);
      expect(themeNotifier.dynamicColor, isFalse);
      final irisPreview = themeNotifier.previewTheme(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: false,
        accentPreset: AccentPreset.iris,
        platformBrightness: Brightness.light,
      );
      final specimen = _key('onboarding-appearance-preview');
      expect(
        Theme.of(tester.element(specimen)).colorScheme,
        irisPreview.colorScheme,
      );
      expect(irisPreview.colorScheme.surface, Colors.black);
      await _frame(tester, 'onboarding-iris-narrow');
      await _tap(tester, setupNext);
      expect(_key('onboarding-manual-link'), findsOneWidget);
      await _tap(tester, _key('onboarding-finish'));
      await _until(
        tester,
        () => hero.hitTestable().evaluate().isNotEmpty,
        reason: 'Finish persists the draft and reveals the real dashboard',
      );
      expect(tester.state(home), same(homeState));
      _rootMatches(tester, hero, irisPreview);
      expect(themeNotifier.accentPreset, AccentPreset.iris);
      expect(themeNotifier.appearanceMode, ExpressiveAppearance.amoled);
      expect(
        MediaQuery.textScalerOf(tester.element(hero)).scale(10),
        closeTo(17, .01),
      );
      expect(MediaQuery.disableAnimationsOf(tester.element(hero)), isTrue);
      expect(themeNotifier.dynamicColor, isFalse);
      await _frame(tester, 'iris-amoled-narrow');

      // Keep an unsubmitted link draft in the actual Servers sheet while
      // changing accent in the real global notifier.
      await _tap(tester, hero);
      await _tap(tester, _key('servers-link-method'));
      final sheet = _key('servers-import-sheet');
      final field = find.descendant(
        of: sheet,
        matching: find.byType(TextField),
      );
      const draft = 'https://example.invalid/subscription';
      await tester.enterText(field, draft);
      await _idle(tester);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.binding.handlePopRoute();
      await _idle(tester);
      expect(sheet, findsNothing);
      final add = _key('servers-add');
      expect(add.hitTestable(), findsOneWidget);
      await tester.runAsync(
        () => themeNotifier.setAccentPalette(
          dynamicColor: false,
          preset: AccentPreset.ocean,
        ),
      );
      await _idle(tester);
      expect(tester.state(home), same(homeState));
      expect(add.hitTestable(), findsOneWidget);
      final oceanAmoled = themeNotifier.previewTheme(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: false,
        accentPreset: AccentPreset.ocean,
        platformBrightness: Brightness.light,
      );
      _rootMatches(tester, add, oceanAmoled);
      await _tap(tester, add);
      expect(tester.widget<TextField>(field).controller!.text, draft);
      await tester.binding.handlePopRoute();
      await _idle(tester);
      await _tap(tester, _key('home-tab-0'));
      expect(hero.hitTestable(), findsOneWidget);
      expect(tester.state(home), same(homeState));
      expect(nativeCalls, isNot(contains('startVPN')));
      expect(DebugRegistry.I.sub!.entries, isEmpty);

      // The design selection must rebuild the actual existing Home, not a
      // second shell or VPN controller. Reduced motion keeps the hero settled.
      final controllerBeforeDesign = DebugRegistry.I.home;
      expect(_key('signal-hero-shape'), findsNothing);
      if (_capture.isNotEmpty) {
        for (var destination = 0; destination < 4; destination++) {
          if (destination > 0) {
            await _tap(tester, _key('home-tab-$destination'));
          }
          await _frame(tester, 'legacy-default-tab-$destination-amoled-narrow');
        }
        await _tap(tester, _key('home-tab-0'));
      }
      await tester.runAsync(() => themeNotifier.setSignalHome(true));
      await _idle(tester);
      expect(_key('signal-hero-shape'), findsOneWidget);
      expect(hero.hitTestable(), findsOneWidget);
      expect(tester.state(home), same(homeState));
      expect(DebugRegistry.I.home, same(controllerBeforeDesign));
      expect(themeNotifier.accentPreset, AccentPreset.ocean);
      _rootMatches(tester, hero, oceanAmoled);
      if (_capture.isNotEmpty) {
        for (var destination = 0; destination < 4; destination++) {
          if (destination > 0) {
            await _tap(tester, _key('home-tab-$destination'));
          }
          await _frame(tester, 'legacy-signal-tab-$destination-amoled-narrow');
        }
        await _tap(tester, _key('home-tab-0'));
      }
      await _tap(tester, _key('home-tab-1'));
      expect(add.hitTestable(), findsOneWidget);
      await _tap(tester, _key('home-tab-0'));
      expect(_key('signal-hero-shape'), findsOneWidget);
      expect(hero.hitTestable(), findsOneWidget);
      await tester.runAsync(() => themeNotifier.setSignalHome(false));
      await _idle(tester);
      expect(_key('signal-hero-shape'), findsNothing);
      expect(hero.hitTestable(), findsOneWidget);
      expect(DebugRegistry.I.home, same(controllerBeforeDesign));
      expect(nativeCalls, isNot(contains('startVPN')));

      // Exercise the product's actual Settings picker, not just the notifier.
      // Only the three approved new systems and the two legacy styles must be
      // visible. The same Home/controller survives every user selection.
      const approved = [
        HomeDesign.editorial,
        HomeDesign.instrument,
        HomeDesign.mosaic,
      ];
      final rootStyleSignatures = <Object>{};
      for (final design in approved) {
        await _tap(tester, _key('home-tab-3'));
        await _tap(tester, _key('settings-appearance'));
        final appearance = find.byType(AppearanceTab);
        final selector = _key('home-design-${design.name}');
        final scroll = find
            .descendant(of: appearance, matching: find.byType(Scrollable))
            .first;
        await tester.scrollUntilVisible(selector, 130, scrollable: scroll);
        await _until(
          tester,
          () =>
              selector.evaluate().isNotEmpty &&
              tester.widget<RadioListTile<HomeDesign>>(selector).enabled ==
                  true,
          reason: 'Actual appearance chooser is loaded',
        );
        final visibleOptions = find.byWidgetPredicate(
          (widget) => widget is RadioListTile<HomeDesign>,
        );
        expect(visibleOptions, findsNWidgets(5));
        expect(
          {
            for (final tile in tester.widgetList<RadioListTile<HomeDesign>>(
              visibleOptions,
            ))
              tile.value,
          },
          {HomeDesign.standard, HomeDesign.signal, ...approved},
        );
        await tester.ensureVisible(selector);
        await _idle(tester);
        expect(selector.hitTestable(), findsOneWidget);
        await tester.runAsync(() async => tester.tap(selector));
        await _until(
          tester,
          () => themeNotifier.homeDesign == design,
          reason: 'Picker selected the approved design',
        );
        expect(
          tester.widget<RadioListTile<HomeDesign>>(selector).selected,
          isTrue,
        );
        await tester.binding.handlePopRoute();
        await _idle(tester);
        await _tap(tester, _key('home-tab-0'));
        await _idle(tester);
        expect(_key('client-home-layout-${design.name}'), findsOneWidget);
        expect(_key('client-action-${design.name}'), findsOneWidget);
        final action = _key('client-action-${design.name}');
        expect(ClientDesign.of(tester.element(action)), design);
        final designTheme = Theme.of(tester.element(action));
        expect(designTheme.colorScheme, oceanAmoled.colorScheme);
        expect(themeNotifier.accentPreset, AccentPreset.ocean);
        expect(themeNotifier.appearanceMode, ExpressiveAppearance.amoled);
        expect(themeNotifier.dynamicColor, isFalse);
        final scheme = designTheme.colorScheme;
        expect(
          _contrast(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(scheme.surface, scheme.onSurface),
          greaterThanOrEqualTo(4.5),
        );
        rootStyleSignatures.add((
          designTheme.cardTheme.shape,
          designTheme.inputDecorationTheme.border,
          designTheme.textTheme.titleLarge,
          designTheme.appBarTheme.shape,
        ));
        await _frame(
          tester,
          'client-design-${design.name}-tab-0-amoled-narrow',
        );
        expect(tester.state(home), same(homeState));
        expect(DebugRegistry.I.home, same(controllerBeforeDesign));
        await _tap(tester, _key('home-tab-1'));
        expect(add.hitTestable(), findsOneWidget);
        await _frame(
          tester,
          'client-design-${design.name}-tab-1-amoled-narrow',
        );
        await _tap(tester, _key('home-tab-2'));
        expect(_key('routes-workspace'), findsOneWidget);
        await _frame(
          tester,
          'client-design-${design.name}-tab-2-amoled-narrow',
        );
        await _tap(tester, _key('home-tab-3'));
        expect(_key('settings-hub'), findsOneWidget);
        await _frame(
          tester,
          'client-design-${design.name}-tab-3-amoled-narrow',
        );
        await _tap(tester, _key('home-tab-0'));
        expect(action, findsOneWidget);
        expect(nativeCalls, isNot(contains('startVPN')));
        await _frame(tester, 'client-design-${design.name}-amoled-narrow');
        if (_capture.isNotEmpty) {
          tester.view.physicalSize = const Size(400, 840);
          tester.platformDispatcher.textScaleFactorTestValue = 1;
          await tester.runAsync(() async {
            await themeNotifier.setAppearanceMode(ExpressiveAppearance.light);
            await LocaleController.I.bootstrap('ru');
          });
          await _idle(tester);
          for (var destination = 0; destination < 4; destination++) {
            if (destination > 0) {
              await _tap(tester, _key('home-tab-$destination'));
            }
            await _frame(
              tester,
              'client-design-${design.name}-tab-$destination-light',
            );
          }
          await _tap(tester, _key('home-tab-0'));
          tester.view.physicalSize = const Size(320, 680);
          tester.platformDispatcher.textScaleFactorTestValue = 1.7;
          await tester.runAsync(() async {
            await themeNotifier.setAppearanceMode(ExpressiveAppearance.amoled);
            await LocaleController.I.bootstrap('en');
          });
          await _idle(tester);
        }
      }
      expect(
        rootStyleSignatures,
        hasLength(3),
        reason: 'Different shared Material component styling, not just colors',
      );
      // Settings must remain usable when the landscape IME leaves only a
      // small body viewport. Keep the actual dock and every design mounted.
      await tester.runAsync(() async {
        if (_capture.isEmpty) {
          final fonts = FontLoader('Onest');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            fonts.addFont(
              Future.value(
                ByteData.sublistView(
                  File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
                ),
              ),
            );
          }
          await fonts.load();
        }
        await LocaleController.I.bootstrap('ru');
      });
      expect(getLocalText.s('Settings'), isNot('Settings'));
      for (final (size, scale) in [
        (const Size(840, 360), 1.7),
        (const Size(400, 840), 1.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.padding = const FakeViewPadding(left: 16, right: 16);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await _idle(tester);
        for (final design in approved) {
          await tester.runAsync(() => themeNotifier.setHomeDesign(design));
          await _idle(tester);
          for (var destination = 0; destination < 4; destination++) {
            if (destination > 0) {
              await _tap(tester, _key('home-tab-$destination'));
            }
            final visible = switch (destination) {
              0 => hero,
              1 => _key('servers-add'),
              2 => _key('routes-workspace'),
              _ => _key('settings-hub'),
            };
            expect(visible, findsOneWidget);
            if (destination < 2) {
              await tester.ensureVisible(visible);
              await _idle(tester);
              expect(visible.hitTestable(), findsOneWidget);
            }
            for (var i = 0; i < 4; i++) {
              final rect = tester.getRect(_key('home-tab-$i'));
              expect(rect.width, greaterThanOrEqualTo(48));
              expect(rect.height, greaterThanOrEqualTo(48));
              expect(rect.right, lessThanOrEqualTo(size.width));
              expect(rect.bottom, lessThanOrEqualTo(size.height));
            }
          }
          await _tap(tester, _key('settings-search'));
          final field = _key('settings-search-input');
          final query = getLocalText.s('Appearance');
          await tester.enterText(field, query);
          await _idle(tester);
          expect(tester.widget<TextField>(field).decoration!.isDense, isNull);
          final editable = find.descendant(
            of: field,
            matching: find.byType(EditableText),
          );
          expect(
            tester.widget<EditableText>(editable).focusNode.hasFocus,
            isTrue,
          );
          tester.view.viewInsets = FakeViewPadding(bottom: size.height * .60);
          await _idle(tester);
          expect(field.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(field).bottom,
            lessThanOrEqualTo(size.height * .40),
          );
          expect(tester.widget<TextField>(field).controller!.text, query);
          expect(
            tester.widget<EditableText>(editable).focusNode.hasFocus,
            isTrue,
          );
          final editedQuery = '$query ';
          await tester.enterText(field, editedQuery);
          await _idle(tester);
          expect(tester.widget<TextField>(field).controller!.text, editedQuery);
          expect(
            tester.widget<EditableText>(editable).focusNode.hasFocus,
            isTrue,
          );
          final result = _key('settings-appearance');
          final compactBar = _key('settings-compact-search-bar');
          expect(compactBar, size.width == 840 ? findsOneWidget : findsNothing);
          if (compactBar.evaluate().isNotEmpty) {
            final label = find.descendant(
              of: field,
              matching: find.text(getLocalText.s('Search')),
            );
            expect(label, findsOneWidget);
            final labelRect = tester.getRect(label);
            final viewport = tester.getRect(compactBar);
            if (_capture.isNotEmpty) {
              debugPrint(
                'IME LABEL ${design.name} label=$labelRect viewport=$viewport field=${tester.getRect(field)}',
              );
              await _frame(tester, 'settings-ime-${design.name}-field');
            }
            expect(
              tester.getRect(field).top,
              greaterThanOrEqualTo(viewport.top),
            );
            expect(
              tester.getRect(field).bottom,
              lessThanOrEqualTo(viewport.bottom),
            );
            expect(
              labelRect.top,
              greaterThanOrEqualTo(viewport.top),
              reason:
                  'floating label for ${design.name} is inside the visible toolbar',
            );
            expect(labelRect.bottom, lessThanOrEqualTo(viewport.bottom));
            expect(
              MediaQuery.textScalerOf(tester.element(field)).scale(10),
              closeTo(scale * 10, .01),
            );
            final clear = find.descendant(
              of: field,
              matching: find.byTooltip(getLocalText.s('Clear')),
            );
            expect(clear.hitTestable(), findsOneWidget);
            expect(_key('settings-search').hitTestable(), findsOneWidget);
          }
          final resultsList = find.byKey(
            const PageStorageKey('settings-search-results'),
          );
          expect(resultsList, findsOneWidget);
          if (compactBar.evaluate().isNotEmpty) {
            expect(
              tester.getSize(resultsList).height,
              greaterThanOrEqualTo(48),
            );
          }
          final scroll = find
              .descendant(of: resultsList, matching: find.byType(Scrollable))
              .first;
          final position = tester.state<ScrollableState>(scroll).position;
          for (var i = 0; i < 10 && result.evaluate().isEmpty; i++) {
            final next = (position.pixels + 50)
                .clamp(0, position.maxScrollExtent)
                .toDouble();
            if (next == position.pixels) break;
            position.jumpTo(next);
            await tester.pump();
          }
          expect(result, findsOneWidget);
          await tester.ensureVisible(result);
          await _idle(tester);
          expect(result.hitTestable(), findsOneWidget);
          final resultOffset = position.pixels;
          await tester.ensureVisible(field);
          await _idle(tester);
          expect(field.hitTestable(), findsOneWidget);
          if (compactBar.evaluate().isNotEmpty) {
            expect(
              position.pixels,
              resultOffset,
              reason: 'focus must not scroll the results away',
            );
            if (_capture.isNotEmpty) {
              await _frame(tester, 'settings-ime-${design.name}-result');
            }
          }
          tester.view.resetViewInsets();
          FocusManager.instance.primaryFocus?.unfocus();
          await _idle(tester);
          expect(tester.widget<TextField>(field).controller!.text, editedQuery);
          expect(tester.widget<TextField>(field).decoration!.isDense, isNull);
          await _tap(tester, _key('settings-search'));
          await _tap(tester, _key('home-tab-0'));
          expect(tester.state(home), same(homeState));
          expect(nativeCalls, isNot(contains('startVPN')));
        }
      }
      await tester.runAsync(() => LocaleController.I.bootstrap('en'));
      tester.view.physicalSize = const Size(320, 680);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.platformDispatcher.textScaleFactorTestValue = 1.7;
      await _idle(tester);

      await tester.runAsync(
        () => themeNotifier.setHomeDesign(HomeDesign.standard),
      );
      await _idle(tester);
      expect(_key('signal-hero-shape'), findsNothing);
      expect(DebugRegistry.I.home, same(controllerBeforeDesign));

      // System appearance follows the platform while retaining the accent.
      await tester.runAsync(
        () => themeNotifier.setAppearanceMode(ExpressiveAppearance.system),
      );
      // With motion enabled, both polarity and role pairs must stay legible
      // in every intermediate frame, not merely after pumpAndSettle.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: false);
      for (final brightness in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await tester.pump();
        for (var sample = 0; sample <= 4; sample++) {
          if (sample > 0) await tester.pump(const Duration(milliseconds: 42));
          final scheme = Theme.of(tester.element(hero)).colorScheme;
          expect(
            _contrast(scheme.surface, scheme.onSurface),
            greaterThanOrEqualTo(4.5),
            reason: 'surface/content pair at frame $sample',
          );
          expect(
            _contrast(scheme.primary, scheme.onPrimary),
            greaterThanOrEqualTo(4.5),
          );
        }
        await _idle(tester);
        _rootMatches(
          tester,
          hero,
          themeNotifier.previewTheme(
            appearance: ExpressiveAppearance.system,
            dynamicColor: false,
            accentPreset: AccentPreset.ocean,
            platformBrightness: brightness,
          ),
        );
        expect(tester.state(home), same(homeState));
      }

      // Optionally capture the actual same dashboard at normal physical size.
      // Acceptance above always covers the large-text, reduced-motion case.
      if (_capture.isNotEmpty) {
        tester.view.physicalSize = const Size(400, 840);
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        tester.platformDispatcher.platformBrightnessTestValue =
            Brightness.light;
        for (final preset in AccentPreset.values) {
          await tester.runAsync(
            () => themeNotifier.setAccentPalette(
              dynamicColor: false,
              preset: preset,
            ),
          );
          await _idle(tester);
          final name = preset.name;
          await _frame(tester, 'manual-$name-light');
        }
      }

      // Native complete Monet palettes override the manual accents exactly.
      // Keep Ocean as the fallback even after the optional screenshot sweep.
      await tester.runAsync(
        () => themeNotifier.setAccentPalette(
          dynamicColor: false,
          preset: AccentPreset.ocean,
        ),
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.runAsync(
        () => themeNotifier.setAccentPalette(
          dynamicColor: true,
          preset: AccentPreset.ocean,
        ),
      );
      await _idle(tester);
      final warmPrimary = Color(warm['accent1']!['80']!);
      expect(Theme.of(tester.element(hero)).colorScheme.primary, warmPrimary);
      _rootMatches(
        tester,
        hero,
        themeNotifier.previewTheme(
          appearance: ExpressiveAppearance.system,
          dynamicColor: true,
          accentPreset: AccentPreset.ocean,
          platformBrightness: Brightness.dark,
        ),
      );
      await _frame(tester, 'monet-warm-dark');

      // Wallpaper changes arrive through the real lifecycle/palette read,
      // recoloring an existing Home rather than constructing a new controller.
      wallpaper = cool;
      accent = const Color(0xff275e96).toARGB32();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final coolPrimary = Color(cool['accent1']!['80']!);
      await _until(
        tester,
        () => Theme.of(tester.element(hero)).colorScheme.primary == coolPrimary,
        reason: 'system palette refresh applies the newer native wallpaper',
      );
      expect(tester.state(home), same(homeState));
      _rootMatches(
        tester,
        hero,
        themeNotifier.previewTheme(
          appearance: ExpressiveAppearance.system,
          dynamicColor: true,
          accentPreset: AccentPreset.ocean,
          platformBrightness: Brightness.dark,
        ),
      );
      await _frame(tester, 'monet-cool-dark');
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await _idle(tester);
      expect(
        Theme.of(tester.element(hero)).colorScheme.primary,
        Color(cool['accent1']!['40']!),
      );
      await _frame(tester, 'monet-cool-light');

      wallpaper = {
        'accent1': {'40': 0xffeeeeee},
      };
      accent = 0xff347d63;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _until(
        tester,
        () =>
            themeNotifier.palettes == null &&
            themeNotifier.seed == const Color(0xff347d63),
        reason: 'partial palette falls back to one valid system seed',
      );
      expect(themeNotifier.dynamicColorAvailable, isTrue);
      _rootMatches(
        tester,
        hero,
        expressiveTheme(
          brightness: Brightness.light,
          seed: const Color(0xff347d63),
        ),
      );

      // A formerly available wallpaper may vanish. Saved opt-in and manual
      // preset stay intact; the real shell safely uses that manual fallback.
      final unreadable = androidTonalPaletteFixture(const Color(0xffcd431d));
      unreadable['accent1']!['100'] = unreadable['accent1']!['40']!;
      wallpaper = unreadable;
      accent = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _until(
        tester,
        () => !themeNotifier.dynamicColorAvailable,
        reason: 'the device no longer reports usable wallpaper colors',
      );
      expect(themeNotifier.dynamicColor, isTrue);
      expect(themeNotifier.palettes, isNull);
      expect(themeNotifier.accentPreset, AccentPreset.ocean);
      _rootMatches(
        tester,
        hero,
        themeNotifier.previewTheme(
          appearance: ExpressiveAppearance.system,
          dynamicColor: false,
          accentPreset: AccentPreset.ocean,
          platformBrightness: Brightness.light,
        ),
      );
      final persisted = await tester.runAsync(
        () async => (
          await SettingsStorage.getDynamicColor(),
          await SettingsStorage.getVar('theme_accent_preset', 'copper'),
        ),
      );
      expect(persisted, (true, 'ocean'));
      expect(tester.state(home), same(homeState));
      expect(nativeCalls, isNot(contains('startVPN')));
      expect(DebugRegistry.I.sub!.entries, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await _idle(tester);

      // Restore the singleton while the fixture's paths and channel mocks
      // still exist, within the widget test's real I/O zone. All tested UI
      // is gone; invalidate any pending cosmetic reload and reset only the
      // fixture's workspace queue before restoring. A bounded timeout keeps
      // cleanup regressions visible rather than hanging the entire suite.
      final restored = await tester.runAsync(() async {
        themeNotifier.detachForTesting();
        WorkspaceStore.I.resetForTesting();
        wallpaper = originalPalette;
        accent = originalDynamic ? originalSeed.toARGB32() : null;
        await SettingsStorage.setVar(
          'amoled_dark',
          originalAmoled.toString(),
          flush: false,
        );
        await SettingsStorage.setVar(
          'dynamic_color',
          originalDynamic.toString(),
          flush: false,
        );
        await SettingsStorage.setVar(
          'theme_accent_preset',
          originalAccent.name,
          flush: false,
        );
        await SettingsStorage.setNativeThemeMode(originalMode.name);
        await themeNotifier.load().timeout(const Duration(seconds: 10));
        return true;
      });
      expect(restored, isTrue, reason: 'theme fixture cleanup must finish');
      expect(themeNotifier.mode, originalMode);
      expect(themeNotifier.amoled, originalAmoled);
      expect(themeNotifier.dynamicColor, originalDynamic);
      expect(themeNotifier.accentPreset, originalAccent);
    },
  );
}
