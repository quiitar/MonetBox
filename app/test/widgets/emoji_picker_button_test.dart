import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/node_emoji.dart';
import 'package:lxbox/widgets/emoji_picker_button.dart';

void main() {
  void viewport(WidgetTester t, {required Size size, double bottomInset = 0}) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    t.view.padding = FakeViewPadding(top: 24, bottom: bottomInset);
    t.view.viewPadding = FakeViewPadding(top: 24, bottom: bottomInset);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetPadding);
    addTearDown(t.view.resetViewPadding);
  }

  Future<void> mount(
    WidgetTester t,
    ValueChanged<String> onPick, {
    double scale = 1,
    ValueNotifier<bool>? showButton,
  }) async {
    final button = EmojiPickerButton(onPick: onPick);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: showButton == null
                ? button
                : ValueListenableBuilder<bool>(
                    valueListenable: showButton,
                    builder: (_, visible, _) =>
                        visible ? button : const SizedBox.shrink(),
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester t) async {
    await t.tap(find.byType(EmojiPickerButton));
    await t.pumpAndSettle();
  }

  testWidgets('large-text palette scrolls to the last emoji', (t) async {
    viewport(t, size: const Size(320, 360), bottomInset: 24);
    final selections = <String>[];
    await mount(t, selections.add, scale: 2);
    await open(t);

    final last = find.text(kEmojiPalette.last);
    expect(last, findsOneWidget);
    final scroll = find.byType(Scrollable);
    for (
      var swipe = 0;
      swipe < 10 && last.hitTestable().evaluate().isEmpty;
      swipe++
    ) {
      if (scroll.evaluate().isEmpty) break;
      await t.drag(scroll, const Offset(0, -100));
      await t.pumpAndSettle();
    }
    expect(last.hitTestable(), findsOneWidget);
    await t.tap(last);
    await t.pumpAndSettle();
    expect(selections, [kEmojiPalette.last]);
    expect(find.byType(BottomSheet), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('normal palette shows all emoji and selects the tapped value', (
    t,
  ) async {
    viewport(t, size: const Size(400, 800));
    final selections = <String>[];
    await mount(t, selections.add);
    await open(t);
    for (final emoji in kEmojiPalette) {
      expect(find.text(emoji).hitTestable(), findsOneWidget);
    }
    await t.tap(find.text(kEmojiPalette[2]));
    await t.pumpAndSettle();
    expect(selections, [kEmojiPalette[2]]);

    await open(t);
    await t.tapAt(const Offset(20, 40));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(selections, [kEmojiPalette[2]]);
    expect(t.takeException(), isNull);
  });

  testWidgets('emoji targets keep a 48dp minimum at small font size', (
    t,
  ) async {
    viewport(t, size: const Size(400, 800));
    await mount(t, (_) {}, scale: .75);
    await open(t);
    for (final emoji in kEmojiPalette) {
      final target = find
          .ancestor(of: find.text(emoji), matching: find.byType(InkWell))
          .first;
      final size = t.getSize(target);
      expect(size.width, greaterThanOrEqualTo(48), reason: emoji);
      expect(size.height, greaterThanOrEqualTo(48), reason: emoji);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('palette does not notify a disposed originating button', (
    t,
  ) async {
    viewport(t, size: const Size(400, 800));
    final selections = <String>[];
    final showButton = ValueNotifier(true);
    addTearDown(showButton.dispose);
    await mount(t, selections.add, showButton: showButton);
    await open(t);
    showButton.value = false;
    await t.pumpAndSettle();
    expect(find.byType(EmojiPickerButton), findsNothing);
    await t.tap(find.text(kEmojiPalette.first));
    await t.pumpAndSettle();
    expect(selections, isEmpty);
    expect(t.takeException(), isNull);
  });
}
