import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/screens/settings_hub_screen.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/services/version_info.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../support/secondary_compact_fixture.dart';

const _designs = [
  HomeDesign.editorial,
  HomeDesign.instrument,
  HomeDesign.mosaic,
];
const _destinations = [
  'settings-appearance',
  'settings-device',
  'settings-adapters',
  'settings-app-prefs',
  'settings-advanced',
  'settings-support-chats',
  'settings-about',
  'settings-updates',
];
const _frameKey = ValueKey('approved-settings-frame');
Finder _key(String key) => find.byKey(ValueKey(key));
final _appearance = _key('settings-appearance');
final _device = _key('settings-device');
final _adapters = _key('settings-adapters');
final _updates = _key('settings-updates');

class _Fixture {
  _Fixture() {
    updater = AutoUpdater(subscriptions);
  }
  final HomeController home = HomeController();
  final SubscriptionController subscriptions = SubscriptionController();
  late final AutoUpdater updater;

  void dispose() {
    updater.dispose();
    subscriptions.dispose();
    home.dispose();
  }

  Widget app(
    HomeDesign design, {
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool amoled = false,
    TextDirection direction = TextDirection.ltr,
    bool dock = false,
  }) {
    final theme = expressiveTheme(brightness: brightness, amoled: amoled);
    final hub = ExpressiveSettingsScreen(
      controller: home,
      subController: subscriptions,
      autoUpdater: updater,
      buildRouteScreen: (_) => null,
    );
    return MaterialApp(
      themeAnimationDuration: Duration.zero,
      theme: theme.copyWith(
        extensions: [...theme.extensions.values, ClientDesign(design)],
      ),
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(textDirection: direction, child: navigator!),
      ),
      home: RepaintBoundary(
        key: _frameKey,
        child: dock
            ? ExpressiveHomeTabs(
                selectedIndex: 3,
                onSelect: (_) {},
                pages: [
                  const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  hub,
                ],
              )
            : hub,
      ),
    );
  }
}

Future<_Fixture> _prepare(WidgetTester tester) async {
  await prepareCompactRu(tester);
  final fixture = _Fixture();
  addTearDown(fixture.dispose);
  final tmp = Directory.systemTemp.createTempSync('settings-design-ui');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    paths,
    (_) async => tmp.path,
  );
  SettingsStorage.resetCacheForTesting();
  final originalPackage = await tester.runAsync(() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (_) {
      return null;
    }
  });
  VersionInfo.I.resetForTesting();
  PackageInfo.setMockInitialValues(
    appName: 'MonetBox',
    packageName: 'com.leadaxe.lxbox',
    version: '2.27.6-rc.2',
    buildNumber: '22706022',
    buildSignature: '',
  );
  await tester.runAsync(() async {
    await VersionInfo.I.init();
    await SettingsStorage.getVpnMode();
  });
  addTearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    VersionInfo.I.resetForTesting();
    PackageInfo.setMockInitialValues(
      appName: originalPackage?.appName ?? '',
      packageName: originalPackage?.packageName ?? '',
      version: originalPackage?.version ?? '0.0.0',
      buildNumber: originalPackage?.buildNumber ?? '0',
      buildSignature: originalPackage?.buildSignature ?? '',
      installerStore: originalPackage?.installerStore,
      installTime: originalPackage?.installTime,
      updateTime: originalPackage?.updateTime,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null);
    tmp.deleteSync(recursive: true);
  });
  return fixture;
}

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    final scroll = tester
        .state<ScrollableState>(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        )
        .position;
    // The three layouts put the update panel in different positions. Begin
    // a search for an unbuilt target from the top, rather than only forward.
    scroll.jumpTo(scroll.minScrollExtent);
    await tester.pump();
  }
  await revealCompact(tester, target);
  expect(target.hitTestable(), findsOneWidget);
}

