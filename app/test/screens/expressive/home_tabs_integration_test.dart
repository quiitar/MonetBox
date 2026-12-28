import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _tab(int index) => find.byKey(ValueKey('home-tab-$index'));
Finder _page(int index) => find.byKey(ValueKey('exercise-page-$index'));

Widget _app({
  required bool reduceMotion,
  TextDirection direction = TextDirection.ltr,
  bool fourDestinations = false,
}) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.light),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: const TextScaler.linear(1.7),
      disableAnimations: reduceMotion,
    ),
    child: Directionality(textDirection: direction, child: child!),
  ),
  home: _Harness(fourDestinations: fourDestinations),
);

class _Harness extends StatefulWidget {
  const _Harness({required this.fourDestinations});

  final bool fourDestinations;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int _index = 0;

  @override
  Widget build(BuildContext context) => ExpressiveHomeTabs(
    selectedIndex: _index,
    onSelect: (index) => setState(() => _index = index),
    pages: [
      const _Page(key: ValueKey('exercise-page-0')),
      const _Page(key: ValueKey('exercise-page-1')),
      const _Page(key: ValueKey('exercise-page-2')),
      if (widget.fourDestinations)
        const _Page(key: ValueKey('exercise-page-3')),
    ],
  );
}

class _Page extends StatefulWidget {
  const _Page({super.key});

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int count = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: IconButton(
      onPressed: () => setState(() => count++),
      tooltip: 'Count: $count',
      icon: const Icon(Icons.add),
    ),
  );
}

