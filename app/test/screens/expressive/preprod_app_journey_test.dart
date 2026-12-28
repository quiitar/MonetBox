// ignore_for_file: depend_on_referenced_packages

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home_screen.dart';
import 'package:lxbox/screens/routing_screen.dart';
import 'package:lxbox/screens/settings_screen.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/home_return_observer.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Real HomeScreen, routes, sheets and dock; only OS channels, local storage
// and user consent at startup are controlled. No actual VPN or HTTP request.
final _capture = Platform.environment['MONETBOX_PREPROD_CAPTURE'] ?? '';
const _frameKey = ValueKey('preprod-app-frame');
Finder _key(String name) => find.byKey(ValueKey(name));
Finder _tab(int index) => _key('home-tab-$index');

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';

  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';
}

typedef _Mode = ({
  String name,
  Brightness brightness,
  Size size,
  double scale,
  bool reduced,
  bool amoled,
});

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 2),
  );
  expect(tester.takeException(), isNull);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

Future<void> _saveFrame(WidgetTester tester, String name) async {
  if (_capture.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frameKey),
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

void main() {
  testWidgets('production shell: empty install, import draft, settings, back', (
    tester,
  ) async {
    final temp = Directory.systemTemp.createTempSync('monetbox_preprod_');
    final oldPaths = PathProviderPlatform.instance;
    final oldUsageOverride = UsageStatsStore.debugOverride;
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel(PlatformChannels.methods);
    const utils = MethodChannel(PlatformChannels.utils);
    const streams = [
      MethodChannel(PlatformChannels.statusEvents),
      MethodChannel(PlatformChannels.ccOpenConnect),
    ];
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(() {
      PathProviderPlatform.instance = oldPaths;
      UsageStatsStore.debugOverride = oldUsageOverride;
      SettingsStorage.resetCacheForTesting();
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

    Directory('${temp.path}/docs').createSync();
    Directory('${temp.path}/support').createSync();
    final usage = UsageStatsStore(Directory('${temp.path}/usage'));
    PathProviderPlatform.instance = _LocalPaths(temp.path);
    UsageStatsStore.debugOverride = usage;
    SettingsStorage.resetCacheForTesting();
    SharedPreferences.setMockInitialValues({});
    final tunnelCalls = <String>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      tunnelCalls.add(call.method);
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
        _ => null,
      },
    );
    for (final channel in streams) {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
    }
    await tester.runAsync(() async {
      // The OS consent flows are not part of this test. Simulate a user who
      // already declined telemetry and background update permission.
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
      await LocaleController.I.bootstrap(Platform.environment['MONETBOX_PREPROD_LOCALE'] ?? 'en');
      if (_capture.isNotEmpty) {
        final font = FontLoader('Onest');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(
            Future.value(
              ByteData.sublistView(
                File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
              ),
            ),
          );
        }
        await font.load();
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

    const modes = <_Mode>[
      (
        name: 'light',
        brightness: Brightness.light,
        size: Size(400, 840),
        scale: 1,
        reduced: false,
        amoled: false,
      ),
      (
        name: 'dark',
        brightness: Brightness.dark,
        size: Size(400, 840),
        scale: 1,
        reduced: false,
        amoled: false,
      ),
      (
        name: 'amoled-320-170-reduced',
        brightness: Brightness.dark,
        size: Size(320, 680),
        scale: 1.7,
        reduced: true,
        amoled: true,
      ),
    ];
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    const dashboard = HomeScreen();
    Future<void> open(_Mode mode) async {
      tester.view.physicalSize = mode.size;
      await tester.pumpWidget(
        RepaintBoundary(
          key: _frameKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: expressiveTheme(
              brightness: mode.brightness,
              amoled: mode.amoled,
            ),
            navigatorObservers: [homeReturnObserver],
            builder: (context, navigator) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(mode.scale),
                disableAnimations: mode.reduced,
              ),
              child: navigator!,
            ),
            home: dashboard,
          ),
        ),
      );
      await _idle(tester);
    }

    final hero = _key('expressive-vpn-button');
    final add = _key('servers-add');
    final sheet = _key('servers-import-sheet');
    final link = _key('servers-link-method');
    final submit = _key('servers-submit-link');
    final device = _key('settings-device');
    final appearance = _key('settings-appearance');
    final field = find.descendant(of: sheet, matching: find.byType(TextField));
    const draft = 'https://example.invalid/subscription';
    Future<void> tap(Finder target) async {
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target.hitTestable());
      await _idle(tester);
    }

    Future<void> openEditor(Finder target, Finder screen) async {
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target.hitTestable());
      await tester.pump();
      await tester.pump();
      // Like Settings search, this proves the canonical route without waiting
      // on async storage/template loading in the fake widget clock.
      expect(screen, findsOneWidget);
    }

    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await _idle(tester);
    }

    await open(modes.first);
    expect(hero.hitTestable(), findsOneWidget);
    // Primary empty-state action opens real Servers import, not native VPN.
    await tap(hero);
    expect(sheet, findsOneWidget);
    expect(tunnelCalls, isNot(contains('startVPN')));
    await tap(link);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(field, draft);
    await _idle(tester);
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    await back();
    expect(sheet, findsNothing);
    expect(add.hitTestable(), findsOneWidget);
    await tap(_tab(3));
    expect(device.hitTestable(), findsOneWidget);
    await tap(_tab(1));
    await tap(add);
    // Tab switching doesn't submit or silently discard what the user typed.
    expect(tester.widget<TextField>(field).controller!.text, draft);
    await back();
    await back();
    expect(hero.hitTestable(), findsOneWidget);

    for (final mode in modes) {
      await open(mode);
      final scheme = Theme.of(tester.element(hero)).colorScheme;
      expect(scheme.brightness, mode.brightness, reason: mode.name);
      if (mode.amoled) expect(scheme.surface, Colors.black);
      expect(find.byType(Drawer), findsNothing);
      expect(_tab(3), findsOneWidget);
      for (var index = 0; index < 4; index++) {
        final tab = _tab(index);
        expect(tab.hitTestable(), findsOneWidget);
        final rect = tester.getRect(tab);
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.bottom, lessThanOrEqualTo(mode.size.height - 24));
      }
      await _saveFrame(tester, '${mode.name}-home');
      await tap(_tab(1));
      expect(add.hitTestable(), findsOneWidget);
      expect(hero.hitTestable(), findsNothing);
      await _saveFrame(tester, '${mode.name}-servers');
      await tap(_tab(2));
      expect(_key('routes-workspace').hitTestable(), findsOneWidget);
      expect(_key('routes-mode').hitTestable(), findsOneWidget);
      await _saveFrame(tester, '${mode.name}-routes');
      await tap(_tab(3));
      expect(appearance.hitTestable(), findsOneWidget);
      expect(add.hitTestable(), findsNothing);
      await _saveFrame(tester, '${mode.name}-settings');
      await tap(device);
      expect(find.byType(DeviceIdentityScreen), findsOneWidget);
      expect(_key('device-import').hitTestable(), findsOneWidget);
      await _saveFrame(tester, '${mode.name}-device');
      await back();
      expect(device.hitTestable(), findsOneWidget);
      await back();
      expect(hero.hitTestable(), findsOneWidget);
    }
    await tap(_tab(2));
    await openEditor(_key('routes-mode'), find.byType(SettingsScreen));
    expect(find.byType(SettingsScreen), findsOneWidget);
    await back();
    expect(_key('routes-workspace').hitTestable(), findsOneWidget);
    await tester.ensureVisible(_key('routes-dns'));
    await _idle(tester);
    await openEditor(_key('routes-dns'), find.byType(RoutingScreen));
    final editor = tester.widget<RoutingScreen>(find.byType(RoutingScreen));
    expect(editor.initialTab, RoutingTab.dns);
    expect(find.descendant(of: find.byType(RoutingScreen), matching: find.text(getLocalText.s('DNS'))), findsOneWidget, reason: 'workspace destination is a focused editor, not another navigation hierarchy');
    await back();
    expect(_key('routes-workspace').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _idle(tester);
  });
}
