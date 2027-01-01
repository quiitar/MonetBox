// ignore_for_file: depend_on_referenced_packages
@Timeout(Duration(seconds: 60))
library;

import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/ui/theme/client_design_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/screens/home/widgets/traffic_bar.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/stats_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;

// §800 — полоса трафика на главном: короткий тап по ↑/↓ переключает объём ↔
// скорость и Statistics не открывает; короткий тап по правой части
// (соединения, серверы) открывает Statistics, как до §800; долгий по ↑/↓ —
// тоже Statistics.

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  final String tempRoot;
  _FakePathProvider(this.tempRoot);
  @override
  Future<String?> getApplicationSupportPath() async => '$tempRoot/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$tempRoot/docs';
}

class _PushCounter extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('com.leadaxe.lxbox/methods');
  const ccStatus = MethodChannel('lxbox/cc/status');
  const ccGroups = MethodChannel('lxbox/cc/groups');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('traffic_bar_tap_');
    await Directory('${tempDir.path}/docs').create();
    await Directory('${tempDir.path}/support').create();
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    SettingsStorage.resetCacheForTesting();
    for (final ch in [methods, ccStatus, ccGroups]) {
      messenger.setMockMethodCallHandler(ch, (call) async => null);
    }
  });

  tearDown(() async {
    for (final ch in [methods, ccStatus, ccGroups]) {
      messenger.setMockMethodCallHandler(ch, null);
    }
    SettingsStorage.resetCacheForTesting();
    try {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    } on FileSystemException {
      // ignore
    }
  });

  Future<_PushCounter> pumpBar(
    WidgetTester tester,
    HomeController home, {
    bool compact = false,
    bool signal = false,
    Harness? feedbackHarness,
    HomeDesign? design,
  }) async {
    final observer = _PushCounter();
    final base = expressiveTheme(brightness: Brightness.light);
    final app = MaterialApp(
      theme: design == null
          ? null
          : base.copyWith(
              extensions: [...base.extensions.values, ClientDesign(design)],
            ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: LocaleController.supportedLocales,
      navigatorObservers: [observer],
      builder: (context, child) => !compact
          ? child!
          : MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.7)),
              child: child!,
            ),
      home: Scaffold(
        body: TrafficBar(
          state: HomeState(
            traffic: const TrafficSnapshot(
              uploadTotal: 2048,
              uploadSpeed: 512,
              activeConnections: 5,
              connectionsIn: 3,
              connectionsOut: 2,
            ),
          ),
          controller: home,
          showDetails: !compact,
          signal: signal,
        ),
      ),
    );
    await tester.pumpWidget(
      feedbackHarness == null
          ? app
          : ThemeFeedbackScope(
              dispatcher: feedbackHarness.dispatcher,
              refresh: (_) {},
              child: app,
            ),
    );
    await tester.pump();
    observer.pushes = 0; // начальный маршрут home не считаем
    return observer;
  }

  Future<void> closeAll(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('hidden traffic long press must not navigate', (tester) async {
    final home = HomeController();
    addTearDown(home.dispose);
    final observer = _PushCounter();
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [observer],
        home: StatefulBuilder(
          builder: (context, setState) => ExpressiveHomeTabs(
            selectedIndex: selected,
            onSelect: (i) => setState(() => selected = i),
            pages: [
              Center(
                child: TrafficBar(
                  state: HomeState(tunnel: TunnelStatus.connected),
                  controller: home,
                  showDetails: false,
                ),
              ),
              const SizedBox(),
              const SizedBox(),
              const SizedBox(),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    observer.pushes = 0;
    final p = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('traffic-bar-mode-zone'))),
      pointer: 1,
    );
    await tester.tap(find.byKey(const ValueKey('home-tab-3')), pointer: 2);
    await tester.pump(const Duration(milliseconds: 600));
    expect(observer.pushes, 0);
    await p.up();
    await closeAll(tester);
  });

  testWidgets('tap on ↑/↓ switches volume ↔ speed, Statistics stays closed', (
    tester,
  ) async {
    final home = HomeController();
    addTearDown(home.dispose);
    final observer = await pumpBar(tester, home);

    expect(find.text('2.0KB'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(find.text('512 B/s'), findsOneWidget);
    expect(find.text('2.0KB'), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_downward));
    await tester.pump();
    expect(find.text('2.0KB'), findsOneWidget);

    expect(observer.pushes, 0);
    expect(find.byType(StatsScreen), findsNothing);
    await closeAll(tester);
  });

  for (final signal in [false, true]) {
    testWidgets(
      'dashboard compact traffic at 320 dp / 1.7× keeps both actions (signal=$signal)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final home = HomeController();
        addTearDown(home.dispose);
        final observer = await pumpBar(
          tester,
          home,
          compact: true,
          signal: signal,
        );

        final down = find.byIcon(Icons.arrow_downward);
        final up = find.byIcon(Icons.arrow_upward);
        expect(
          tester.getRect(down).bottom,
          lessThan(tester.getRect(up).top),
          reason:
              'Accessible metric readings must not be squeezed side by side.',
        );
        expect(find.text('2.0 KB'), findsOneWidget);
        final mode = tester.getSemantics(
          find.bySemanticsLabel('Session total'),
        );
        expect(mode.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(mode.value, contains('Upload: 2.0 KB'));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.arrow_downward));
        await tester.pump();
        expect(find.text('512 B/s'), findsOneWidget);
        final speed = tester.getSemantics(
          find.bySemanticsLabel('Transfer rate'),
        );
        expect(speed.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(speed.value, contains('Upload: 512 B/s'));
        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump();
        expect(find.text('2.0 KB'), findsOneWidget);
        expect(observer.pushes, 0);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('traffic-bar-stats-zone')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(observer.pushes, 1);
        expect(find.byType(StatsScreen), findsOneWidget);
        final exception = tester.takeException();
        expect(
          exception,
          isNull,
          reason: exception is FlutterError
              ? exception.toDiagnosticsNode().toStringDeep()
              : null,
        );
        await closeAll(tester);
      },
    );
  }

  for (final design in [
    HomeDesign.editorial,
    HomeDesign.instrument,
    HomeDesign.mosaic,
  ]) {
    testWidgets(
      '${design.name} telemetry renders actual two metrics and retains independent actions',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final home = HomeController();
        addTearDown(home.dispose);
        final observer = await pumpBar(
          tester,
          home,
          compact: true,
          design: design,
        );
        final down = find.byKey(ValueKey('traffic-download-${design.name}'));
        final up = find.byKey(ValueKey('traffic-upload-${design.name}'));
        final mode = find.byKey(const ValueKey('traffic-bar-mode-zone'));
        final stats = find.byKey(const ValueKey('traffic-bar-stats-zone'));
        expect(down, findsOneWidget);
        expect(up, findsOneWidget);
        expect(
          find.descendant(of: up, matching: find.text('2.0 KB')),
          findsOneWidget,
        );
        expect(
          tester.getRect(down).bottom,
          lessThanOrEqualTo(tester.getRect(up).top),
        );
        if (design == HomeDesign.mosaic) {
          final caption = find.descendant(
            of: mode,
            matching: find.text('Session total'),
          );
          expect(
            tester.getRect(caption).left,
            greaterThanOrEqualTo(tester.getRect(mode).left + 6),
          );
          expect(
            tester.getRect(caption).top,
            greaterThanOrEqualTo(tester.getRect(mode).top + 6),
          );
        }

        for (final finder in [mode, stats]) {
          expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        }
        final semantics = tester.getSemantics(
          find.bySemanticsLabel('Session total'),
        );
        expect(semantics.value, contains('Upload: 2.0 KB'));
        expect(
          semantics.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );
        await tester.tap(up);
        await tester.pump();
        expect(
          find.descendant(of: up, matching: find.text('512 B/s')),
          findsOneWidget,
        );
        expect(observer.pushes, 0);
        await tester.tap(stats);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(observer.pushes, 1);
        expect(find.byType(StatsScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await closeAll(tester);
      },
    );
  }

  for (final design in [
    HomeDesign.editorial,
    HomeDesign.instrument,
    HomeDesign.mosaic,
  ]) {
    testWidgets('${design.name}: projected large counters keep whole numbers', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(366, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final home = HomeController();
      addTearDown(home.dispose);
      await tester.runAsync(() async {
        final loader = FontLoader('Onest');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          loader.addFont(
            Future.value(
              ByteData.sublistView(
                File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
              ),
            ),
          );
        }
        await loader.load();
        await SettingsStorage.setHomeShowSpeed(false);
      });
      Widget dashboard(int total) => MaterialApp(
        theme: projectClientDesign(
          expressiveTheme(brightness: Brightness.light),
          design,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.375),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            // The Home composition reserves the same 16dp on each side.
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TrafficBar(
              state: HomeState(
                tunnel: TunnelStatus.connected,
                traffic: TrafficSnapshot(
                  downloadTotal: total,
                  uploadTotal: 1024,
                ),
              ),
              controller: home,
              showDetails: false,
            ),
          ),
        ),
      );
      final down = find.byKey(ValueKey('traffic-download-${design.name}'));
      final up = find.byKey(ValueKey('traffic-upload-${design.name}'));
      await tester.pumpWidget(dashboard(1024));
      await tester.pumpAndSettle();
      if (design != HomeDesign.instrument) {
        expect(
          tester.getRect(down).top,
          tester.getRect(up).top,
          reason: 'Compact numbers preserve the approved two-column layout.',
        );
      }
      await tester.pumpWidget(dashboard(1000 * 1024 * 1024 * 1024));
      await tester.pumpAndSettle();
      final total = find.text('1000.00 GB');
      expect(total, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(total);
      expect(paragraph.textScaler.scale(16), 22);
      expect(
        paragraph.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(paragraph.size.width + .5),
        reason: 'One formatted total must never break inside its number.',
      );
      final numberBoxes = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 7),
      );
      expect(numberBoxes, isNotEmpty);
      expect(
        numberBoxes.map((box) => box.top).toSet(),
        hasLength(1),
        reason: 'The digits themselves must remain on one visual line.',
      );
      expect(
        tester.getRect(down).bottom,
        lessThanOrEqualTo(tester.getRect(up).top),
        reason: 'Use the roomier stacked layout only when required.',
      );
      expect(tester.takeException(), isNull);
      await closeAll(tester);
    });
  }

  testWidgets('Forma projected speed samples keep a stable metric layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(366, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final home = HomeController();
    addTearDown(home.dispose);
    await tester.runAsync(() async {
      final loader = FontLoader('Onest');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(
          Future.value(
            ByteData.sublistView(
              File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
            ),
          ),
        );
      }
      await loader.load();
      await SettingsStorage.setHomeShowSpeed(false);
    });
    Widget dashboard(TrafficSnapshot sample, double scale) => MaterialApp(
      theme: projectClientDesign(
        expressiveTheme(brightness: Brightness.light),
        HomeDesign.mosaic,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TrafficBar(
            state: HomeState(tunnel: TunnelStatus.connected, traffic: sample),
            controller: home,
            showDetails: false,
          ),
        ),
      ),
    );
    final down = find.byKey(const ValueKey('traffic-download-mosaic'));
    final up = find.byKey(const ValueKey('traffic-upload-mosaic'));
    final mode = find.byKey(const ValueKey('traffic-bar-mode-zone'));
    await tester.pumpWidget(dashboard(const TrafficSnapshot(), 1.375));
    await tester.pumpAndSettle();
    await tester.tap(mode);
    await tester.pumpAndSettle();
    expect(find.text('0 B/s'), findsNWidgets(2));
    const speeds = [
      999 * 1024,
      1000 * 1024,
      1024 * 1024 - 1,
      1024 * 1024,
      1000 * 1024,
      999 * 1024,
    ];
    for (final (width, scale) in [(366.0, 1.375), (400.0, 1.0)]) {
      tester.view.physicalSize = Size(width, 680);
      final layouts = <bool>[];
      for (final speed in speeds) {
        final sample = TrafficSnapshot(downloadSpeed: speed);
        await tester.pumpWidget(dashboard(sample, scale));
        await tester.pumpAndSettle();
        expect(find.text(sample.downloadSpeedFormatted), findsOneWidget);
        layouts.add(tester.getRect(down).bottom <= tester.getRect(up).top);
      }
      expect(
        layouts.toSet(),
        hasLength(1),
        reason:
            'Speed samples must not alternate layouts: $width / $scale $layouts',
      );
      if (width == 400) expect(layouts.first, isFalse);
    }
    expect(tester.takeException(), isNull);
    await closeAll(tester);
  });

  for (final icon in [Icons.link, Icons.dns_outlined]) {
    testWidgets('tap on the $icon counter opens Statistics, mode unchanged', (
      tester,
    ) async {
      final home = HomeController();
      addTearDown(home.dispose);
      final observer = await pumpBar(tester, home);

      await tester.tap(find.byIcon(icon));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(observer.pushes, 1);
      expect(find.byType(StatsScreen), findsOneWidget);
      // Режим ↑/↓ не переключился: под Statistics полоса всё ещё в объёме.
      expect(find.text('2.0KB', skipOffstage: false), findsOneWidget);
      expect(find.text('512 B/s', skipOffstage: false), findsNothing);
      await closeAll(tester);
    });
  }

  testWidgets('tap on the empty right part of the bar opens Statistics', (
    tester,
  ) async {
    final home = HomeController();
    addTearDown(home.dispose);
    final observer = await pumpBar(tester, home);

    final zone = tester.getRect(
      find.byKey(const ValueKey('traffic-bar-stats-zone')),
    );
    await tester.tapAt(zone.centerRight - const Offset(4, 0));
    await tester.pump();
    expect(observer.pushes, 1);
    await closeAll(tester);
  });

  testWidgets('long press on ↑/↓ still opens Statistics', (tester) async {
    final home = HomeController();
    addTearDown(home.dispose);
    final observer = await pumpBar(tester, home);

    await tester.longPress(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(observer.pushes, 1);
    expect(find.text('2.0KB'), findsOneWidget);
    await closeAll(tester);
  });

  for (final compact in [true, false]) {
    for (final longPress in [true, false]) {
      testWidgets(
        'traffic feedback compact=$compact longPress=$longPress is accepted once',
        (tester) async {
          final harness = Harness()
            ..configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
          addTearDown(harness.dispatcher.dispose);
          final home = HomeController();
          addTearDown(home.dispose);
          final platformCalls = <MethodCall>[];
          messenger.setMockMethodCallHandler(SystemChannels.platform, (
            call,
          ) async {
            platformCalls.add(call);
            return null;
          });
          addTearDown(
            () => messenger.setMockMethodCallHandler(
              SystemChannels.platform,
              null,
            ),
          );
          final observer = await pumpBar(
            tester,
            home,
            compact: compact,
            feedbackHarness: harness,
          );
          final modeZone = find.byKey(const ValueKey('traffic-bar-mode-zone'));
          final gesture = await tester.startGesture(tester.getCenter(modeZone));
          await tester.pump();
          expect(harness.driver.calls, isEmpty);
          await gesture.cancel();
          await tester.pump();
          expect(harness.driver.calls, isEmpty);
          expect(observer.pushes, 0);

          await tester.tap(modeZone);
          await tester.pump();
          expect(find.text('512 B/s'), findsOneWidget);
          expect(observer.pushes, 0);
          expect(harness.driver.calls.map((d) => d.action), [
            ThemeFeedbackAction.homeGeneric,
          ]);
          harness.clock.advance(1000);
          if (longPress) {
            await tester.longPress(modeZone);
          } else {
            await tester.tap(
              find.byKey(const ValueKey('traffic-bar-stats-zone')),
            );
          }
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(observer.pushes, 1);
          expect(find.byType(StatsScreen), findsOneWidget);
          expect(harness.driver.calls.map((d) => d.action), [
            ThemeFeedbackAction.homeGeneric,
            ThemeFeedbackAction.homeTrafficDetails,
          ]);
          expect(
            platformCalls.where(
              (c) =>
                  c.method == 'SystemSound.play' ||
                  c.method == 'HapticFeedback.vibrate',
            ),
            isEmpty,
            reason:
                'theme-owned traffic controls cannot also play framework cues',
          );
          await closeAll(tester);
        },
        variant: const TargetPlatformVariant({TargetPlatform.android}),
      );
    }
  }

  testWidgets('unapproved compact traffic keeps one legacy Material click', (
    tester,
  ) async {
    final harness = Harness()
      ..configure(
        feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)),
        approved: false,
      );
    addTearDown(harness.dispatcher.dispose);
    final home = HomeController();
    addTearDown(home.dispose);
    final platformCalls = <MethodCall>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final observer = await pumpBar(
      tester,
      home,
      compact: true,
      feedbackHarness: harness,
    );
    await tester.tap(find.byKey(const ValueKey('traffic-bar-mode-zone')));
    await tester.pump();
    expect(observer.pushes, 0);
    expect(harness.driver.calls, isEmpty);
    expect(
      platformCalls.where((c) => c.method == 'SystemSound.play'),
      hasLength(1),
    );
    expect(find.text('512 B/s'), findsOneWidget);
    await closeAll(tester);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
