// ignore_for_file: depend_on_referenced_packages

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/home/widgets/traffic_bar.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/ui/theme/client_design_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

final _capture = Platform.environment['MONETBOX_HOME_CAPTURE'] ?? '';
const _frameKey = ValueKey('approved-home-render-root');
const _routeKey = ValueKey('approved-home-real-route');
const _heroKey = ValueKey('expressive-vpn-button');
const _modeKey = ValueKey('traffic-bar-mode-zone');
const _statsKey = ValueKey('traffic-bar-stats-zone');

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';

  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';
}

Future<void> _frame(WidgetTester tester, String name) async {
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

typedef _Frame = ({
  String name,
  Size viewport,
  double scale,
  Brightness brightness,
  bool amoled,
  bool connected,
});

void main() {
  for (final fullShell in [false, true]) {
    testWidgets(
      'approved populated Home surfaces: real controls, RU layout and frames${fullShell ? ' with dock' : ''}',
      (tester) async {
        final temp = Directory.systemTemp.createTempSync(
          'monetbox_home_visual_',
        );
        final oldPaths = PathProviderPlatform.instance;
        final messenger = tester.binding.defaultBinaryMessenger;
        const methods = MethodChannel('com.leadaxe.lxbox/methods');
        const ccStatus = MethodChannel('lxbox/cc/status');
        const ccGroups = MethodChannel('lxbox/cc/groups');
        final callbacks = <String>[];
        final home = HomeController();
        addTearDown(home.dispose);
        addTearDown(tester.view.reset);
        addTearDown(() {
          PathProviderPlatform.instance = oldPaths;
          SettingsStorage.resetCacheForTesting();
          LocaleController.I.resetForTesting();
          for (final channel in [methods, ccStatus, ccGroups]) {
            messenger.setMockMethodCallHandler(channel, null);
          }
          temp.deleteSync(recursive: true);
        });
        Directory('${temp.path}/docs').createSync();
        Directory('${temp.path}/support').createSync();
        PathProviderPlatform.instance = _LocalPaths(temp.path);
        SettingsStorage.resetCacheForTesting();
        // Never connect a VPN or probe an external server. This fixture captures
        // real widgets with a synthetic local snapshot and controlled IO.
        for (final channel in [methods, ccStatus, ccGroups]) {
          messenger.setMockMethodCallHandler(channel, (_) async => null);
        }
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
          // Widget tests omit the SDK icon font by default. For captures load
          // the actual Flutter glyphs, not test-font placeholder squares.
          if (_capture.isNotEmpty) {
            final root = Platform.environment['FLUTTER_ROOT'];
            if (root == null) {
              throw StateError('FLUTTER_ROOT required for captures');
            }
            final icons = FontLoader('MaterialIcons');
            icons.addFont(
              Future.value(
                ByteData.sublistView(
                  File(
                    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
                  ).readAsBytesSync(),
                ),
              ),
            );
            await icons.load();
          }
          await LocaleController.I.bootstrap('ru');
          await SettingsStorage.setHomeShowSpeed(true);
        });

        final frames = <_Frame>[
          (
            name: 'light-connected',
            viewport: const Size(400, 840),
            scale: 1,
            brightness: Brightness.light,
            amoled: false,
            connected: true,
          ),
          (
            name: 'dark-connected',
            viewport: const Size(400, 840),
            scale: 1,
            brightness: Brightness.dark,
            amoled: false,
            connected: true,
          ),
          (
            name: 'light-disconnected',
            viewport: const Size(400, 840),
            scale: 1,
            brightness: Brightness.light,
            amoled: false,
            connected: false,
          ),
          (
            name: 'amoled-narrow',
            viewport: const Size(320, 680),
            scale: 1.7,
            brightness: Brightness.dark,
            amoled: true,
            connected: true,
          ),
          (
            name: 'landscape',
            viewport: const Size(840, 360),
            scale: 1.7,
            brightness: Brightness.dark,
            amoled: false,
            connected: true,
          ),
        ];
        for (final design in [
          HomeDesign.editorial,
          HomeDesign.instrument,
          HomeDesign.mosaic,
        ]) {
          for (final frame in frames) {
            tester.view.physicalSize = frame.viewport;
            tester.view.devicePixelRatio = 1;
            final base = expressiveTheme(
              brightness: frame.brightness,
              amoled: frame.amoled,
            );
            final state = HomeState(
              tunnel: frame.connected
                  ? TunnelStatus.connected
                  : TunnelStatus.disconnected,
              activeInGroup: 'Synthetic route',
              connectedSince: frame.connected
                  ? DateTime.now().subtract(
                      const Duration(minutes: 24, seconds: 18),
                    )
                  : null,
              traffic: const TrafficSnapshot(
                downloadTotal: 128000000,
                uploadTotal: 14000000,
                downloadSpeed: 12800000,
                uploadSpeed: 1400000,
              ),
            );
            final dashboard = VpnDashboardView(
              state: state,
              onToggle: () => callbacks.add('legacy'),
              onHeroAction: (action, _) => callbacks.add(action.name),
              headerAction: IconButton(
                tooltip: 'Режим маршрутизации',
                onPressed: () => callbacks.add('routing-mode'),
                icon: const Icon(Icons.alt_route_rounded),
              ),
              route: ActiveRouteCard(
                key: _routeKey,
                nodeName: 'Швейцария',
                subscriptionName: 'Личная подписка',
                latency: 48,
                showLatency: true,
                onSelect: () => callbacks.add('route'),
                onPing: () => callbacks.add('ping'),
              ),
              traffic: frame.connected
                  ? TrafficBar(
                      state: state,
                      controller: home,
                      showDetails: false,
                    )
                  : null,
            );
            await tester.pumpWidget(
              MaterialApp(
                key: ValueKey('${design.name}-${frame.name}-$fullShell'),
                locale: const Locale('ru'),
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: LocaleController.supportedLocales,
                theme: projectClientDesign(base, design),
                builder: (context, navigator) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(frame.scale),
                  ),
                  child: navigator!,
                ),
                home: RepaintBoundary(
                  key: _frameKey,
                  child: fullShell
                      ? ExpressiveHomeTabs(
                          selectedIndex: 0,
                          onSelect: (index) => callbacks.add('dock:$index'),
                          pages: [
                            dashboard,
                            const SizedBox.shrink(),
                            const SizedBox.shrink(),
                            const SizedBox.shrink(),
                          ],
                        )
                      : Scaffold(body: dashboard),
                ),
              ),
            );
            // Allow just the local saved display preference to resolve.
            await tester.runAsync(() async {
              await Future<void>.delayed(const Duration(milliseconds: 25));
            });
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final title =
                '${design.name}-${frame.name}${fullShell ? '-full' : ''}';
            if (fullShell) {
              for (var index = 0; index < 4; index++) {
                final target = find.byKey(ValueKey('home-tab-$index'));
                expect(target.hitTestable(), findsOneWidget, reason: title);
                expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
                expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
              }
            }
            await _frame(tester, title);
            final hero = find.byKey(_heroKey);
            final route = find.byKey(_routeKey);
            expect(hero, findsOneWidget);
            expect(route, findsOneWidget);
            await tester.ensureVisible(hero);
            await tester.pumpAndSettle();
            expect(tester.getSize(hero).width, greaterThanOrEqualTo(48));
            expect(tester.getSize(hero).height, greaterThanOrEqualTo(48));
            if (fullShell && frame.viewport.height == 360) {
              final caption = find.descendant(
                of: hero,
                matching: find.text(getLocalText.s('Disconnect')),
              );
              expect(caption, findsOneWidget);
              await tester.ensureVisible(caption);
              await tester.pumpAndSettle();
              final point = tester.getCenter(caption);
              final dock = find.byKey(const ValueKey('home-floating-dock'));
              expect(point.dy, lessThan(tester.getTopLeft(dock).dy));
              await _frame(tester, '$title-action');
              await tester.tapAt(point);
              await tester.pumpAndSettle();
              expect(callbacks, [ThemeFeedbackAction.homeDisconnect.name]);
              callbacks.clear();
            }
            await tester.ensureVisible(route);
            await tester.pumpAndSettle();
            expect(route.hitTestable(), findsOneWidget);
            if (frame.connected) {
              final mode = find.byKey(_modeKey);
              final stats = find.byKey(_statsKey);
              expect(mode, findsOneWidget);
              expect(stats, findsOneWidget);
              expect(
                find.text(state.traffic.downloadSpeedFormatted),
                findsOneWidget,
              );
              expect(
                find.text(state.traffic.uploadSpeedFormatted),
                findsOneWidget,
              );
              await tester.ensureVisible(stats);
              await tester.pumpAndSettle();
              expect(stats.hitTestable(), findsOneWidget);
              if (frame.scale > 1) {
                await _frame(tester, '$title-details');
              }
            }
            expect(callbacks, isEmpty);
            expect(tester.takeException(), isNull);
          }
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
