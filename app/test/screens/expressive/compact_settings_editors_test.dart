import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/general_tab.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';

import '../../support/secondary_compact_fixture.dart';

Widget _page(Widget tile, TextDirection direction, {double scale = 2}) =>
    compactRuApp(
      Scaffold(
        body: ListView(padding: const EdgeInsets.all(12), children: [tile]),
      ),
      direction,
      textScale: scale,
    );

void _expectWordOnOneLine(WidgetTester tester, Finder label, String word) {
  final render = tester.renderObject<RenderParagraph>(label);
  final start = render.text.toPlainText().indexOf(word);
  expect(start, greaterThanOrEqualTo(0));
  final boxes = render.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + word.length),
  );
  expect(boxes, isNotEmpty);
  expect(
    boxes.map((box) => box.top).toSet().length,
    1,
    reason: 'A whole word of the label must fit on a line: $word',
  );
  expect(render.didExceedMaxLines, isFalse);
}

void _expectEditableValueFits(WidgetTester tester) {
  final field = find.byType(EditableText);
  final widget = tester.widget<EditableText>(field);
  final editable = tester.state<EditableTextState>(field).renderEditable;
  final painter = TextPainter(
    text: TextSpan(text: widget.controller.text, style: widget.style),
    textScaler: MediaQuery.textScalerOf(tester.element(field)),
    textDirection: Directionality.of(tester.element(field)),
  )..layout();
  try {
    expect(
      editable.size.width,
      greaterThanOrEqualTo(painter.width),
      reason: 'The current number must be fully visible without scrolling',
    );
  } finally {
    painter.dispose();
  }
  final reset = find.byTooltip(getLocalText.s('Reset to default'));
  expect(tester.getSize(reset).width, greaterThanOrEqualTo(48));
  expect(tester.getSize(reset).height, greaterThanOrEqualTo(48));
  expectHorizontallyVisible(tester, field);
  expectHorizontallyVisible(tester, reset);
}

void main() {
  for (final direction in TextDirection.values) {
    for (final scale in [1.7, 2.0]) {
      testWidgets('Node budget is readable at 320 dp $scale $direction', (
        tester,
      ) async {
        await prepareCompactRu(tester);
        await tester.pumpWidget(
          _page(
            NodeBudgetTile(
              enabled: true,
              value: SettingsStorage.nodeBudgetDefault,
              onChanged: (_) {},
            ),
            direction,
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final warning = find.text(
          getLocalText.s(
            'Above %d the app may freeze or be killed by the system',
            SettingsStorage.nodeBudgetDefault,
          ),
        );
        _expectEditableValueFits(tester);
        _expectWordOnOneLine(tester, warning, 'приложение');
      });

      testWidgets('Parallel checks are readable at 320 dp $scale $direction', (
        tester,
      ) async {
        await prepareCompactRu(tester);
        await tester.pumpWidget(
          _page(
            PingConcurrencyTile(
              enabled: true,
              value: SettingsStorage.pingConcurrencyDefault,
              onChanged: (_) {},
            ),
            direction,
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectEditableValueFits(tester);
        _expectWordOnOneLine(
          tester,
          find.text(getLocalText.s('Parallel checks')),
          'Параллельные',
        );
      });
    }
  }

  testWidgets('a longer saved value fits on a narrow phone', (tester) async {
    await prepareCompactRu(tester);
    await tester.pumpWidget(
      _page(
        NodeBudgetTile(enabled: true, value: 12345, onChanged: (_) {}),
        TextDirection.ltr,
        scale: 1.0,
      ),
    );
    await tester.pumpAndSettle();
    _expectEditableValueFits(tester);
    expect(tester.takeException(), isNull);
  });

  for (final budget in [false, true]) {
    testWidgets(
      '${budget ? 'Node budget' : 'Parallel checks'} keeps wide inline layout and active draft through resize',
      (tester) async {
        await prepareCompactRu(tester);
        tester.view.physicalSize = const Size(840, 840);
        final changes = <int?>[];
        final defaultValue = budget
            ? SettingsStorage.nodeBudgetDefault
            : SettingsStorage.pingConcurrencyDefault;
        var value = defaultValue;
        await tester.pumpWidget(
          _page(
            StatefulBuilder(
              builder: (context, setState) {
                void changed(int? next) {
                  changes.add(next);
                  setState(() => value = next ?? defaultValue);
                }

                return budget
                    ? NodeBudgetTile(
                        enabled: true,
                        value: value,
                        onChanged: changed,
                      )
                    : PingConcurrencyTile(
                        enabled: true,
                        value: value,
                        onChanged: changed,
                      );
              },
            ),
            TextDirection.ltr,
            scale: 1,
          ),
        );
        await tester.pumpAndSettle();
        final title = find.text(
          getLocalText.s(budget ? 'Node budget' : 'Parallel checks'),
        );
        final field = find.byType(TextField);
        expect(
          tester.getRect(field).left,
          greaterThanOrEqualTo(tester.getRect(title).right),
        );
        expect(
          tester.getSize(field).width,
          greaterThanOrEqualTo(budget ? 72 : 56),
        );
        await tester.enterText(field, '23');
        await tester.pump();
        expect(changes, isEmpty);
        tester.view.physicalSize = const Size(320, 680);
        await tester.pumpAndSettle();
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.focusNode.hasFocus, isTrue);
        expect(editable.controller.text, '23');
        expect(
          changes,
          isEmpty,
          reason: 'Reflow must not submit an active edit',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        // Enter and blur may both submit in the existing editor. This layout
        // change must not add another write or alter the submitted value.
        expect(changes.length, inInclusiveRange(1, 2));
        expect(changes, everyElement(23));
        final submissions = changes.length;
        final reset = find.byTooltip(getLocalText.s('Reset to default'));
        await tester.ensureVisible(reset);
        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(changes.length, submissions + 1);
        expect(changes.last, isNull);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          '$defaultValue',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
