import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

Finder _tab(int index) => find.byKey(ValueKey('home-tab-$index'));
final _indicator = find.byKey(const ValueKey('home-dock-active-pill'));
final _dock = find.byKey(const ValueKey('home-floating-dock'));

Widget _app({bool reduced = false, ThemeData? theme}) {
  var selected = 0;
  return MaterialApp(
    theme: theme ?? expressiveTheme(brightness: Brightness.light),
    builder: (context, navigator) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduced,
        textScaler: const TextScaler.linear(1.7),
      ),
      child: navigator!,
    ),
    home: StatefulBuilder(
      builder: (context, setState) => ExpressiveHomeTabs(
        selectedIndex: selected,
        onSelect: (index) => setState(() => selected = index),
        pages: [
          for (var index = 0; index < 3; index++)
            Center(child: Text('Fixture page $index')),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('a clean title aligns with content instead of drawing a default pill', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.dark),
        home: Scaffold(
          appBar: ExpressiveTopBar(
            title: const Text('MonetBox'),
            actions: [
              ExpressiveIconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    final title = find.text('MonetBox');
    final pill = find.ancestor(
      of: title,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Material &&
            widget.borderRadius == BorderRadius.circular(999),
      ),
    );
    expect(
      tester.getRect(pill).width,
      closeTo(tester.getRect(title).width + 8, 1),
    );
    expect(tester.widget<Material>(pill).color, Colors.transparent);
    expect(
      tester.getRect(find.byTooltip('Refresh')).left -
          tester.getRect(pill).right,
      greaterThan(8),
    );
  });

  testWidgets('Android uses the native predictive back page transition', (
    tester,
  ) async {
    final theme = expressiveTheme(brightness: Brightness.light);
    expect(
      theme.pageTransitionsTheme.builders[TargetPlatform.android],
      isA<PredictiveBackPageTransitionsBuilder>(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.copyWith(platform: TargetPlatform.android),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Detail fixture')),
                ),
              ),
              child: const Text('Open fixture'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open fixture'));
    await tester.pumpAndSettle();
    final detail = find.text('Detail fixture');
    final route = ModalRoute.of(tester.element(detail))!;

    Future<void> gesture(String method, [Map<String, Object>? args]) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
      await tester.pump();
    }

    Future<void> begin() async {
      await gesture('startBackGesture', {
        'touchOffset': [5.0, 300.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      expect(route.popGestureInProgress, isTrue);
      await gesture('updateBackGestureProgress', {
        'x': 100.0,
        'y': 300.0,
        'progress': 0.35,
        'swipeEdge': 0,
      });
    }

    await begin();
    await gesture('cancelBackGesture');
    await tester.pumpAndSettle();
    expect(route.popGestureInProgress, isFalse);
    expect(detail, findsOneWidget);
    await begin();
    await gesture('commitBackGesture');
    await tester.pumpAndSettle();
    expect(detail, findsNothing);
    expect(find.text('Open fixture'), findsOneWidget);
  });

  testWidgets(
    'long title retains text scale and wraps within the adaptive bar',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const title = 'Detailed connection configuration';
      const family = 'MonetBoxTitleFixture';
      await tester.runAsync(() async {
        await (FontLoader(
          family,
        )..addFont(rootBundle.load('assets/fonts/Onest-SemiBold.ttf'))).load();
      });
      final base = expressiveTheme(brightness: Brightness.light);
      await tester.pumpWidget(
        MaterialApp(
          theme: base.copyWith(
            textTheme: base.textTheme.apply(fontFamily: family),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.7)),
            child: child!,
          ),
          home: Scaffold(
            appBar: ExpressiveTopBar(
              title: const Text(title),
              leading: const BackButton(),
              actions: [
                ExpressiveIconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );
      final finder = find.text(title);
      expect(
        find.ancestor(of: finder, matching: find.byType(FittedBox)),
        findsNothing,
      );
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      expect(paragraph.textScaler.scale(22), closeTo(37.4, 0.1));
      final measure = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
      )..layout(maxWidth: paragraph.size.width);
      addTearDown(measure.dispose);
      expect(paragraph.size.height, closeTo(measure.height, 1));
      final enclosingShape = find.ancestor(
        of: finder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material &&
              widget.borderRadius == BorderRadius.circular(28),
        ),
      );
      // A multiline title must not be masked by a stadium's deep corners.
      expect(enclosingShape, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the dock marker highlights the icon without covering its label',
    (tester) async {
      await tester.pumpWidget(_app());
      for (final (index, label, icon) in [
        (0, 'Home', Icons.home_rounded),
        (1, 'Servers', Icons.dns_rounded),
        (2, 'Settings', Icons.settings_rounded),
      ]) {
        await tester.tap(_tab(index));
        await tester.pumpAndSettle();
        final marker = tester.getRect(_indicator);
        final target = tester.getRect(_tab(index));
        final iconRect = tester.getRect(find.byIcon(icon));
        expect(marker.center.dx, closeTo(target.center.dx, 1));
        expect(marker.center.dy, closeTo(iconRect.center.dy, 1));
        expect(marker.bottom, lessThan(tester.getRect(find.text(label)).top));
        expect(marker.width, lessThan(target.width));
      }
    },
  );

  testWidgets('Russian dock labels preserve 1.7x text size on a 320dp phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(LocaleController.I.resetForTesting);
    const family = 'MonetBoxDockFixture';
    await tester.runAsync(() async {
      // Measure real glyphs without changing Onest for unrelated test groups
      // when the release checks combine multiple suites in one process.
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/Onest-SemiBold.ttf'));
      await loader.load();
      await LocaleController.I.bootstrap('ru');
    });
    final theme = expressiveTheme(brightness: Brightness.light);
    await tester.pumpWidget(
      _app(
        reduced: true,
        theme: theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: family),
        ),
      ),
    );
    final rects = [for (var i = 0; i < 3; i++) tester.getRect(_tab(i))];
    for (final (index, label) in [
      (0, 'Главная'),
      (1, 'Серверы'),
      (2, 'Настройки'),
    ]) {
      await tester.tap(_tab(index));
      await tester.pumpAndSettle();
      final finder = find.text(label);
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      final measure = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
      )..layout();
      addTearDown(measure.dispose);
      final labelRect = tester.getRect(finder);
      expect(labelRect.width, greaterThanOrEqualTo(measure.width - .5));
      expect(labelRect.height, closeTo(measure.height, .5));
      expect(labelRect.left, greaterThanOrEqualTo(rects[index].left));
      expect(labelRect.right, lessThanOrEqualTo(rects[index].right));
      for (var i = 0; i < rects.length; i++) {
        expect(tester.getRect(_tab(i)), rects[i]);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('dock semantics and keyboard selection use one target per tab', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    void expectSelected(String current) {
      for (final label in ['Home', 'Servers', 'Settings']) {
        final finder = find.bySemanticsLabel(label);
        expect(finder, findsOneWidget);
        final data = tester.getSemantics(finder).getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(
          data.flagsCollection.isSelected,
          label == current ? Tristate.isTrue : Tristate.isFalse,
        );
      }
    }

    expectSelected('Home');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expectSelected('Servers');
    expect(find.text('Fixture page 1'), findsOneWidget);
    expect(find.text('Fixture page 0'), findsNothing);
  });

  testWidgets('drag beyond touch slop cancels a dock press', (tester) async {
    await tester.pumpWidget(_app());
    final home = tester.getRect(_indicator);
    final gesture = await tester.startGesture(tester.getCenter(_tab(2)));
    await tester.pump(const Duration(milliseconds: 35));
    await gesture.moveBy(const Offset(-42, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(_indicator), home);
    expect(find.text('Fixture page 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('dock text and active icon contrast in light, dark and AMOLED', (
    tester,
  ) async {
    double ratio(Color first, Color second) {
      final a = first.computeLuminance();
      final b = second.computeLuminance();
      return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
    }

    for (final theme in [
      expressiveTheme(brightness: Brightness.light),
      expressiveTheme(brightness: Brightness.dark),
      expressiveTheme(brightness: Brightness.dark, amoled: true),
      expressiveTheme(
        brightness: Brightness.dark,
        seed: const Color(0xff476e4c),
      ),
    ]) {
      await tester.pumpWidget(_app(reduced: true, theme: theme));
      final background = tester.widget<Material>(_dock).color!;
      for (final label in ['Home', 'Servers', 'Settings']) {
        final foreground = tester.widget<Text>(find.text(label)).style!.color!;
        expect(ratio(foreground, background), greaterThanOrEqualTo(4.5));
      }
      final pill = tester.widget<DecoratedBox>(_indicator);
      final markColor = (pill.decoration as BoxDecoration).color!;
      final icon = tester.widget<Icon>(find.byIcon(Icons.home_rounded)).color!;
      expect(ratio(icon, markColor), greaterThanOrEqualTo(4.5));
    }
  });
}
