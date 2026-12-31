import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/node_warning.dart';
import 'package:lxbox/screens/subscription_detail_screen/widgets/node_warnings_sheet.dart';
import 'package:lxbox/services/contract/registry.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';

import '../support/secondary_compact_fixture.dart';

const _warning = RegistryWarning(
  code: 'transport_unsupported',
  path: 'transport.type',
  params: {'transport': 'quic', 'fallback': 'ws'},
);

void main() {
  setUpAll(() async => ContractRegistry.I.loadFromDirectory('assets/contract'));
  tearDownAll(ContractRegistry.I.resetForTesting);
  for (final direction in TextDirection.values) {
    testWidgets('Node warning actions fit narrow enlarged $direction', (
      tester,
    ) async {
      await prepareCompactRu(tester);
      var writes = 0;
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            writes++;
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        compactRuApp(
          const Scaffold(body: NodeWarningsSheet([_warning])),
          direction,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        Directionality.of(tester.element(find.byType(NodeWarningsSheet))),
        direction,
      );
      expect(tester.takeException(), isNull);
      final copy = find.byKey(const ValueKey('notification-copy'));
      final details = find
          .ancestor(
            of: find.text(getLocalText.s('Details')),
            matching: find.byWidgetPredicate((w) => w is TextButton),
          )
          .first;
      for (final button in [details, copy]) {
        await revealCompact(tester, button);
        expectHorizontallyVisible(tester, button);
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      }
      // Do not open the external documentation URL.
      await revealCompact(tester, copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(copied, contains('transport_unsupported'));
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'Node warning actions keep 48dp touch targets at regular text scale $direction',
      (tester) async {
        await prepareCompactRu(tester);
        await tester.pumpWidget(
          compactRuApp(
            const Scaffold(body: NodeWarningsSheet([_warning])),
            direction,
            textScale: 1.0,
          ),
        );
        await tester.pumpAndSettle();
        final copy = find.byKey(const ValueKey('notification-copy'));
        final details = find
            .ancestor(
              of: find.text(getLocalText.s('Details')),
              matching: find.byWidgetPredicate((w) => w is TextButton),
            )
            .first;
        for (final button in [details, copy]) {
          await revealCompact(tester, button);
          expectHorizontallyVisible(tester, button);
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
