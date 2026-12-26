import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _tab(int index) => find.byKey(ValueKey('home-tab-$index'));
Finder _page(int index) => find.byKey(ValueKey('exercise-page-$index'));

Widget _app({required bool reduceMotion}) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.light),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: const TextScaler.linear(1.7),
      disableAnimations: reduceMotion,
    ),
    child: child!,
  ),
  home: const _Harness(),
);

class _Harness extends StatefulWidget {
  const _Harness();

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int _index = 0;

  @override
  Widget build(BuildContext context) => ExpressiveHomeTabs(
    selectedIndex: _index,
    onSelect: (index) => setState(() => _index = index),
    pages: const [
      _Page(key: ValueKey('exercise-page-0')),
      _Page(key: ValueKey('exercise-page-1')),
      _Page(key: ValueKey('exercise-page-2')),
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
  const fixture = Size(320, 640);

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
        expect(rect.height, greaterThanOrEqualTo(44));
        expect(rect.width, greaterThanOrEqualTo(44));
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