void main() {
  testWidgets(
    'four destinations preserve the active screen and back returns home at compact size',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(_app(reduceMotion: true, fourDestinations: true));
      expect(tester.takeException(), isNull);
      for (final index in [0, 1, 2, 3]) {
        expect(_tab(index), findsOneWidget);
        expect(tester.getSize(_tab(index)).width, greaterThanOrEqualTo(48));
      }
      await tester.tap(_tab(2));
      await tester.pumpAndSettle();
      expect(_page(2), findsOneWidget);
      expect(_page(3), findsNothing);
      await tester.tap(find.byTooltip('Count: 0'));
      await tester.pump();
      await tester.tap(_tab(3));
      await tester.pumpAndSettle();
      expect(_page(3), findsOneWidget);
      await tester.tap(_tab(2));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Count: 1'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_page(0), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'station selects immediately, morphs only its corners, and never moves tap targets',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(reduceMotion: false, fourDestinations: true),
      );
      final targets = [for (var i = 0; i < 4; i++) tester.getRect(_tab(i))];
      final marker = find.byKey(const ValueKey('home-dock-active-pill'));
      BorderRadius radii() =>
          (tester.widget<DecoratedBox>(marker).decoration as BoxDecoration)
              .borderRadius!
              .resolve(TextDirection.ltr);
      expect(tester.getSize(marker), const Size(44, 42));
      expect(radii().topRight.x, closeTo(8, .01));
      expect(radii().topLeft.x, closeTo(16, .01));
      for (final next in [3, 1, 2]) {
        await tester.tap(_tab(next));
        await tester.pump();
        expect(marker, findsOneWidget);
        expect(
          tester.getRect(marker).center.dx,
          closeTo(targets[next].center.dx, 1),
        );
        expect(tester.getSize(marker), const Size(44, 42));
        final icon = find.byKey(ValueKey('home-dock-icon-$next'));
        expect(tester.getRect(icon).center, tester.getRect(marker).center);
        expect(radii().topRight.x, greaterThan(8));
        await tester.pump(const Duration(milliseconds: 32));
        expect(
          tester.getRect(marker).center.dx,
          closeTo(targets[next].center.dx, 1),
        );
        expect(tester.getSize(marker), const Size(44, 42));
        for (var i = 0; i < 4; i++) {
          expect(tester.getRect(_tab(i)), targets[i]);
        }
      }
      await tester.pumpAndSettle();
      expect(radii().topRight.x, closeTo(8, .01));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  const fixture = Size(320, 640);

  for (final (width, direction) in [
    (400.0, TextDirection.ltr),
    (320.0, TextDirection.rtl),
  ]) {
    testWidgets(
      'integrated station dock respects insets and retargets without ghosting ($width $direction)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 680);
        tester.view.padding = const FakeViewPadding(bottom: 24);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetPadding);
        await tester.pumpWidget(
          _app(reduceMotion: false, direction: direction),
        );
        await tester.pumpAndSettle();
        final dock = find.byKey(const ValueKey('home-floating-dock'));
        final pill = find.byKey(const ValueKey('home-dock-active-pill'));
        final dockRect = tester.getRect(dock);
        final initial = tester.getRect(pill);
        expect(dockRect.left, closeTo(0, .1));
        expect(dockRect.right, closeTo(width, .1));
        expect(dockRect.bottom, closeTo(680, .1));
        final targets = [
          for (var index = 0; index < 3; index++) tester.getRect(_tab(index)),
        ];
        expect(
          targets.every(
            (rect) =>
                rect.width >= 48 &&
                rect.height >= 48 &&
                rect.bottom <= 680 - 24,
          ),
          isTrue,
        );
        expect(initial.center.dx, closeTo(targets[0].center.dx, 1));
        List<({double opacity, double offset})> pageFrames() => [
          for (var index = 0; index < 3; index++)
            (() {
              final layer = tester.widget<Opacity>(
                find.byKey(
                  ValueKey('home-page-opacity-$index'),
                  skipOffstage: false,
                ),
              );
              return (
                opacity: layer.opacity,
                offset: (layer.child! as Transform).transform.storage[12],
              );
            })(),
        ];
        void sample() {
          final rect = tester.getRect(pill);
          expect(rect.left, greaterThanOrEqualTo(dockRect.left));
          expect(rect.right, lessThanOrEqualTo(dockRect.right));
          for (var index = 0; index < 3; index++) {
            expect(tester.getRect(_tab(index)), targets[index]);
          }
          final opacities = pageFrames().map((frame) => frame.opacity).toList()
            ..sort((a, b) => b.compareTo(a));
          expect(
            opacities[1],
            lessThanOrEqualTo(.08),
            reason:
                'Two readable text layers must never ghost over one another.',
          );
          expect(
            opacities[2],
            0,
            reason: 'Rapid navigation must not stack three page layers.',
          );
          expect(
            opacities[0],
            greaterThan(0),
            reason: 'Fade-through must not blank every layer.',
          );
          expect(tester.takeException(), isNull);
        }

        Future<void> retarget(int next) async {
          final before = pageFrames();
          await tester.tap(_tab(next));
          await tester.pump();
          final after = pageFrames();
          for (var i = 0; i < 3; i++) {
            if (before[i].opacity > .08) {
              expect(after[i].opacity, closeTo(before[i].opacity, .002));
              expect(after[i].offset, closeTo(before[i].offset, .02));
            }
          }
          sample();
        }

        await tester.tap(_tab(2));
        for (var frame = 0; frame < 5; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          sample();
        }
        expect(
          tester.getRect(pill).center.dx,
          closeTo(targets[2].center.dx, 1),
        );
        await retarget(1);
        await tester.pump(const Duration(milliseconds: 32));
        sample();
        await retarget(0);
        for (var frame = 0; frame < 14; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          sample();
        }
        await tester.pumpAndSettle();
        expect(
          tester.getRect(pill).center.dx,
          closeTo(targets[0].center.dx, 1),
        );
        expect(_page(0).hitTestable(), findsOneWidget);
        expect(_page(1).hitTestable(), findsNothing);
        expect(_page(2).hitTestable(), findsNothing);
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.pumpWidget(_app(reduceMotion: true, direction: direction));
        await tester.tap(_tab(2));
        // Presentation must snap on the first frame; native, non-spatial
        // pressed/focus feedback may finish separately afterwards.
        await tester.pump();
        expect(
          tester.getRect(pill).center.dx,
          closeTo(targets[2].center.dx, 1),
        );
        for (var i = 0; i < 3; i++) {
          final layer = tester.widget<Opacity>(
            find.byKey(ValueKey('home-page-opacity-$i'), skipOffstage: false),
          );
          expect(layer.opacity, i == 2 ? 1 : 0);
          expect(
            _page(i).hitTestable(),
            i == 2 ? findsOneWidget : findsNothing,
          );
        }
        // The native stationary Material state layer may fade for 200 ms;
        // the indicator and page geometry above have already snapped.
        expect(await tester.pumpAndSettle(), lessThanOrEqualTo(4));
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final reduceMotion in [false, true]) {
    testWidgets('320dp at 1.7x: three tabs, state retained, reduced motion = '
        '$reduceMotion', (tester) async {
      Future<int> settle() => tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = fixture;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_app(reduceMotion: reduceMotion));
      await settle();

      for (var index = 0; index < 3; index++) {
        expect(_tab(index).hitTestable(), findsOneWidget);
        final rect = tester.getRect(_tab(index));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(fixture.width));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.width, greaterThanOrEqualTo(48));
      }
      expect(_tab(3), findsNothing);
      expect(find.byType(Drawer), findsNothing);

      final counter = find.descendant(
        of: _page(0),
        matching: find.byTooltip('Count: 0'),
      );
      await tester.tap(counter.hitTestable());
      await settle();

      // Switch again before the previous transition can finish.
      await tester.tap(_tab(1).hitTestable());
      await tester.pump(const Duration(milliseconds: 32));
      await tester.tap(_tab(2).hitTestable());
      await settle();
      expect(_page(2).hitTestable(), findsOneWidget);
      expect(_page(0).hitTestable(), findsNothing);

      await tester.binding.handlePopRoute();
      await settle();
      expect(_page(0).hitTestable(), findsOneWidget);

      await tester.tap(_tab(1).hitTestable());
      await settle();
      expect(_page(1).hitTestable(), findsOneWidget);

      await tester.tap(_tab(0).hitTestable());
      await settle();
      expect(
        find.descendant(of: _page(0), matching: find.byTooltip('Count: 1')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }
}
