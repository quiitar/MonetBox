import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/home/widgets/client_home_composition.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

const _heroKey = ValueKey('expressive-vpn-button');
const _routeKey = ValueKey('composition-test-route');
const _trafficKey = ValueKey('composition-test-traffic');
const _noticeKey = ValueKey('composition-test-notice');
const _secondaryKey = ValueKey('composition-test-secondary');
const _designs = [
  HomeDesign.editorial,
  HomeDesign.instrument,
  HomeDesign.mosaic,
];

Widget _app(
  HomeDesign design,
  HomeState state, {
  bool signal = false,
  bool empty = false,
  bool preparing = false,
  bool enabled = true,
  bool rtl = false,
  bool amoled = false,
  bool reduce = true,
  double scale = 1,
  String? checking,
  Brightness brightness = Brightness.dark,
  Locale? locale,
  VpnHeroActionCallback? onAction,
  VoidCallback? onDiagnostics,
  Widget? notices,
}) {
  final base = expressiveTheme(brightness: brightness, amoled: amoled);
  return MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: LocaleController.supportedLocales,
    theme: base.copyWith(
      extensions: [...base.extensions.values, ClientDesign(design)],
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduce,
        textScaler: TextScaler.linear(scale),
      ),
      child: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: child!,
      ),
    ),
    home: Scaffold(
      body: VpnDashboardView(
        signal: signal,
        state: state,
        needsServer: empty,
        checkingLabel: checking,
        preparing: preparing,
        onToggle: enabled
            ? () {
                if (onAction != null) {
                  fail('legacy callback invoked instead of accepted action');
                }
              }
            : null,
        onHeroAction: onAction,
        onOpenDiagnostics: onDiagnostics,
        notices: notices,
        secondaryNotices: const SizedBox(key: _secondaryKey, height: 32),
        headerAction: const SizedBox(width: 48, height: 48),
        route: const SizedBox(key: _routeKey, height: 74),
        traffic: state.tunnelUp
            ? const SizedBox(key: _trafficKey, height: 56)
            : null,
      ),
    ),
  );
}

void _phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

HomeState _connected() => HomeState(
  tunnel: TunnelStatus.connected,
  activeInGroup: 'Tallinn',
  connectedSince: DateTime.now(),
);

