import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/screens/routes_workspace_screen.dart';
import 'package:lxbox/screens/settings_hub_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  const designs = [
    HomeDesign.editorial,
    HomeDesign.compact,
    HomeDesign.instrument,
    HomeDesign.mosaic,
    HomeDesign.prism,
    HomeDesign.obsidian,
  ];
  setUpAll(() async {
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
  });
  tearDown(() => LocaleController.I.resetForTesting());
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget app(HomeDesign design, Widget child) {
    final theme = expressiveTheme(brightness: Brightness.dark, amoled: true);
    return MaterialApp(
      theme: theme.copyWith(
        extensions: [...theme.extensions.values, ClientDesign(design)],
      ),
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.7),
          disableAnimations: true,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: navigator!,
        ),
      ),
      home: child,
    );
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  Finder arrow(Finder row) => find.descendant(
    of: row,
    matching: find.byIcon(Icons.chevron_right_rounded),
  );
  void inline(WidgetTester tester, Finder row) {
    expect(row, findsOneWidget);
    expect(arrow(row), findsOneWidget);
    expect(
      tester.getCenter(arrow(row)).dy,
      closeTo(tester.getCenter(row).dy, 1),
      reason: 'decorative chevron should not consume a separate line',
    );
    expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
  }

  testWidgets('actual Routes decorative chevrons keep inline when words fit', (
    tester,
  ) async {
    phone(tester);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    final opened = <RoutesWorkspaceTarget>[];
    for (final design in designs) {
      final before = opened.length;
      await tester.pumpWidget(
        app(
          design,
          Scaffold(
            body: ListView(
              children: [
                RoutesWorkspaceContent(
                  modeLabel: 'Только VPN',
                  onOpen: opened.add,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mode = key('routes-mode');
      inline(tester, mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      expect(opened.sublist(before), [RoutesWorkspaceTarget.mode]);
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
    'actual Settings retains compact Russian nav rows and opens device once',
    (tester) async {
      phone(tester);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      final controller = HomeController();
      final subscriptions = SubscriptionController();
      final updater = AutoUpdater(subscriptions);
      addTearDown(controller.dispose);
      addTearDown(subscriptions.dispose);
      addTearDown(updater.dispose);
      final readingPositions = <HomeDesign, double>{};
      for (final design in designs) {
        await tester.pumpWidget(
          app(
            design,
            ExpressiveSettingsScreen(
              controller: controller,
              subController: subscriptions,
              autoUpdater: updater,
              buildRouteScreen: (_) => null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        expect(
          position.pixels,
          closeTo(readingPositions[design.canonical] ?? 0, .1),
          reason: 'Each canonical design remembers its own reading position',
        );
        // An alias restores the same design's saved scroll offset. A lazy
        // list may no longer mount its first section, so reveal it before
        // asserting the original compact navigation geometry.
        position.jumpTo(position.minScrollExtent);
        await tester.pumpAndSettle();
        final appearance = key('settings-appearance');
        inline(tester, appearance);
        expect(appearance.hitTestable(), findsOneWidget);
        final device = key('settings-device');
        inline(tester, device);
        await tester.ensureVisible(device);
        await tester.pumpAndSettle();
        expect(device.hitTestable(), findsOneWidget);
        await tester.tap(device);
        await tester.pumpAndSettle();
        expect(find.byType(DeviceIdentityScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(DeviceIdentityScreen), findsNothing);
        readingPositions[design.canonical] = position.pixels;
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('long words and interactive trailing controls retain reflow', (
    tester,
  ) async {
    phone(tester);
    var calls = 0;
    const long = 'Оченьдлинноенеразрывноеназваниеустройства';
    await tester.pumpWidget(
      app(
        HomeDesign.editorial,
        Scaffold(
          body: ListView(
            children: [
              Block(
                children: [
                  BlockRow(
                    key: const ValueKey('long'),
                    title: long,
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => calls++,
                  ),
                  BlockSwitchRow(
                    key: const ValueKey('switch'),
                    title: 'Раздельное туннелирование',
                    value: false,
                    onChanged: (_) => calls++,
                  ),
                  BlockRow(
                    key: const ValueKey('semantic'),
                    title: 'Status',
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      semanticLabel: 'Important',
                    ),
                    onTap: () => calls++,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(arrow(key('long'))).dy,
      greaterThan(tester.getBottomLeft(find.text(long)).dy),
    );
    expect(
      tester.getTopLeft(find.byType(Switch)).dy,
      greaterThan(
        tester.getBottomLeft(find.text('Раздельное туннелирование')).dy,
      ),
    );
    expect(
      tester.getTopLeft(arrow(key('semantic'))).dy,
      greaterThan(tester.getBottomLeft(find.text('Status')).dy),
    );
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
