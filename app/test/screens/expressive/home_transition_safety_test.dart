import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  Widget app(int initial, VoidCallback action) {
    var index = initial;
    return MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      home: StatefulBuilder(
        builder: (context, setState) => ExpressiveHomeTabs(
          selectedIndex: index,
          onSelect: (i) => setState(() => index = i),
          pages: [
            Center(
              child: SizedBox(
                width: 240,
                height: 180,
                child: ElevatedButton(
                  onPressed: action,
                  child: const Text('new action'),
                ),
              ),
            ),
            const Center(child: Text('old pane')),
            const SizedBox(),
            const SizedBox(),
          ],
        ),
      ),
    );
  }

  testWidgets('invisible incoming page ignores new pointers until visible', (
    t,
  ) async {
    var calls = 0;
    await t.pumpWidget(app(1, () => calls++));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('home-tab-0')));
    await t.pump();
    expect(
      t
          .widget<Opacity>(find.byKey(const ValueKey('home-page-opacity-0')))
          .opacity,
      0,
    );
    expect(
      t
          .widget<Opacity>(find.byKey(const ValueKey('home-page-opacity-1')))
          .opacity,
      greaterThan(0),
    );
    await t.tap(find.text('new action'), warnIfMissed: false);
    expect(calls, 0);
    await t.pumpAndSettle();
    await t.tap(find.text('new action'));
    expect(calls, 1);
  });
  testWidgets('exit hint dismissed when leaving Home', (t) async {
    await t.pumpWidget(app(0, () {}));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Press back again to exit'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('home-tab-3')));
    await t.pump();
    // Closing starts in a post-frame callback. The first subsequent
    // ticker tick establishes its start time; pump animation frames.
    expect(
      t.widget<SnackBar>(find.byType(SnackBar)).animation!.status,
      AnimationStatus.reverse,
    );
    expect(
      await t.pumpAndSettle(const Duration(milliseconds: 16)),
      lessThan(24),
    );
    expect(find.text('Press back again to exit'), findsNothing);
  });
}
