import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_appearance.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/home/widgets/expressive_vpn_button.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/ui/theme/expressive_theme_extension.dart';
import 'package:lxbox/ui/theme/resolved_theme_appearance.dart';
import 'package:lxbox/ui/theme/theme_backdrop.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

ThemeData _theme(ThemeAppearance appearance, {ColorScheme? colors}) {
  final scheme =
      colors ?? expressiveTheme(brightness: Brightness.light).colorScheme;
  return expressiveTheme(
    brightness: scheme.brightness,
    resolved: ResolvedThemeAppearance(colors: scheme, appearance: appearance),
  );
}

ColorScheme _safeLight() =>
    expressiveTheme(brightness: Brightness.light).colorScheme.copyWith(
      surface: Colors.white,
      surfaceContainer: const Color(0xffeeeeee),
      surfaceContainerLow: const Color(0xfff5f5f5),
      surfaceContainerHigh: const Color(0xffeeeeee),
      surfaceContainerHighest: const Color(0xffe3e3e3),
      onSurface: const Color(0xff101010),
      onSurfaceVariant: const Color(0xff303030),
      primary: const Color(0xff003b55),
      secondary: const Color(0xff293d14),
      tertiary: const Color(0xff523007),
      error: const Color(0xff8b0000),
      outline: const Color(0xff525252),
    );

Widget _app(
  ThemeData theme,
  Widget child, {
  bool reduce = false,
  double textScale = 1,
}) => MaterialApp(
  theme: theme,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduce,
    ),
    child: child!,
  ),
  home: child,
);

class _MountProbe extends StatefulWidget {
  const _MountProbe({required this.onMount});
  final VoidCallback onMount;

  @override
  State<_MountProbe> createState() => _MountProbeState();
}

class _MountProbeState extends State<_MountProbe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => const Text('Preview');
}

