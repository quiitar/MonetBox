import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  Widget wrap(Widget child, {bool reduce = false}) => MaterialApp(
    theme: expressiveTheme(brightness: Brightness.light),
    builder: (context, navigator) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(1.7), disableAnimations: reduce),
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

  testWidgets('unknown action builders get a full row; main two stay inline', (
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
    await tester.pumpWidget(
      wrap(
        Scaffold(
          appBar: ExpressiveTopBar(
            title: const Text('Servers'),
            automaticallyImplyLeading: false,
            actions: [
              ExpressiveIconButton(
                tooltip: 'Add',
                icon: const Icon(Icons.add),
                onPressed: () {},
              ),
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
    final title = tester.getCenter(find.text('Servers'));
    for (final finder in [find.byTooltip('Add'), find.byTooltip('Refresh')]) {
      expect(tester.getCenter(finder).dy, closeTo(title.dy, 2));
    }
    expect(find.byType(Scrollable), findsNothing);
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