void main() {
  testWidgets(
    'new compositions are opt-in and arrange the real hero differently',
    (tester) async {
      _phone(tester, const Size(520, 840));
      // Mosaic's fit decisions must be measured using the actual app font
      // rather than the artificial wide Ahem font provided by widget tests.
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
        await LocaleController.I.bootstrap('en');
      });
      addTearDown(() => LocaleController.I.bootstrap('en'));
      final route = find.byKey(_routeKey);
      final hero = find.byKey(_heroKey);
      final traffic = find.byKey(_trafficKey);
      final status = find.text(TunnelStatus.connected.label());
      for (final design in _designs) {
        await tester.pumpWidget(_app(design, _connected()));
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('client-home-layout-${design.name}')),
          findsOneWidget,
        );
        expect(hero, findsOneWidget);
        expect(status, findsOneWidget);
        expect(route, findsOneWidget);
        expect(traffic, findsOneWidget);
        expect(
          tester.getTopLeft(traffic).dy,
          greaterThan(tester.getBottomLeft(route).dy),
        );
        expect(
          tester.getTopLeft(hero).dy,
          greaterThan(tester.getBottomLeft(status).dy),
          reason: 'Approved compositions place the status before the action',
        );
        if (design == HomeDesign.mosaic) {
          expect(tester.getSize(hero).width, greaterThan(420));
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(_app(HomeDesign.standard, _connected()));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('client-home-layout-standard')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('vpn-route-composition')),
        findsOneWidget,
      );
      await tester.pumpWidget(
        _app(HomeDesign.signal, _connected(), signal: true),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('client-home-layout-signal')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('signal-hero-shape')), findsOneWidget);
    },
  );

  testWidgets(
    'Atlas reserves a borderless typographic status block above a wide action',
    (tester) async {
      _phone(tester, const Size(400, 840));
      await tester.pumpWidget(_app(HomeDesign.editorial, _connected()));
      await tester.pumpAndSettle();
      final block = find.byKey(const ValueKey('atlas-status-block'));
      final hero = find.byKey(_heroKey);
      expect(block, findsOneWidget);
      expect(tester.getSize(block).width, greaterThan(340));
      expect(tester.getSize(hero).width, greaterThan(340));
      expect(
        tester.getBottomLeft(block).dy,
        lessThan(tester.getTopLeft(hero).dy),
      );
      expect(
        find.descendant(
          of: block,
          matching: find.text(TunnelStatus.connected.label()),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Pult uses a circular, real-action instrument surrounded by ticks',
    (tester) async {
      _phone(tester, const Size(400, 840));
      var calls = 0;
      await tester.pumpWidget(
        _app(
          HomeDesign.instrument,
          _connected(),
          onAction: (action, _) {
            expect(action, ThemeFeedbackAction.homeDisconnect);
            calls++;
          },
        ),
      );
      await tester.pumpAndSettle();
      final ticks = find.byKey(const ValueKey('pult-dial-ticks'));
      final face = find.byKey(const ValueKey('pult-dial-face'));
      expect(ticks, findsOneWidget);
      expect(face, findsOneWidget);
      expect(tester.getSize(face).width, tester.getSize(face).height);
      expect(tester.getSize(face).width, greaterThanOrEqualTo(112));
      expect(
        tester.getSize(ticks).width,
        greaterThan(tester.getSize(face).width),
      );
      expect(
        tester.getCenter(ticks).dx,
        closeTo(tester.getCenter(find.byKey(_heroKey)).dx, .1),
        reason:
            'The visible radial bezel is centered in its actual action target',
      );

      expect(
        find.descendant(of: find.byKey(_heroKey), matching: face),
        findsOneWidget,
      );
      await tester.tapAt(tester.getCenter(face));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Forma is a genuine asymmetrical status slab and separate horizontal action',
    (tester) async {
      _phone(tester, const Size(400, 840));
      await tester.pumpWidget(_app(HomeDesign.mosaic, _connected()));
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('forma-status-surface'));
      final action = find.byKey(const ValueKey('forma-action-surface'));
      expect(panel, findsOneWidget);
      expect(action, findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(panel).decoration as BoxDecoration;
      final shape = decoration.borderRadius!.resolve(TextDirection.ltr);
      expect(shape.topLeft, isNot(shape.bottomRight));
      final material = tester.widget<Material>(action);
      final actionRadius = (material.shape! as RoundedRectangleBorder)
          .borderRadius
          .resolve(TextDirection.ltr);
      expect(actionRadius.topLeft, isNot(actionRadius.topRight));
      expect(
        tester.getSize(action).width,
        greaterThan(tester.getSize(action).height * 3),
      );
      expect(
        tester.getBottomLeft(panel).dy,
        lessThan(tester.getTopLeft(action).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final design in [HomeDesign.editorial, HomeDesign.mosaic]) {
    testWidgets(
      '${design.name}: visible large-text action spans its full hit area',
      (tester) async {
        _phone(tester, const Size(320, 680));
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
          await LocaleController.I.bootstrap('ru');
        });
        addTearDown(() => LocaleController.I.bootstrap('en'));
        await tester.pumpWidget(
          _app(design, _connected(), scale: 1.7, locale: const Locale('ru')),
        );
        await tester.pumpAndSettle();
        final hero = find.byKey(_heroKey);
        final surface = find.byKey(
          ValueKey(
            design == HomeDesign.mosaic
                ? 'forma-action-surface'
                : 'atlas-action-surface',
          ),
        );
        expect(
          tester.getRect(surface).width,
          closeTo(tester.getRect(hero).width, .1),
        );
        expect(
          tester.getRect(surface).left,
          closeTo(tester.getRect(hero).left, .1),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final design in _designs) {
    testWidgets(
      '${design.name}: semantic/keyboard action and stale pointer use the same hero',
      (tester) async {
        _phone(tester, const Size(400, 840));
        final accepted = <ThemeFeedbackAction>[];
        final hero = find.byKey(_heroKey);
        Future<void> pump(HomeState state) async {
          await tester.pumpWidget(
            _app(design, state, onAction: (action, _) => accepted.add(action)),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(hero);
        }

        await pump(HomeState());
        final semantics = tester.ensureSemantics();
        try {
          expect(find.bySemanticsLabel('Connect'), findsOneWidget);
          tester.semantics.tap(find.semantics.byLabel('Connect'));
          await tester.pumpAndSettle();
          expect(accepted, [ThemeFeedbackAction.homeConnect]);
        } finally {
          semantics.dispose();
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(accepted, [
          ThemeFeedbackAction.homeConnect,
          ThemeFeedbackAction.homeConnect,
        ]);
        final gesture = await tester.startGesture(tester.getCenter(hero));
        await tester.pump();
        await pump(_connected());
        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          accepted,
          hasLength(2),
          reason: 'Connect-down must not become Disconnect-up',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final design in _designs) {
    testWidgets(
      '${design.name}: one accepted real action; pending native states disabled',
      (tester) async {
        _phone(tester, const Size(400, 840));
        final accepted = <ThemeFeedbackAction>[];
        final hero = find.byKey(_heroKey);
        Future<void> check(
          HomeState state,
          ThemeFeedbackAction? expected, {
          bool empty = false,
          bool preparing = false,
          String? checking,
        }) async {
          accepted.clear();
          await tester.pumpWidget(
            _app(
              design,
              state,
              empty: empty,
              preparing: preparing,
              checking: checking,
              onAction: (action, _) => accepted.add(action),
            ),
          );
          expect(hero, findsOneWidget);
          await tester.ensureVisible(hero);
          await tester.tap(hero);
          await tester.pump();
          expect(accepted, expected == null ? isEmpty : [expected]);
          expect(tester.takeException(), isNull);
        }

        await check(HomeState(), ThemeFeedbackAction.homeConnect);
        await check(HomeState(), ThemeFeedbackAction.sourceAdd, empty: true);
        expect(find.byKey(_routeKey), findsNothing);
        expect(find.byKey(const ValueKey('vpn-setup-heading')), findsOneWidget);
        await check(
          HomeState(busy: true),
          ThemeFeedbackAction.homeCancel,
          checking: 'Checking…',
        );
        await check(HomeState(), null, preparing: true);
        await check(HomeState(tunnel: TunnelStatus.connecting), null);
        await check(_connected(), ThemeFeedbackAction.homeDisconnect);
        await check(HomeState(tunnel: TunnelStatus.stopping), null);
        await check(HomeState(tunnel: TunnelStatus.unknown), null);
        await check(
          HomeState(tunnel: TunnelStatus.error),
          ThemeFeedbackAction.homeConnect,
        );
        await check(
          HomeState(tunnel: TunnelStatus.revoked),
          ThemeFeedbackAction.homeConnect,
        );
      },
    );

    testWidgets(
      '${design.name}: recovery and ordered route/traffic remain reachable at 320dp and 170% RTL',
      (tester) async {
        _phone(tester, const Size(320, 570));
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
          await LocaleController.I.bootstrap('ru');
        });
        addTearDown(() => LocaleController.I.bootstrap('en'));
        await tester.pumpWidget(
          _app(
            design,
            _connected(),
            scale: 1.7,
            rtl: true,
            amoled: true,
            notices: const SizedBox(key: _noticeKey, height: 60),
          ),
        );
        final hero = find.byKey(_heroKey);
        expect(hero, findsOneWidget);
        await tester.ensureVisible(hero);
        expect(tester.getSize(hero).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(hero).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
        final route = find.byKey(_routeKey);
        await tester.ensureVisible(route);
        final traffic = find.byKey(_trafficKey);
        expect(
          tester.getTopLeft(traffic).dy,
          greaterThan(tester.getBottomLeft(route).dy),
        );
        await tester.ensureVisible(traffic);
        await tester.ensureVisible(find.byKey(_secondaryKey));
        expect(tester.takeException(), isNull);

        var diagnostics = 0;
        await tester.pumpWidget(
          _app(
            design,
            HomeState(tunnel: TunnelStatus.unknown),
            scale: 1.7,
            rtl: true,
            brightness: Brightness.light,
            onDiagnostics: () => diagnostics++,
            notices: const SizedBox(key: _noticeKey, height: 60),
          ),
        );
        final recovery = find.byKey(
          const ValueKey('home-recovery-diagnostics'),
        );
        expect(recovery, findsOneWidget);
        expect(
          tester.getTopLeft(recovery).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(_noticeKey)).dy),
        );
        await tester.ensureVisible(recovery);
        await tester.tap(recovery);
        expect(diagnostics, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final design in _designs) {
    testWidgets(
      '${design.name}: telemetry uses bounded motion without stale values or losing route focus',
      (tester) async {
        _phone(tester, const Size(400, 840));
        final focus = FocusNode();
        addTearDown(focus.dispose);
        const hero = ValueKey('motion-hero');
        const route = ValueKey('motion-route');
        const after = ValueKey('after-telemetry');
        const current = ValueKey('current-traffic');
        Widget fixture({required bool show, required bool reduce}) {
          final theme = expressiveTheme(brightness: Brightness.dark);
          return MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: child!,
            ),
            home: Scaffold(
              body: LayoutBuilder(
                builder: (context, bounds) => ClientHomeComposition(
                  design: design,
                  viewport: bounds,
                  status: const Text('Connection'),
                  heroBuilder: (size) => SizedBox(
                    key: hero,
                    width: size,
                    height: size,
                    child: const Center(child: Text('Action')),
                  ),
                  uptime: null,
                  setupHeading: null,
                  setupGuide: null,
                  notices: null,
                  recovery: null,
                  routeHeader: const Text('Route'),
                  route: TextButton(
                    key: route,
                    focusNode: focus,
                    onPressed: () {},
                    child: const Text('Select route'),
                  ),
                  telemetry: show
                      ? const SizedBox(
                          key: current,
                          height: 96,
                          child: Text('Real supplied traffic'),
                        )
                      : null,
                  secondaryNotices: const SizedBox(key: after, height: 32),
                ),
              ),
            ),
          );
        }

        final actionFinder = find.byKey(hero);
        final routeFinder = find.byKey(route);
        final afterFinder = find.byKey(after);
        await tester.pumpWidget(fixture(show: false, reduce: false));
        await tester.pumpAndSettle();
        focus.requestFocus();
        await tester.pumpAndSettle();
        final actionRect = tester.getRect(actionFinder);
        final routeRect = tester.getRect(routeFinder);
        final beforeY = tester.getTopLeft(afterFinder).dy;
        void checkStable() {
          expect(tester.getRect(actionFinder), actionRect);
          expect(tester.getRect(routeFinder), routeRect);
          expect(focus.hasFocus, isTrue);
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(fixture(show: true, reduce: false));
        // Content is current immediately; only its footprint expands.
        expect(find.byKey(current), findsOneWidget);
        expect(tester.getTopLeft(afterFinder).dy, closeTo(beforeY, 1));
        checkStable();
        await tester.pump(const Duration(milliseconds: 60));
        final intermediateY = tester.getTopLeft(afterFinder).dy;
        expect(intermediateY, greaterThan(beforeY));
        await tester.pumpAndSettle();
        final expandedY = tester.getTopLeft(afterFinder).dy;
        expect(expandedY, greaterThan(intermediateY));
        checkStable();

        await tester.pumpWidget(fixture(show: false, reduce: false));
        expect(
          find.byKey(current),
          findsNothing,
          reason: 'No stale data in exit animation',
        );
        expect(tester.getTopLeft(afterFinder).dy, closeTo(expandedY, 1));
        await tester.pump(const Duration(milliseconds: 60));
        final collapsingY = tester.getTopLeft(afterFinder).dy;
        expect(collapsingY, lessThan(expandedY));
        expect(collapsingY, greaterThan(beforeY));
        checkStable();

        // Reduced motion during the active transition must snap the footprint.
        await tester.pumpWidget(fixture(show: false, reduce: true));
        expect(tester.getTopLeft(afterFinder).dy, closeTo(beforeY, 1));
        checkStable();
        await tester.pumpWidget(fixture(show: true, reduce: true));
        expect(tester.getTopLeft(afterFinder).dy, closeTo(expandedY, 1));
        expect(find.byKey(current), findsOneWidget);
        checkStable();
      },
    );
  }

  for (final tag in LocaleController.supportedTags) {
    for (final design in _designs) {
      testWidgets(
        '${design.name} $tag: all six real CTA captions retain whole words and stable width',
        (tester) async {
          _phone(tester, const Size(390, 844));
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
            await LocaleController.I.bootstrap(tag);
          });
          addTearDown(() => LocaleController.I.bootstrap('en'));
          final hero = find.byKey(_heroKey);
          final scenarios = [
            (
              key: 'Connect',
              state: HomeState(),
              empty: false,
              preparing: false,
              checking: null as String?,
            ),
            (
              key: 'Disconnect',
              state: _connected(),
              empty: false,
              preparing: false,
              checking: null as String?,
            ),
            (
              key: 'Add server',
              state: HomeState(),
              empty: true,
              preparing: false,
              checking: null as String?,
            ),
            (
              key: 'Cancel',
              state: HomeState(busy: true),
              empty: false,
              preparing: false,
              checking: 'Checking…' as String?,
            ),
            (
              key: 'Wait',
              state: HomeState(),
              empty: false,
              preparing: true,
              checking: null as String?,
            ),
            (
              key: 'Stopping…',
              state: HomeState(tunnel: TunnelStatus.stopping),
              empty: false,
              preparing: false,
              checking: null as String?,
            ),
          ];
          for (final (width, scale) in [
            (390.0, 1.0),
            (320.0, 1.7),
            (520.0, 1.0),
          ]) {
            tester.view.physicalSize = Size(width, 844);
            double? actionWidth;
            for (final scenario in scenarios) {
              await tester.pumpWidget(
                _app(
                  design,
                  scenario.state,
                  scale: scale,
                  locale: Locale(tag),
                  empty: scenario.empty,
                  preparing: scenario.preparing,
                  checking: scenario.checking,
                ),
              );
              await tester.pumpAndSettle();
              final caption = getLocalText.s(scenario.key);
              final textFinder = find.descendant(
                of: hero,
                matching: find.text(caption),
              );
              expect(textFinder, findsOneWidget);
              final render = tester.renderObject<RenderParagraph>(textFinder);
              // Intrinsic word width is the quantity that catches a visual
              // mid-word wrap even when Flutter reports no layout overflow.
              expect(
                render.getMinIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(render.size.width + .5),
                reason:
                    '$tag $design ${scenario.key} $width / $scale: "$caption" splits inside a word',
              );
              final actualWidth = tester.getSize(hero).width;
              expect(
                actualWidth,
                greaterThanOrEqualTo((width - 100).clamp(0, 400)),
                reason:
                    'Each approved home keeps its action on a separate full-width plane',
              );
              if (actionWidth != null) {
                expect(
                  actualWidth,
                  closeTo(actionWidth, .1),
                  reason: 'Connection state changed the action footprint',
                );
              }
              actionWidth = actualWidth;
              expect(tester.takeException(), isNull);
            }
          }
        },
      );
    }
  }
}