void main() {
  test('resolved legacy is visually identical to the unthemed factory', () {
    for (final brightness in Brightness.values) {
      final legacy = expressiveTheme(brightness: brightness);
      final explicit = _theme(
        ThemeAppearance.legacy,
        colors: legacy.colorScheme,
      );
      expect(explicit.colorScheme, legacy.colorScheme);
      expect(explicit.scaffoldBackgroundColor, legacy.scaffoldBackgroundColor);
      expect(explicit.textTheme, legacy.textTheme);
      expect(explicit.primaryTextTheme, legacy.primaryTextTheme);
      expect(explicit.cardTheme, legacy.cardTheme);
      expect(explicit.bottomSheetTheme, legacy.bottomSheetTheme);
      expect(explicit.snackBarTheme, legacy.snackBarTheme);
      expect(explicit.listTileTheme, legacy.listTileTheme);
    }
  });

  test('factory applies resolved colors, font, emphasis and card shape', () {
    final colors = _safeLight();
    final legacy = _theme(ThemeAppearance.legacy, colors: colors);
    final edited = _theme(
      ThemeAppearance.legacy.copyWith(
        font: ThemeFont.system,
        emphasis: ThemeEmphasis.strong,
        cornerRadiusDp: 32,
        cardOpacityPermille: 950,
      ),
      colors: colors,
    );
    expect(edited.colorScheme, colors);
    expect(legacy.textTheme.bodyMedium!.fontFamily, 'Onest');
    expect(edited.textTheme.bodyMedium!.fontFamily, isNot('Onest'));
    expect(edited.textTheme.bodyMedium!.fontWeight, FontWeight.w500);
    expect(legacy.textTheme.bodyMedium!.fontWeight, FontWeight.w400);
    expect(
      (edited.cardTheme.shape! as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(32),
    );
    expect(edited.cardTheme.color!.a, closeTo(.95, .005));
  });

  test('composition never accepts unsafe card opacity or backdrop', () {
    final style = ExpressiveThemeExtension(
      appearance: ThemeAppearance.legacy.copyWith(
        cardOpacityPermille: 900,
        backdropOpacityPermille: 180,
      ),
    );
    final safe = _safeLight();
    final opaque = safe.surfaceContainerLow;
    final alpha = style.cardSurface(safe, opaque);
    expect(alpha.a, closeTo(.9, .005));
    for (final behind in [Colors.black, Colors.white]) {
      expect(
        ExpressiveMotion.contrastRatio(
          Color.alphaBlend(alpha, behind),
          safe.onSurface,
        ),
        greaterThanOrEqualTo(4.5),
      );
    }
    final weak = safe.copyWith(
      onSurface: const Color(0xff767676),
      surfaceContainerLow: Colors.white,
    );
    expect(
      style.cardSurface(weak, weak.surfaceContainerLow),
      weak.surfaceContainerLow,
    );
    expect(style.safeBackdropOpacity(weak), 0);
    expect(style.safeBackdropOpacity(safe), closeTo(.18, .001));
    expect(style.safeBackdropOpacity(safe.copyWith(surface: Colors.black)), 0);
  });

  testWidgets('shared island density, family and spacing remain bounded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget page(ThemeAppearance a) => _app(
      _theme(a),
      Scaffold(
        body: Block(
          children: [
            BlockRow(title: 'Appearance', onTap: () {}),
            BlockRow(title: 'Routing', onTap: () {}),
          ],
        ),
      ),
      textScale: 1.7,
    );
    double rowHeight() => tester.getSize(find.byType(BlockRow).first).height;

    await tester.pumpWidget(page(ThemeAppearance.legacy));
    final baseline = rowHeight();
    await tester.pumpWidget(
      page(
        ThemeAppearance.legacy.copyWith(
          density: ThemeDensity.spacious,
          spacingDp: 24,
          shapeFamily: ThemeShapeFamily.soft,
          cornerRadiusDp: 32,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(rowHeight(), greaterThan(baseline));
    final materials = tester.widgetList<Material>(
      find.descendant(of: find.byType(Block), matching: find.byType(Material)),
    );
    expect(
      materials.first.borderRadius,
      isNot(
        const BorderRadius.vertical(
          top: Radius.circular(24),
          bottom: Radius.circular(6),
        ),
      ),
    );
    await tester.pumpWidget(
      page(
        ThemeAppearance.legacy.copyWith(
          density: ThemeDensity.compact,
          spacingDp: 8,
          shapeFamily: ThemeShapeFamily.rounded,
          cornerRadiusDp: 16,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(rowHeight(), greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('motion profile honors system reduction and critical damping', (
    tester,
  ) async {
    late BuildContext ctx;
    Future<void> show(ThemeMotion motion, {bool reduce = false}) async {
      await tester.pumpWidget(
        _app(
          _theme(ThemeAppearance.legacy.copyWith(motion: motion)),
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
    expect(ExpressiveMotion.reduce(ctx), isFalse);
    expect(
      ExpressiveMotion.duration(ctx, ExpressiveMotion.quickSpatial),
      ExpressiveMotion.quickSpatial,
    );
    expect(ExpressiveMotion.decorative(ctx), isTrue);

    await show(ThemeMotion.subtle);
    expect(ExpressiveMotion.reduce(ctx), isFalse);
    expect(
      ExpressiveMotion.duration(ctx, ExpressiveMotion.quickSpatial),
      const Duration(milliseconds: 188),
    );
    expect(ExpressiveMotion.decorative(ctx), isFalse);
    final spring = ExpressiveMotion.profileFor(
      ctx,
      ExpressiveMotion.quickSpring,
    );
    expect(
      spring.damping / (2 * math.sqrt(spring.mass * spring.stiffness)),
      closeTo(1, .001),
    );

    await show(ThemeMotion.off);
    expect(ExpressiveMotion.reduce(ctx), isTrue);
    expect(
      ExpressiveMotion.duration(ctx, ExpressiveMotion.quickSpatial),
      Duration.zero,
    );
    await show(ThemeMotion.normal, reduce: true);
    expect(ExpressiveMotion.reduce(ctx), isTrue);
    expect(ExpressiveMotion.decorative(ctx), isFalse);
  });

  testWidgets(
    'compact dock changes only the indicator, keeps all 48dp targets',
    (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selected = 0;
      Widget page(ThemeDock dock) => _app(
        _theme(ThemeAppearance.legacy.copyWith(dock: dock)),
        ExpressiveHomeTabs(
          selectedIndex: selected,
          onSelect: (index) => selected = index,
          pages: const [
            SizedBox.shrink(),
            SizedBox.shrink(),
            SizedBox.shrink(),
          ],
        ),
        textScale: 1.7,
      );
      const mark = ValueKey('home-dock-active-pill');
      await tester.pumpWidget(page(ThemeDock.mattePill));
      final legacySize = tester.getSize(find.byKey(mark));
      expect(legacySize, const Size(44, 42));
      await tester.pumpWidget(page(ThemeDock.compactIndicator));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(mark)), const Size(36, 42));
      for (var i = 0; i < 3; i++) {
        final target = find.byKey(ValueKey('home-tab-$i'));
        expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
        expect(target.hitTestable(), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('home-tab-1')));
      expect(selected, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hero geometry varies without changing canonical action or hitbox',
    (tester) async {
      var taps = 0;
      Widget page(ThemeHero hero) => _app(
        _theme(
          ThemeAppearance.legacy.copyWith(hero: hero, motion: ThemeMotion.off),
        ),
        Scaffold(
          body: Center(
            child: ExpressiveVpnButton(
              label: 'Disconnect',
              icon: Icons.verified_user_outlined,
              active: true,
              transitioning: false,
              onPressed: () => taps++,
            ),
          ),
        ),
      );
      final hero = find.byKey(const ValueKey('vpn-hero-shape'));
      Path outline() {
        final clip = find.descendant(of: hero, matching: find.byType(ClipPath));
        final size = tester.getSize(hero);
        return tester.widget<ClipPath>(clip).clipper!.getClip(size);
      }

      await tester.pumpWidget(page(ThemeHero.cookie));
      final size = tester.getSize(hero);
      final point =
          size.center(Offset.zero) +
          Offset(math.cos(math.pi / 8), math.sin(math.pi / 8)) *
              (size.shortestSide * .46);
      final cookieContains = outline().contains(point);
      await tester.pumpWidget(page(ThemeHero.rounded));
      await tester.pumpAndSettle();
      expect(tester.getSize(hero), size);
      expect(outline().contains(point), isNot(cookieContains));
      expect(find.text('Disconnect'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('expressive-vpn-button')));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('backdrop uses only safe local still image and preserves AMOLED', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(
      left: 12,
      top: 28,
      right: 14,
      bottom: 20,
    );
    addTearDown(tester.view.reset);
    final image = MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNwmDDhPwAE1AJgKrf5zgAAAABJRU5ErkJggg==',
      ),
    );
    final appearance = ThemeAppearance.legacy.copyWith(
      backdropOpacityPermille: 180,
    );
    late Color surface;
    var mounts = 0;
    Future<void> show(ColorScheme colors, MemoryImage? asset) async {
      await tester.pumpWidget(
        _app(
          _theme(appearance, colors: colors),
          ThemeBackdrop(
            image: asset,
            child: Builder(
              builder: (context) {
                surface = Theme.of(context).scaffoldBackgroundColor;
                return Scaffold(body: _MountProbe(onMount: () => mounts++));
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(_safeLight(), image);
    expect(surface, Colors.transparent);
    final backdrop = find.byType(Image);
    expect(backdrop, findsOneWidget);
    final imageRect = tester.getRect(backdrop);
    final surfaceRect = tester.getRect(find.byType(ThemeBackgroundSurface));
    expect(imageRect.top, surfaceRect.top + 28);
    expect(imageRect.bottom, surfaceRect.bottom - 20);
    expect(imageRect.left, surfaceRect.left + 12);
    expect(imageRect.right, surfaceRect.right - 14);
    expect(find.text('Preview'), findsOneWidget);
    await show(_safeLight(), null);
    expect(surface, Colors.white);
    expect(find.byType(Image), findsNothing);
    final black = expressiveTheme(
      brightness: Brightness.dark,
      amoled: true,
    ).colorScheme;
    await show(black, image);
    expect(surface, Colors.black);
    expect(mounts, 1);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
