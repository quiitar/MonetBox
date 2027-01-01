import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/picker_search.dart';

const _openSheet = ValueKey('open-picker');
const _query = ValueKey('picker-search-field');
const _target = ValueKey('target-picker-row');

void main() {
  void viewport(WidgetTester t, Size size) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetViewPadding);
    addTearDown(t.view.resetPadding);
    addTearDown(t.view.resetViewInsets);
  }

  PickerItem row(String title, {Key? key}) => PickerItem(
    search: [title],
    build: (context) => ListTile(
      key: key,
      title: Text(title),
      onTap: () => Navigator.pop(context, title),
    ),
  );

  Future<void> settleRoute(WidgetTester t) async {
    // The test fixes reduced motion for route transitions. Pump the route,
    // autofocus/IME metrics and subsequent layout without waiting for the
    // focused text field's repeating caret animation to become idle.
    for (var frame = 0; frame < 4; frame++) {
      await t.pump();
    }
  }

  Future<void> mount(
    WidgetTester t,
    List<String> selected, {
    double scale = 1,
    bool startSearching = true,
    bool showDragHandle = false,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: showDragHandle
            ? ThemeData(
                bottomSheetTheme: const BottomSheetThemeData(
                  showDragHandle: true,
                ),
              )
            : null,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => TextButton(
                key: _openSheet,
                onPressed: () async {
                  final result = await showPickerSheet<String>(
                    context: context,
                    builder: (_) => SearchablePickerSheet(
                      title: 'Choose item',
                      startSearching: startSearching,
                      maxHeightFactor: .75,
                      sections: [
                        PickerSection(
                          items: [
                            row('Matching item', key: _target),
                            for (var i = 0; i < 30; i++) row('Ordinary $i'),
                          ],
                        ),
                      ],
                    ),
                  );
                  if (result != null) selected.add(result);
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(_openSheet));
    await settleRoute(t);
  }

  for (final (size, keyboard, scale) in [
    (const Size(640, 360), 210.0, 1.7),
    (const Size(400, 800), 400.0, 2.0),
  ]) {
    testWidgets('search result stays usable above IME: $size', (t) async {
      viewport(t, size);
      final selected = <String>[];
      await mount(t, selected, scale: scale);
      await t.enterText(find.byKey(_query), 'Matching');
      await settleRoute(t);

      t.view.viewInsets = FakeViewPadding(bottom: keyboard);
      t.view.padding = const FakeViewPadding(top: 24);
      await settleRoute(t);

      expect(t.takeException(), isNull);
      final field = find.byKey(_query);
      final target = find.byKey(_target);
      expect(field.hitTestable(), findsOneWidget);
      expect(
        find.byKey(const ValueKey('picker-search-clear')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('picker-search-close')).hitTestable(),
        findsOneWidget,
      );
      expect(target.hitTestable(), findsOneWidget);
      expect(t.getRect(field).top, greaterThanOrEqualTo(24));
      expect(
        t.getRect(target).bottom,
        lessThanOrEqualTo(size.height - keyboard + .01),
      );
      await t.tap(target);
      await settleRoute(t);
      expect(selected, ['Matching item']);
      expect(find.byType(BottomSheet), findsNothing);
    });
  }

  testWidgets('picker without keyboard retains the 75% total height cap', (
    t,
  ) async {
    viewport(t, const Size(400, 800));
    final selected = <String>[];
    await mount(t, selected, startSearching: false);

    final sheet = find.byType(BottomSheet);
    expect(t.getSize(sheet).height, closeTo(600, .01));
    expect(t.getRect(sheet).top, greaterThanOrEqualTo(24));
    expect(find.byKey(_target).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(_target));
    await settleRoute(t);
    expect(selected, ['Matching item']);
  });

  testWidgets('picker height cap includes a themed drag handle', (t) async {
    viewport(t, const Size(400, 800));
    final selected = <String>[];
    await mount(t, selected, startSearching: false, showDragHandle: true);
    expect(t.getSize(find.byType(BottomSheet)).height, closeTo(600, .01));
    expect(find.byKey(_target).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(_target));
    await settleRoute(t);
    expect(selected, ['Matching item']);
  });

  testWidgets('wide picker retains its full content width', (t) async {
    viewport(t, const Size(900, 600));
    final selected = <String>[];
    await mount(t, selected, startSearching: false);
    final target = find.byKey(_target);
    expect(t.getSize(target).width, closeTo(900, .01));
    expect(target.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(target);
    await settleRoute(t);
    expect(selected, ['Matching item']);
  });

  testWidgets('open picker follows a shorter rotated window', (t) async {
    viewport(t, const Size(400, 800));
    final selected = <String>[];
    await mount(t, selected, scale: 1.7);
    await t.enterText(find.byKey(_query), 'Matching');
    await settleRoute(t);

    t.view.physicalSize = const Size(640, 360);
    await settleRoute(t);

    final sheet = find.byType(BottomSheet);
    expect(t.getSize(sheet).height, lessThanOrEqualTo(270.01));
    expect(t.getRect(sheet).top, greaterThanOrEqualTo(24));
    final target = find.byKey(_target);
    expect(target.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(target);
    await settleRoute(t);
    expect(selected, ['Matching item']);
  });
}
