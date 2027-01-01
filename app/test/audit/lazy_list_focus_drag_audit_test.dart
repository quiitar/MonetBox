import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/lazy_list_focus.dart';

void main() {
  testWidgets('focus does not cancel an accepted but not-yet-moving drag', (
    tester,
  ) async {
    final controller = ScrollController();
    final listKey = GlobalKey();
    final keys = {for (var index = 0; index < 140; index++) index: GlobalKey()};
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            key: listKey,
            controller: controller,
            itemCount: keys.length,
            itemBuilder: (_, index) => SizedBox(
              key: keys[index],
              height: 70 + (index % 2) * 70,
              child: Text('Fixture $index'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    var cancelled = false;
    final position = controller.position;
    // Flutter's recognizer starts this activity before the first offset update.
    final drag = position.drag(DragStartDetails(), () => cancelled = true);
    expect(position.isScrollingNotifier.value, isTrue);
    expect(position.userScrollDirection, ScrollDirection.idle);
    final focus = focusLazyListItem(
      controller: controller,
      listKey: listKey,
      itemKey: keys[120]!,
      index: 120,
      isCurrent: () => true,
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final found = await focus;
    final wasCancelled = cancelled;
    debugPrint(
      'review focus result=$found; drag cancelled=$wasCancelled; offset=${position.pixels}',
    );
    if (!cancelled) drag.cancel();
    expect(found, isFalse);
    expect(wasCancelled, isFalse);
    expect(tester.takeException(), isNull);
  });
}
