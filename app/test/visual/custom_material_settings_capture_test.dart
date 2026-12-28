import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/settings_hub_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import '../support/android_tonal_palette_fixture.dart';

void main() {
  final output = Platform.environment['MONETBOX_CUSTOM_MATERIAL_CAPTURE'];
  testWidgets('capture real localized custom Material settings', (
    tester,
  ) async {
    if (output == null) return;
    final root = Directory(output)..createSync(recursive: true);
    final tmp = Directory.systemTemp.createTempSync('custom-material-settings');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => tmp.path,
    );
    SettingsStorage.resetCacheForTesting();
    final home = HomeController();
    final subscriptions = SubscriptionController();
    final updater = AutoUpdater(subscriptions);
    addTearDown(() {
      home.dispose();
      subscriptions.dispose();
      updater.dispose();
      SettingsStorage.resetCacheForTesting();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        paths,
        null,
      );
      tmp.deleteSync(recursive: true);
    });
    await tester.runAsync(() async {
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
      await LocaleController.I.bootstrap('ru');
      await SettingsStorage.getVpnMode();
    });
    addTearDown(() => LocaleController.I.bootstrap('en'));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const frame = ValueKey('custom-material-frame');
    for (final mode in [
      (
        name: 'dark',
        size: const Size(400, 840),
        scale: 1.0,
        brightness: Brightness.dark,
        amoled: false,
      ),
      (
        name: 'light',
        size: const Size(400, 840),
        scale: 1.0,
        brightness: Brightness.light,
        amoled: false,
      ),
      (
        name: 'monet-ocean',
        size: const Size(400, 840),
        scale: 1.0,
        brightness: Brightness.dark,
        amoled: false,
      ),
      (
        name: 'amoled-compact',
        size: const Size(320, 680),
        scale: 1.7,
        brightness: Brightness.dark,
        amoled: true,
      ),
    ]) {
      tester.view.physicalSize = mode.size;
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(
            brightness: mode.brightness,
            amoled: mode.amoled,
            palettes: mode.name == 'monet-ocean'
                ? androidTonalPaletteFixture(const Color(0xff275e96))
                : null,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(mode.scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: RepaintBoundary(
            key: frame,
            child: ExpressiveHomeTabs(
              selectedIndex: 2,
              onSelect: (_) {},
              pages: [
                const SizedBox.shrink(),
                const SizedBox.shrink(),
                ExpressiveSettingsScreen(
                  controller: home,
                  subController: subscriptions,
                  autoUpdater: updater,
                  buildRouteScreen: (_) => null,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(frame),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          File('${root.path}/${mode.name}-settings.png').writeAsBytesSync(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        } finally {
          image.dispose();
        }
      });
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
