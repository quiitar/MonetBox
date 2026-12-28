import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  Widget wrap(Widget child, {bool reduce = false, double textScale = 1.7}) =>
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduce,
          ),
          child: navigator!,
        ),
        home: child,
      );

  test(
    'shared visual roles use accessible brand colors and deliberate type weights',
    () {
      for (final brightness in Brightness.values) {
        final theme = expressiveTheme(brightness: brightness);
        final colors = theme.colorScheme;
        expect(colors.primary.r, greaterThan(colors.primary.b));
        double contrast(Color first, Color second) {
          final a = first.computeLuminance();
          final b = second.computeLuminance();
          return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        }

        expect(
          contrast(colors.primary, colors.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(colors.onSurface, colors.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(theme.textTheme.titleLarge?.fontFamily, 'Onest');
        expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w600);
        expect(theme.textTheme.titleMedium?.fontWeight, FontWeight.w500);
        expect(theme.textTheme.bodyMedium?.fontWeight, FontWeight.w400);
        final field = theme.inputDecorationTheme;
        expect(field.filled, isTrue);
        expect(field.fillColor, colors.surfaceContainerLow);
        expect(field.border, isA<OutlineInputBorder>());
        expect((field.border as OutlineInputBorder).borderRadius, BorderRadius.circular(18));
        expect(theme.dialogTheme.backgroundColor, colors.surfaceContainerHigh);
        expect(theme.popupMenuTheme.color, colors.surfaceContainerHigh);
        expect(theme.progressIndicatorTheme.color, colors.primary);
        expect(theme.progressIndicatorTheme.linearTrackColor, colors.surfaceContainerHighest);
      }
      expect(
        expressiveTheme(
          brightness: Brightness.dark,
          amoled: true,
        ).colorScheme.surface,
        Colors.black,
      );
    },
  );

  testWidgets('a pill top bar fits large text and preserves its actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var taps = 0;
    await tester.pumpWidget(
      wrap(
        Scaffold(
          appBar: ExpressiveTopBar(
            title: const Text('Community network adapters'),
            leading: BackButton(onPressed: () => taps++),
            actions: [
              IconButton(
                tooltip: 'Add',
                icon: const Icon(Icons.add),
                onPressed: () => taps++,
              ),
              ExpressiveIconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () => taps++,
              ),
            ],
          ),
        ),
      ),
    );
    final title = tester.getRect(find.text('Community network adapters'));
    final addButton = tester.getRect(find.byTooltip('Add'));
    expect(title.width, greaterThan(160));
    expect(addButton.top, greaterThan(title.top));
    for (final finder in [
      find.byType(BackButton),
      find.byTooltip('Add'),
      find.byTooltip('Refresh'),
    ]) {
      expect(tester.getSize(finder).width, greaterThanOrEqualTo(44));
      await tester.tap(finder);
    }
    await tester.pumpAndSettle();
    expect(taps, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all four wrapped actions can be tapped without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: Scaffold(
          appBar: ExpressiveTopBar(
            title: const Text('Assistant'),
            actions: [
              for (var index = 0; index < 4; index++)
                MergeSemantics(
                  child: Tooltip(
                    message: 'Action $index',
                    child: Semantics(
                      child: IconButton(
                        icon: const Icon(Icons.check),
                        onPressed: () => taps.add(index),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    for (var index = 0; index < 4; index++) {
      await tester.tap(find.byTooltip('Action $index'));
    }
    await tester.pumpAndSettle();
    expect(taps, [0, 1, 2, 3]);
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown actions reflow; fitting toolbar stays inline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;
    await tester.pumpWidget(
      wrap(
        Scaffold(
          appBar: ExpressiveTopBar(
            title: const Text('Configuration'),
            actions: [
              Builder(
                builder: (_) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 170,
                      child: TextButton(
                        onPressed: () => calls++,
                        child: const Text('Save now'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'More',
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => calls++,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Save now'));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(tester.takeException(), isNull);
    // Flutter's test-only Ahem fallback uses square glyphs: at 320dp / 1.7×,
    // the old blanket inline assertion already failed on the unchanged base
    // toolbar. Load the real bundled typeface so the ordinary compact toolbar
    // is checked against its actual production typography.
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
    });
    Widget toolbar(String heading, double scale) => wrap(
      Scaffold(
        appBar: ExpressiveTopBar(
          title: Text(heading),
          automaticallyImplyLeading: false,
          actions: [
            ExpressiveIconButton(
              tooltip: 'Add',
              icon: const Icon(Icons.add),
              onPressed: () => calls++,
            ),
            ExpressiveIconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: () => calls++,
            ),
          ],
        ),
      ),
      textScale: scale,
    );
    await tester.pumpWidget(toolbar('Servers', 1));
    await tester.pumpAndSettle();
    final title = tester.getCenter(find.text('Servers'));
    for (final finder in [find.byTooltip('Add'), find.byTooltip('Refresh')]) {
      expect(tester.getCenter(finder).dy, closeTo(title.dy, 2));
      expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
      await tester.tap(finder);
    }
    await tester.pumpAndSettle();
    expect(calls, 4);
    expect(tester.takeException(), isNull);

    // A longer canonical word at the user's 1.7× text scale must get the
    // heading row to itself, rather than clipping or shrinking the text so
    // that two otherwise accessible actions stay artificially inline.
    const longTitle = 'Configuration';
    await tester.pumpWidget(toolbar(longTitle, 1.7));
    await tester.pumpAndSettle();
    final heading = tester.getRect(find.text(longTitle));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(longTitle),
    );
    final word = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: longTitle.length),
    );
    expect(word, isNotEmpty);
    expect(word.map((part) => part.top.round()).toSet(), hasLength(1));
    for (final finder in [find.byTooltip('Add'), find.byTooltip('Refresh')]) {
      expect(tester.getRect(finder).top, greaterThanOrEqualTo(heading.bottom));
      expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
      expect(finder.hitTestable(), findsOneWidget);
      await tester.tap(finder);
    }
    await tester.pumpAndSettle();
    expect(calls, 6);
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the refresh wheel finishes the turn and becomes idle', (
    tester,
  ) async {
    Widget app(bool active) => wrap(
      Scaffold(
        body: ExpressiveRotatingIcon(
          active: active,
          child: const Icon(Icons.refresh),
        ),
      ),
    );
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(milliseconds: 310));
    final animation = tester
        .widget<RotationTransition>(
          find.descendant(
            of: find.byType(ExpressiveRotatingIcon),
            matching: find.byType(RotationTransition),
          ),
        )
        .turns;
    final angleBeforeFinish = animation.value;
    expect(angleBeforeFinish, inExclusiveRange(0.0, 1.0));
    await tester.pumpWidget(app(false));
    expect(animation.value, closeTo(angleBeforeFinish, .001));
    await tester.pumpAndSettle();
    expect(animation.value, 1.0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduce motion jumps to the final visual states', (tester) async {
    Widget app(bool expanded, double fraction) => wrap(
      Scaffold(
        body: Column(
          children: [
            const ExpressiveRotatingIcon(
              active: true,
              child: Icon(Icons.refresh),
            ),
            ExpressiveProgress(value: fraction),
            ExpressiveExpansion(
              expanded: expanded,
              child: const SizedBox(height: 40, child: Text('Details')),
            ),
          ],
        ),
      ),
      reduce: true,
    );
    await tester.pumpWidget(app(false, .7));
    expect(find.text('Details'), findsNothing);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .7,
    );
    await tester.pumpWidget(app(true, .3));
    expect(find.text('Details'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .3,
    );
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(app(false, 0));
    expect(find.text('Details'), findsNothing);
  });

  testWidgets('the expressive sheet dismisses and returns a value', (
    tester,
  ) async {
    int? selected;
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await showExpressiveBottomSheet<int>(
                  context: context,
                  builder: (context) => TextButton(
                    onPressed: () => Navigator.pop(context, 3),
                    child: const Text('Select'),
                  ),
                );
              },
              child: const Text('Open sheet'),
            ),
          ),
        ),
        reduce: true,
      ),
    );
    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(selected, 3);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('a press changes shape scale without moving the hit target', (
    tester,
  ) async {
    var taps = 0;
    final key = GlobalKey();
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: ExpressivePressable(
            key: key,
            onTap: () => taps++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    final point = tester.getTopLeft(find.byKey(key)) + const Offset(1, 50);
    final gesture = await tester.startGesture(point);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final transform = find.descendant(
      of: find.byKey(key),
      matching: find.byType(Transform),
    );
    expect(
      tester.widget<Transform>(transform.first).transform.entry(0, 0),
      lessThan(1),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(
      tester.widget<Transform>(transform.first).transform.entry(0, 0),
      closeTo(1, .001),
    );
  });
}
