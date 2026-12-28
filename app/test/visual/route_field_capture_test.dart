import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/home/widgets/traffic_bar.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

import '../support/android_tonal_palette_fixture.dart';
import 'package:lxbox/vpn/platform_channels.dart';

/// Opt-in actual Flutter fixture, no real VPN, subscriptions or network.
void main() {
  final output = Platform.environment['MONETBOX_ROUTE_FIELD_CAPTURE'];
  testWidgets('capture Route Field actual dashboard states', (tester) async {
    if (output == null) return;
    final root = Directory(output)..createSync(recursive: true);
    final tmp = Directory.systemTemp.createTempSync('route-field-capture');
    final messenger = tester.binding.defaultBinaryMessenger;
    const fakeChannels = [
      MethodChannel('plugins.flutter.io/path_provider'),
      MethodChannel(PlatformChannels.methods),
      MethodChannel(PlatformChannels.statusEvents),
    ];
    for (final channel in fakeChannels) {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => channel == fakeChannels.first ? tmp.path : null,
      );
    }
    SettingsStorage.resetCacheForTesting();
    final home = HomeController();
    addTearDown(() {
      home.dispose();
      SettingsStorage.resetCacheForTesting();
      for (final c in fakeChannels) {
        messenger.setMockMethodCallHandler(c, null);
      }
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
      await SettingsStorage.getHomeShowSpeed();
    });
    addTearDown(() => LocaleController.I.bootstrap('en'));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const key = ValueKey('route-field-capture');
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
        size: const Size(320, 620),
        scale: 1.7,
        brightness: Brightness.dark,
        amoled: true,
      ),
    ]) {
      tester.view.physicalSize = mode.size;
      for (final tunnel in [
        TunnelStatus.disconnected,
        TunnelStatus.connected,
        TunnelStatus.connecting,
      ]) {
        final connected = tunnel.isUp;
        final state = HomeState(
          tunnel: tunnel,
          connectedSince: connected
              ? DateTime.now().subtract(
                  const Duration(minutes: 12, seconds: 49),
                )
              : null,
          activeInGroup: connected ? 'Tallinn' : null,
          traffic: const TrafficSnapshot(
            uploadTotal: 58000000,
            downloadTotal: 304000000,
          ),
        );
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
              key: key,
              child: ExpressiveHomeTabs(
                selectedIndex: 0,
                onSelect: (_) {},
                pages: [
                  VpnDashboardView(
                    state: state,
                    onToggle: () {},
                    headerAction: ExpressiveIconButton(
                      icon: const Icon(Icons.alt_route_rounded),
                      onPressed: () {},
                    ),
                    route: ActiveRouteCard(
                      nodeName: connected
                          ? 'Tallinn'
                          : getLocalText.s('Browse servers'),
                      subscriptionName: connected
                          ? 'Forward VPN'
                          : getLocalText.s('No active route'),
                      latency: connected ? 27 : null,
                      automatic: connected,
                      onSelect: () {},
                    ),
                    traffic: connected
                        ? TrafficBar(
                            state: state,
                            controller: home,
                            showDetails: false,
                          )
                        : null,
                  ),
                  const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(key),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            File(
              '${root.path}/${mode.name}-${tunnel.name}.png',
            ).writeAsBytesSync(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
          } finally {
            image.dispose();
          }
        });
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
