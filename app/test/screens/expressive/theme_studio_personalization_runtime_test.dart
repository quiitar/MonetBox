import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/home/widgets/expressive_vpn_button.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/ui/theme/expressive_theme_extension.dart';
import 'package:lxbox/ui/theme/resolved_theme_appearance.dart';
import 'package:lxbox/ui/theme/theme_labels.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

ThemeData _theme(
  ThemePersonalization p, {
  ThemeMotion motion = ThemeMotion.normal,
}) => expressiveTheme(
  brightness: Brightness.light,
  resolved: ResolvedThemeAppearance(
    colors: expressiveTheme(brightness: Brightness.light).colorScheme,
    appearance: ThemeAppearance.legacy.copyWith(motion: motion),
    personalization: p,
  ),
);

Widget _app(
  ThemeData theme,
  Widget child, {
  Locale locale = const Locale('en'),
  bool rtl = false,
  bool reduce = false,
  double textScale = 1.7,
}) => MaterialApp(
  theme: theme,
  locale: locale,
  supportedLocales: const [Locale('en'), Locale('ru'), Locale('zh')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  builder: (context, child) => Directionality(
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: reduce,
      ),
      child: child!,
    ),
  ),
  home: child,
);

void main() {
  testWidgets(
    'Station honors the existing dock component adjustments and wire modes',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final personalized = ThemePersonalization(
        components: {
          ThemeComponentId.dockSurface: ThemeComponentCustomization(
            cornerRadiusDp: 30,
            paddingDp: 16,
            gapDp: 10,
          ),
          ThemeComponentId.dockIndicator: ThemeComponentCustomization(
            cornerRadiusDp: 12,
          ),
        },
      );
      final theme = _theme(personalized);
      await tester.pumpWidget(
        _app(
          theme,
          Scaffold(
            bottomNavigationBar: ExpressiveBottomDock(
              index: 2,
              onSelect: (_) {},
              includeRoutes: true,
              showUnreadBadge: false,
            ),
          ),
          reduce: true,
          textScale: 1,
        ),
      );
      final dock = find.byKey(const ValueKey('home-floating-dock'));
      final marker = find.byKey(const ValueKey('home-dock-active-pill'));
      final surfaceShape = tester
          .widget<Material>(dock)
          .borderRadius!
          .resolve(TextDirection.ltr);
      expect(surfaceShape.topLeft.x, 30);
      expect(surfaceShape.bottomLeft.x, 0);
      final stationShape =
          (tester.widget<DecoratedBox>(marker).decoration as BoxDecoration)
              .borderRadius!
              .resolve(TextDirection.ltr);
      expect(stationShape.topLeft.x, 12);
      expect(stationShape.topRight.x, 6);
      expect(tester.getSize(marker), const Size(44, 42));
      final label = find.text('Routes');
      expect(
        tester.getRect(label).top - tester.getRect(marker).bottom,
        greaterThanOrEqualTo(9),
      );
      for (var i = 0; i < 4; i++) {
        final target = tester.getRect(find.byKey(ValueKey('home-tab-$i')));
        expect(target.width, greaterThanOrEqualTo(48));
        expect(target.height, greaterThanOrEqualTo(48));
      }
      expect(
        tester.getRect(find.byKey(const ValueKey('home-tab-0'))).left,
        closeTo(32, .1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('specific component geometry overrides inherit all other v1 tokens', () {
    final style = ExpressiveThemeExtension(
      appearance: ThemeAppearance.legacy,
      personalization: ThemePersonalization(
        components: {
          ThemeComponentId.nodeRow: ThemeComponentCustomization(
            shapeFamily: ThemeShapeFamily.rounded,
            cornerRadiusDp: 32,
            minRowHeightDp: 72,
            paddingDp: 16,
            gapDp: 6,
          ),
          ThemeComponentId.island: ThemeComponentCustomization(seamDp: 10),
        },
      ),
    );
    expect(
      style.radius(
        BorderRadius.circular(24),
        component: ThemeComponentId.nodeRow,
      ),
      BorderRadius.circular(32),
    );
    expect(
      style.radius(
        BorderRadius.circular(24),
        component: ThemeComponentId.routeCard,
      ),
      BorderRadius.circular(24),
    );
    expect(style.rowMinHeight(56, component: ThemeComponentId.nodeRow), 72);
    expect(style.spacing(8, component: ThemeComponentId.nodeRow), 6);
    expect(style.padding(12, component: ThemeComponentId.nodeRow), 16);
    expect(
      style.radius(
        BorderRadius.circular(6),
        component: ThemeComponentId.island,
      ),
      BorderRadius.circular(10),
    );
  });

  testWidgets(
    'v2 group limits cannot override global or system reduced motion',
    (tester) async {
      late BuildContext ctx;
      final p = ThemePersonalization(
        motion: {
          ThemeMotionGroup.press: ThemeMotionCustomization(enabled: false),
          ThemeMotionGroup.nav: ThemeMotionCustomization(
            durationPermille: 1250,
            intensityPermille: 300,
            spatialStyle: ThemeSpatialStyle.settle,
          ),
        },
      );
      Future<void> show(ThemeMotion motion, {bool reduce = false}) async {
        await tester.pumpWidget(
          _app(
            _theme(p, motion: motion),
            Scaffold(
              body: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
            reduce: reduce,
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(ThemeMotion.normal);
      expect(
        ExpressiveMotion.reduce(ctx, group: ThemeMotionGroup.press),
        isTrue,
      );
      expect(
        ExpressiveMotion.reduce(ctx, group: ThemeMotionGroup.nav),
        isFalse,
      );
      expect(
        ExpressiveMotion.duration(
          ctx,
          ExpressiveMotion.spatial,
          group: ThemeMotionGroup.nav,
        ),
        const Duration(milliseconds: 350),
      );
      expect(ExpressiveMotion.intensity(ctx, ThemeMotionGroup.nav), .3);
      final spatial = ExpressiveMotion.spatialCurveFor(
        ctx,
        ThemeMotionGroup.nav,
      );
      expect(spatial.transform(0), 0);
      expect(spatial.transform(1), 1);
      expect(
        spatial.transform(.4),
        lessThan(ExpressiveMotion.spatialCurve.transform(.4)),
      );
      await show(ThemeMotion.off);
      expect(ExpressiveMotion.reduce(ctx, group: ThemeMotionGroup.nav), isTrue);
      await show(ThemeMotion.normal, reduce: true);
      expect(ExpressiveMotion.reduce(ctx, group: ThemeMotionGroup.nav), isTrue);
    },
  );

  testWidgets(
    'dock localized captions wrap or visibly fall back, semantics and areas remain canonical',
    (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const shortRu = 'Я';
      const longRu = 'Супердлинноеназвание';
      const longZh = '这是一个很长的自定义导航名称测试';
      final p = ThemePersonalization(
        labels: {
          ThemeLabelId.navHome: {ThemeLabelLocale.ru: shortRu},
          ThemeLabelId.navServers: {
            ThemeLabelLocale.ru: longRu,
            ThemeLabelLocale.zh: longZh,
          },
          ThemeLabelId.navSettings: {ThemeLabelLocale.zh: longZh},
        },
      );
      var selected = 0;
      Future<void> show(Locale locale, {bool rtl = false}) async {
        await tester.pumpWidget(
          _app(
            _theme(p),
            Scaffold(
              body: const SizedBox.shrink(),
              bottomNavigationBar: ExpressiveBottomDock(
                index: selected,
                onSelect: (value) => selected = value,
                showUnreadBadge: false,
              ),
            ),
            locale: locale,
            rtl: rtl,
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 3; i++) {
          final target = find.byKey(ValueKey('home-tab-$i'));
          expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
          expect(target.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }

      await show(const Locale('ru'));
      expect(find.text(shortRu), findsOneWidget);
      expect(find.text(longRu), findsNothing);
      expect(find.bySemanticsLabel(getLocalText.s('Servers')), findsWidgets);
      expect(find.bySemanticsLabel(getLocalText.s('Home')), findsWidgets);
      expect(find.bySemanticsLabel(shortRu), findsNothing);

      await show(const Locale('zh'), rtl: true);
      expect(find.text(shortRu), findsNothing);
      expect(find.bySemanticsLabel(getLocalText.s('Servers')), findsWidgets);
      expect(find.bySemanticsLabel(longZh), findsNothing);
      await tester.tap(find.byKey(const ValueKey('home-tab-1')));
      expect(selected, 1);

      await show(const Locale('en'));
      expect(find.text(shortRu), findsNothing);
      expect(find.text(longZh), findsNothing);
    },
  );

  testWidgets(
    'visible action aliases do not replace canonical button semantics',
    (tester) async {
      final p = ThemePersonalization(
        labels: {
          ThemeLabelId.sourceAddAlias: {ThemeLabelLocale.en: 'My sources'},
        },
      );
      var added = 0;
      await tester.pumpWidget(
        _app(
          _theme(p),
          Scaffold(
            body: FilledButton(
              onPressed: () => added++,
              child: const ThemeActionLabel(
                canonical: 'Add servers',
                id: ThemeLabelId.sourceAddAlias,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Add servers'), findsOneWidget);
      expect(find.text('My sources'), findsOneWidget);
      expect(find.bySemanticsLabel('Add servers'), findsWidgets);
      expect(find.bySemanticsLabel('My sources'), findsNothing);
      await tester.tap(find.byType(FilledButton));
      expect(added, 1);
    },
  );

  testWidgets(
    'Orbit uses the v2 cookie and decorative alias, without hiding the native state',
    (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const alias = 'Мой VPN';
      final labels = {
        ThemeLabelId.homeDisconnectAlias: {ThemeLabelLocale.ru: alias},
      };
      var toggles = 0;
      final shape = find.byKey(const ValueKey('vpn-hero-shape'));
      final target = find.byKey(const ValueKey('expressive-vpn-button'));
      bool atOuterCorner() {
        final clip = find.descendant(
          of: shape,
          matching: find.byType(ClipPath),
        );
        final size = tester.getSize(shape);
        final point =
            size.center(Offset.zero) +
            Offset(math.cos(math.pi / 4), math.sin(math.pi / 4)) *
                (size.shortestSide * .475);
        return tester
            .widget<ClipPath>(clip)
            .clipper!
            .getClip(size)
            .contains(point);
      }

      Future<void> show({
        bool custom = false,
        bool transitioning = false,
      }) async {
        await tester.pumpWidget(
          _app(
            _theme(
              ThemePersonalization(
                labels: labels,
                components: {
                  if (custom)
                    ThemeComponentId.hero: ThemeComponentCustomization(
                      connectedShape: ThemeHero.cookie,
                      cookieLobes: 6,
                      cookieAmplitudePermille: 60,
                    ),
                },
                motion: {
                  ThemeMotionGroup.hero: ThemeMotionCustomization(
                    enabled: false,
                  ),
                },
              ),
            ),
            Scaffold(
              body: Center(
                child: ExpressiveVpnButton(
                  label: transitioning ? 'Disconnecting' : 'Disconnect',
                  aliasId: ThemeLabelId.homeDisconnectAlias,
                  icon: Icons.power_settings_new,
                  active: true,
                  transitioning: transitioning,
                  disconnecting: transitioning,
                  onPressed: transitioning ? null : () => toggles++,
                ),
              ),
            ),
            locale: const Locale('ru'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await show();
      expect(atOuterCorner(), isTrue);
      final hitSize = tester.getSize(target);
      await show(custom: true);
      expect(atOuterCorner(), isFalse);
      expect(tester.getSize(target), hitSize);
      expect(find.text('Disconnect'), findsOneWidget);
      expect(find.text(alias), findsOneWidget);
      expect(find.bySemanticsLabel('Disconnect'), findsWidgets);
      expect(find.bySemanticsLabel(alias), findsNothing);
      await tester.tap(target);
      expect(toggles, 1);

      await show(custom: true, transitioning: true);
      expect(find.text('Disconnecting'), findsOneWidget);
      expect(find.text(alias), findsNothing);
    },
  );

  testWidgets(
    'custom sheet preserves full comfortable padding and adapts to narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const content = ValueKey('custom-sheet-content');
      const action = ValueKey('top-bar-action');
      const title = 'Оформление главного экрана';
      final p = ThemePersonalization(
        components: {
          ThemeComponentId.titlePill: ThemeComponentCustomization(
            cornerRadiusDp: 28,
            paddingDp: 24,
            gapDp: 16,
          ),
          ThemeComponentId.sheet: ThemeComponentCustomization(
            cornerRadiusDp: 28,
            paddingDp: 24,
            gapDp: 16,
          ),
        },
        motion: {
          ThemeMotionGroup.sheets: ThemeMotionCustomization(
            durationPermille: 1250,
            intensityPermille: 250,
            spatialStyle: ThemeSpatialStyle.settle,
          ),
        },
      );
      // V2 adaptive layout constraints take precedence over decorative
      // geometry. Full 24dp fits the ordinary viewport; the shared modal
      // helper caps it to 16dp at 320dp with 1.7× system text. Both retain
      // all 48dp actions, canonical heading, and complete sheet content.
      for (final (size, scale, inset) in [
        (const Size(320, 620), 1.7, 16.0),
        (const Size(412, 800), 1.0, 24.0),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          _app(
            _theme(p),
            Scaffold(
              appBar: ExpressiveTopBar(
                title: const Text(title),
                actions: [
                  Builder(
                    builder: (context) => ExpressiveIconButton(
                      key: action,
                      icon: const Icon(Icons.tune),
                      onPressed: () => showExpressiveBottomSheet<void>(
                        context: context,
                        builder: (context) => const SizedBox(
                          key: content,
                          width: double.infinity,
                          height: 80,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            locale: const Locale('ru'),
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(
          tester.getSize(find.byKey(action)).width,
          greaterThanOrEqualTo(48),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(action));
        await tester.pumpAndSettle();
        final sheet = tester.getRect(find.byKey(content));
        expect(sheet.left, inset);
        expect(sheet.right, size.width - inset);
        expect(tester.takeException(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(content), findsNothing);
      }
    },
  );

  testWidgets(
    'custom island row height, gap and title semantics reach real blocks',
    (tester) async {
      final p = ThemePersonalization(
        components: {
          ThemeComponentId.island: ThemeComponentCustomization(
            minRowHeightDp: 72,
            paddingDp: 12,
            gapDp: 8,
            seamDp: 10,
          ),
        },
      );
      await tester.pumpWidget(
        _app(
          _theme(p),
          Scaffold(
            body: Block(
              children: [
                BlockRow(
                  title: 'My style',
                  semanticTitle: 'Appearance',
                  onTap: () {},
                ),
                BlockRow(title: 'Settings', onTap: () {}),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(BlockRow).first).height,
        greaterThanOrEqualTo(72),
      );
      expect(find.text('My style'), findsOneWidget);
      expect(find.bySemanticsLabel('Appearance'), findsWidgets);
      expect(find.bySemanticsLabel('My style'), findsNothing);
    },
  );
}
