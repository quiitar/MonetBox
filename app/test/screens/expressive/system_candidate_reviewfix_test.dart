import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderDecoratedBox, RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/changelog_screen.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/screens/settings_hub_screen.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  for (final (width, scale) in [(400.0, 1.0), (320.0, 1.7)]) {
    testWidgets(
      'Home updates the actual platform status bar at $width dp / $scale scale',
      (tester) async {
        tester.view.physicalSize = Size(width, 680);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);

        Widget app(ThemeData theme, Widget screen) => MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: screen,
        );
        final light = expressiveTheme(brightness: Brightness.light);
        final dark = expressiveTheme(brightness: Brightness.dark, amoled: true);

        // Enter Home from a light surface with dark system icons. The actual
        // RenderView samples its status inset, rather than merely finding an
        // annotation somewhere inside the safe area.
        await tester.pumpWidget(
          app(light, Scaffold(appBar: AppBar(title: const Text('Previous')))),
        );
        await tester.pumpAndSettle();
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          Brightness.dark,
        );

        Widget dashboard() => ExpressiveHomeTabs(
          selectedIndex: 0,
          onSelect: (_) {},
          pages: [
            VpnDashboardView(
              state: HomeState(),
              onToggle: () {},
              headerAction: ExpressiveIconButton(
                icon: const Icon(Icons.alt_route_rounded),
                onPressed: () {},
              ),
              route: const ActiveRouteCard(nodeName: 'Tallinn'),
            ),
            const SizedBox.shrink(),
            const SizedBox.shrink(),
          ],
        );

        await tester.pumpWidget(app(dark, dashboard()));
        await tester.pump();
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          Brightness.light,
        );
        expect(SystemChrome.latestStyle?.statusBarBrightness, Brightness.dark);
        expect(SystemChrome.latestStyle?.statusBarColor, Colors.transparent);
        await tester.pumpWidget(app(light, dashboard()));
        await tester.pump();
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          Brightness.dark,
        );
        expect(SystemChrome.latestStyle?.statusBarBrightness, Brightness.light);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('source card remains readable on every atomic palette frame', (
    tester,
  ) async {
    const label = 'Contrast fixture';
    final entry = SubscriptionEntry(
      list: SubscriptionServers(
        id: 'contrast',
        name: label,
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: 'https://example.invalid/sub',
      ),
      nodeCount: 1,
    );
    final controller = SubscriptionController()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    final light = expressiveTheme(brightness: Brightness.light);
    final dark = expressiveTheme(brightness: Brightness.dark);
    final black = expressiveTheme(brightness: Brightness.dark, amoled: true);
    const highlight = .6;

    Widget app(ThemeData theme) => MaterialApp(
      theme: theme,
      themeAnimationDuration: Duration.zero,
      home: Scaffold(
        body: SubscriptionEntryTile(
          entry: entry,
          subController: controller,
          highlight: highlight,
          onToggle: () {},
          onLaunchUrl: (_) {},
          onTap: (_) {},
          onLongPress: (_) {},
        ),
      ),
    );

    final card = find.byKey(const ValueKey('subscription-card-contrast'));
    final decor = find
        .descendant(of: card, matching: find.byType(DecoratedBox))
        .first;
    await tester.pumpWidget(app(light));
    await tester.pumpAndSettle();
    for (final theme in [dark, black, light]) {
      await tester.pumpWidget(app(theme));
      final expected = Color.lerp(
        theme.colorScheme.surfaceContainerLow,
        theme.colorScheme.primaryContainer,
        highlight * .6,
      );
      for (var frame = 0; frame < 5; frame++) {
        final box = tester.renderObject<RenderDecoratedBox>(decor);
        final background = (box.decoration as BoxDecoration).color!;
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        final ink = paragraph.text.style!.color!;
        expect(
          ExpressiveMotion.contrastRatio(background, ink),
          greaterThanOrEqualTo(4.5),
          reason: 'actual painted source card, frame $frame',
        );
        expect(background, expected);
        await tester.pump(const Duration(milliseconds: 42));
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Russian settings search opens offline changelog directly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    addTearDown(LocaleController.I.resetForTesting);
    final home = HomeController();
    final subs = SubscriptionController();
    final updater = AutoUpdater(subs);
    addTearDown(home.dispose);
    addTearDown(subs.dispose);
    addTearDown(updater.dispose);

    final requests = <Uri>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: expressiveTheme(brightness: Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.7),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: ExpressiveSettingsScreen(
              controller: home,
              subController: subs,
              autoUpdater: updater,
              buildRouteScreen: (_) => null,
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('settings-search')));
        await tester.pumpAndSettle();
        final field = find.byKey(const ValueKey('settings-search-input'));
        await tester.enterText(field, 'лог изменений');
        await tester.pumpAndSettle();
        final result = find.byKey(const ValueKey('settings-search-changelog'));
        expect(result.hitTestable(), findsOneWidget);
        await tester.tap(result);
        await tester.pumpAndSettle();
        expect(find.byType(ChangelogScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('changelog-done')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('changelog-done')));
        await tester.pumpAndSettle();
        expect(result.hitTestable(), findsOneWidget);
        expect(
          tester.widget<TextField>(field).controller!.text,
          'лог изменений',
        );
        expect(requests, isEmpty);
        expect(tester.takeException(), isNull);
      },
      () => MockClient((req) async {
        requests.add(req.url);
        return http.Response('', 503);
      }),
    );
  });
}