Future<void> _capture(WidgetTester tester, String name) async {
  final folder = Platform.environment['MONETBOX_SETTINGS_DESIGN_CAPTURE'];
  if (folder == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frameKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      Directory(folder).createSync(recursive: true);
      File('$folder/$name.png').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

void main() {
  testWidgets(
    'Atlas uses a flat editorial settings index, not framed islands',
    (tester) async {
      final fixture = await _prepare(tester);
      tester.view.physicalSize = const Size(400, 840);
      await tester.pumpWidget(fixture.app(HomeDesign.editorial));
      await _pump(tester);
      expect(find.text('ОСНОВНОЕ'), findsOneWidget);
      expect(find.text('Общие'), findsNothing);
      expect(
        find.ancestor(of: _appearance, matching: find.byType(Block)),
        findsNothing,
        reason:
            'Atlas navigation is a divider index rather than a section card',
      );
      expect(tester.getRect(_appearance).left, tester.getRect(_device).left);
      expect(
        tester.getRect(_device).top,
        greaterThan(tester.getRect(_appearance).bottom),
      );
      expect(tester.getSize(_appearance).height, greaterThanOrEqualTo(48));
      await tester.tap(_appearance);
      await _pump(tester);
      expect(find.byType(AppearanceTab), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _pump(tester);
    },
  );

  testWidgets('Пульт puts the installed release first and pairs real controls', (
    tester,
  ) async {
    final fixture = await _prepare(tester);
    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpWidget(fixture.app(HomeDesign.instrument));
    await _pump(tester);
    expect(_updates, findsOneWidget);
    expect(
      tester.getRect(_updates).bottom,
      lessThan(tester.getRect(_appearance).top),
    );
    expect(
      find.descendant(of: _updates, matching: find.text('v2.27.6-rc.2')),
      findsOneWidget,
    );
    expect(tester.getRect(_appearance).top, tester.getRect(_device).top);
    expect(
      tester
          .getTopLeft(
            find.descendant(
              of: _appearance,
              matching: find.text('Внешний вид'),
            ),
          )
          .dy,
      closeTo(
        tester
            .getTopLeft(
              find.descendant(
                of: _device,
                matching: find.text('Профиль устройства (HWID)'),
              ),
            )
            .dy,
        .1,
      ),
      reason:
          'Paired settings controls align headings below their original icons',
    );
    expect(
      tester.getRect(_appearance).right,
      lessThan(tester.getRect(_device).left),
    );
    expect(tester.getSize(_appearance).height, greaterThanOrEqualTo(112));
    expect(tester.getSize(_device).height, tester.getSize(_appearance).height);
    expect(
      find.descendant(
        of: _device,
        matching: find.byIcon(Icons.fingerprint_rounded),
      ),
      findsOneWidget,
    );
    await tester.tap(_device);
    await _pump(tester);
    expect(find.byType(DeviceIdentityScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester);
  });

  testWidgets(
    'Форма features appearance full width and pairs other destinations',
    (tester) async {
      final fixture = await _prepare(tester);
      tester.view.physicalSize = const Size(420, 900);
      await tester.pumpWidget(fixture.app(HomeDesign.mosaic));
      await _pump(tester);
      expect(
        tester.getSize(_appearance).width,
        greaterThan(tester.getSize(_device).width * 1.8),
      );
      expect(tester.getSize(_appearance).height, greaterThanOrEqualTo(120));
      expect(
        tester.getRect(_appearance).bottom,
        lessThan(tester.getRect(_device).top),
      );
      expect(tester.getRect(_device).top, tester.getRect(_adapters).top);
      expect(
        tester
            .getTopLeft(
              find.descendant(
                of: _device,
                matching: find.text('Профиль устройства (HWID)'),
              ),
            )
            .dy,
        closeTo(
          tester
              .getTopLeft(
                find.descendant(
                  of: _adapters,
                  matching: find.text('Адаптеры сообщества'),
                ),
              )
              .dy,
          .1,
        ),
      );
      expect(
        tester.getRect(_device).right,
        lessThan(tester.getRect(_adapters).left),
      );
      expect(
        find.descendant(
          of: _appearance,
          matching: find.byIcon(Icons.palette_outlined),
        ),
        findsOneWidget,
      );
      await tester.tap(_appearance);
      await _pump(tester);
      expect(find.byType(AppearanceTab), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _pump(tester);
    },
  );

  testWidgets('a new design opens its own settings scroll position', (
    tester,
  ) async {
    final fixture = await _prepare(tester);
    await tester.pumpWidget(fixture.app(HomeDesign.editorial, scale: 1.7));
    await _pump(tester);
    await _reveal(tester, _key('settings-about'));
    expect(_appearance.hitTestable(), findsNothing);
    await tester.pumpWidget(fixture.app(HomeDesign.instrument, scale: 1.7));
    await _pump(tester);
    expect(_updates.hitTestable(), findsOneWidget);
    expect(_appearance, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester);
  });

  testWidgets(
    'all approved settings designs reflow full labels and preserve search and destinations',
    (tester) async {
      final fixture = await _prepare(tester);
      for (final design in _designs) {
        for (final direction in TextDirection.values) {
          await tester.pumpWidget(
            fixture.app(
              design,
              scale: 1.7,
              brightness: Brightness.dark,
              amoled: true,
              direction: direction,
            ),
          );
          await _pump(tester);
          for (final key in _destinations) {
            final dest = _key(key);
            await _reveal(tester, dest);
            final rect = tester.getRect(dest);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(320));
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
            for (final paragraph
                in find
                    .descendant(of: dest, matching: find.byType(RichText))
                    .evaluate()) {
              final render = paragraph.renderObject;
              if (render is RenderParagraph) {
                expect(render.didExceedMaxLines, isFalse);
              }
            }
          }
          await tester.tap(_key('settings-search'));
          await _pump(tester);
          final field = _key('settings-search-input');
          await tester.enterText(field, 'Внешний вид');
          await _pump(tester);
          await _reveal(tester, _appearance);
          await tester.tap(_appearance);
          await _pump(tester);
          expect(find.byType(AppearanceTab), findsOneWidget);
          await tester.binding.handlePopRoute();
          await _pump(tester);
          expect(
            tester.widget<TextField>(field).controller!.text,
            'Внешний вид',
          );
          expect(_appearance.hitTestable(), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
          await _pump(tester);
        }
      }
    },
  );

  testWidgets('capture settings with real fonts, content and dock', (
    tester,
  ) async {
    if (Platform.environment['MONETBOX_SETTINGS_DESIGN_CAPTURE'] == null) {
      return;
    }
    final fixture = await _prepare(tester);
    await tester.runAsync(() async {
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
    });
    for (final design in _designs) {
      for (final mode in [
        (
          name: 'light',
          size: const Size(400, 840),
          scale: 1.0,
          brightness: Brightness.light,
          amoled: false,
        ),
        (
          name: 'dark',
          size: const Size(400, 840),
          scale: 1.0,
          brightness: Brightness.dark,
          amoled: false,
        ),
        (
          name: 'compact-amoled',
          size: const Size(320, 680),
          scale: 1.7,
          brightness: Brightness.dark,
          amoled: true,
        ),
        (
          name: 'landscape',
          size: const Size(840, 360),
          scale: 1.7,
          brightness: Brightness.light,
          amoled: false,
        ),
      ]) {
        tester.view.physicalSize = mode.size;
        await tester.pumpWidget(
          fixture.app(
            design,
            scale: mode.scale,
            brightness: mode.brightness,
            amoled: mode.amoled,
            dock: true,
          ),
        );
        await _pump(tester);
        await _capture(tester, '${design.name}-${mode.name}');
        // The entire landing must remain accessible, not just the first frame.
        for (final key in _destinations) {
          await _reveal(tester, _key(key));
        }
        await _reveal(tester, _key('settings-about'));
        await _capture(tester, '${design.name}-${mode.name}-lower');
        await tester.pumpWidget(const SizedBox());
        await _pump(tester);
      }
    }
  });
}
