import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _tab(int index) => find.byKey(ValueKey('home-tab-$index'));
Finder _page(int index) => find.byKey(ValueKey('exercise-page-$index'));

// Sample the actual painted outline rather than its class name or corner
// tokens. This catches shapes that are nominally different but visually
// indistinguishable, and works for both legacy and modern decorations.
Path _markerPath(WidgetTester tester, Finder marker, TextDirection direction) {
  final decoration = tester.widget<DecoratedBox>(marker).decoration;
  return decoration.getClipPath(
    Offset.zero & tester.getSize(marker),
    direction,
  );
}

List<bool> _silhouette(
  WidgetTester tester,
  Finder marker,
  TextDirection direction,
) {
  final path = _markerPath(tester, marker, direction);
  final size = tester.getSize(marker);
  const samples = 40;
  return [
    for (var y = 0; y < samples; y++)
      for (var x = 0; x < samples; x++)
        path.contains(
          Offset(
            (x + .5) * size.width / samples,
            (y + .5) * size.height / samples,
          ),
        ),
  ];
}

double _shapeDifference(List<bool> before, List<bool> after) {
  assert(before.length == after.length);
  var different = 0;
  for (var i = 0; i < before.length; i++) {
    if (before[i] != after[i]) different++;
  }
  return different / before.length;
}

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
    'station travels and morphs continuously while selections and targets remain fixed',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(reduceMotion: false, fourDestinations: true),
      );
      final targets = [for (var i = 0; i < 4; i++) tester.getRect(_tab(i))];
      final icons = [
        for (var i = 0; i < 4; i++) find.byKey(ValueKey('home-dock-icon-$i')),
      ];
      final iconCenters = [for (final icon in icons) tester.getCenter(icon)];
      final marker = find.byKey(const ValueKey('home-dock-active-pill'));
      List<bool> silhouette() => _silhouette(tester, marker, TextDirection.ltr);
      void expectSelected(int selected) {
        for (var i = 0; i < 4; i++) {
          final destination = tester.getSemantics(_tab(i));
          expect(
            destination.flagsCollection.isSelected,
            i == selected ? Tristate.isTrue : Tristate.isFalse,
          );
        }
      }

      void expectFixedTargets() {
        expect(marker, findsOneWidget);
        for (var i = 0; i < 4; i++) {
          expect(tester.getRect(_tab(i)), targets[i]);
          expect(icons[i], findsOneWidget);
          expect(tester.getCenter(icons[i]), iconCenters[i]);
        }
      }

      expect(tester.getSize(marker), const Size(44, 42));
      final stationShapes = <int, List<bool>>{0: silhouette()};
      final stationPaths = <int, Path>{
        0: _markerPath(tester, marker, TextDirection.ltr),
      };
      expectSelected(0);
      var previous = 0;
      for (final next in [3, 1, 2, 0]) {
        final from = tester.getRect(marker);
        final fromShape = silhouette();
        expect(from.center.dx, closeTo(targets[previous].center.dx, 1));
        await tester.tap(_tab(next));
        await tester.pump();
        expectSelected(next);
        expectFixedTargets();
        expect(
          tester.getRect(marker),
          from,
          reason: 'Selection must not teleport the visible plate.',
        );
        expect(
          silhouette(),
          orderedEquals(fromShape),
          reason: 'The new motion starts at the painted outline.',
        );
        final to = targets[next].center.dx;
        final low = from.center.dx < to ? from.center.dx : to;
        final high = from.center.dx > to ? from.center.dx : to;
        var sawTransit = false;
        var sawCompression = false;
        var sawMorph = false;
        List<bool>? arrivedShape;
        for (var frame = 0; frame < 24; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expectFixedTargets();
          expectSelected(next);
          final pose = tester.getRect(marker);
          expect(pose.center.dx, inInclusiveRange(low - .1, high + .1));
          if (pose.center.dx > low + 1 && pose.center.dx < high - 1) {
            sawTransit = true;
            if (pose.width < from.width - 3 || pose.height < from.height - 3) {
              sawCompression = true;
            }
            if (_shapeDifference(silhouette(), fromShape) > .04) {
              sawMorph = true;
            }
          }
          if ((pose.center.dx - to).abs() <= 1) {
            arrivedShape ??= silhouette();
          }
        }
        expect(sawTransit, isTrue, reason: 'The marker crosses the gap.');
        expect(
          sawCompression,
          isTrue,
          reason: 'The shape visibly compresses while crossing.',
        );
        expect(
          sawMorph,
          isTrue,
          reason: 'The outline changes continuously during travel.',
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(marker).center, iconCenters[next]);
        expect(tester.getSize(marker), const Size(44, 42));
        stationShapes[next] = silhouette();
        expect(arrivedShape, isNotNull);
        expect(
          _shapeDifference(arrivedShape!, stationShapes[next]!),
          greaterThan(.02),
          reason:
              'Once the plate arrives, Station $next must visibly unfold into its resting shape.',
        );
        stationPaths[next] = _markerPath(tester, marker, TextDirection.ltr);
        previous = next;
      }
      expect(stationShapes, hasLength(4));
      for (var a = 0; a < 4; a++) {
        for (var b = a + 1; b < 4; b++) {
          expect(
            _shapeDifference(stationShapes[a]!, stationShapes[b]!),
            greaterThan(.055),
            reason:
                'Station $a and $b must look substantially different, not merely have different corners.',
          );
        }
      }
      final serverBounds = stationPaths[1]!.getBounds();
      expect(
        serverBounds.width / serverBounds.height,
        greaterThan(1.25),
        reason: 'Servers must visibly form a wide capsule.',
      );
      // The visible contours have recognizable landmarks, rather than only
      // different mask areas: a broad square, a low capsule, a soft diamond
      // and an eight-lobed bloom with valleys between its rounded lobes.
      bool has(int station, double x, double y) =>
          stationPaths[station]!.contains(Offset(x * 44, y * 42));
      for (var index = 0; index < 4; index++) {
        expect(has(index, .5, .5), isTrue);
      }
      expect(has(0, .13, .13), isTrue, reason: 'Home has broad shoulders.');
      expect(has(1, .5, .025), isFalse, reason: 'Servers capsule is low.');
      expect(has(2, .5, .025), isTrue, reason: 'Routes reaches its top tip.');
      expect(has(2, .13, .13), isFalse, reason: 'Routes has diamond corners.');
      expect(
        has(3, .916, .672),
        isFalse,
        reason: 'Settings flower has a valley between lobes.',
      );
      expect(
        has(3, .832, .832),
        isTrue,
        reason: 'Settings has diagonal lobes.',
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'enabling reduced motion during transit snaps one marker to the selected station',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(reduceMotion: false, fourDestinations: true),
      );
      final marker = find.byKey(const ValueKey('home-dock-active-pill'));
      final home = tester.getCenter(_tab(0)).dx;
      final settings = tester.getCenter(_tab(3)).dx;
      await tester.tap(_tab(3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      expect(
        tester.getCenter(marker).dx,
        allOf(greaterThan(home + 1), lessThan(settings - 1)),
        reason: 'Confirm the accessibility setting changes while in transit.',
      );

      await tester.pumpWidget(_app(reduceMotion: true, fourDestinations: true));
      expect(marker, findsOneWidget);
      expect(tester.getCenter(marker).dx, closeTo(settings, .01));
      expect(tester.getSize(marker), const Size(44, 42));
      for (var i = 0; i < 4; i++) {
        expect(_page(i).hitTestable(), i == 3 ? findsOneWidget : findsNothing);
      }
      await tester.pumpAndSettle();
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

        List<bool> silhouette() => _silhouette(tester, pill, direction);

        Future<void> retarget(int next) async {
          final before = pageFrames();
          final markerBefore = tester.getRect(pill);
          final shapeBefore = silhouette();
          await tester.tap(_tab(next));
          await tester.pump();
          expect(pill, findsOneWidget);
          expect(
            tester.getRect(pill),
            markerBefore,
            reason: 'Retarget smoothly from the actual painted position.',
          );
          expect(
            silhouette(),
            orderedEquals(shapeBefore),
            reason: 'Retarget smoothly from the actual painted contour.',
          );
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
        final transitCenter = tester.getRect(pill).center.dx;
        final homeCenter = targets[0].center.dx;
        final settingsCenter = targets[2].center.dx;
        expect(
          transitCenter,
          direction == TextDirection.ltr
              ? allOf(greaterThan(homeCenter + 1), lessThan(settingsCenter - 1))
              : allOf(
                  lessThan(homeCenter - 1),
                  greaterThan(settingsCenter + 1),
                ),
          reason:
              'At 80 ms the marker is between stations in either direction.',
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
