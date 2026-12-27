import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Widget _app(
  SubscriptionIdentityOverride initial,
  Future<void> Function(SubscriptionIdentityOverride) save,
) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.dark, amoled: true),
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: const TextScaler.linear(1.7),
      disableAnimations: true,
    ),
    child: navigator!,
  ),
  home: DeviceIdentityScreen(
    initialProfile: initial,
    onSave: save,
    loadHeaders: () async => <String, String>{},
  ),
);

void _smallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'empty device prioritizes generation without changing send state',
    (tester) async {
      _smallPhone(tester);
      const initial = SubscriptionIdentityOverride(
        userAgent: 'Demo/1.0',
        deviceModel: 'Demo',
      );
      final saves = <SubscriptionIdentityOverride>[];
      await tester.pumpWidget(_app(initial, (p) async => saves.add(p)));
      final generate = find.byKey(const ValueKey('device-generate'));
      final copy = find.byKey(const ValueKey('device-copy'));
      final import = find.byKey(const ValueKey('device-import'));
      final send = find.byKey(const ValueKey('device-send-hwid'));
      expect(generate.hitTestable(), findsOneWidget);
      expect(import.hitTestable(), findsOneWidget);
      expect(copy, findsNothing);
      expect(send.hitTestable(), findsOneWidget);
      expect(tester.getSize(generate).width, tester.getSize(import).width);
      expect(tester.getSize(generate).height, greaterThanOrEqualTo(48));

      await tester.tap(generate);
      await tester.tap(generate, warnIfMissed: false);
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(find.text('Generate a new HWID?'), findsOneWidget);
      expect(saves, isEmpty);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(saves, isEmpty);
      expect(generate.hitTestable(), findsOneWidget);

      await tester.tap(generate);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.widgetWithText(FilledButton, 'Generate'),
        ),
      );
      await tester.pumpAndSettle();
      expect(saves, hasLength(1));
      expect(saves.single.hwid, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(saves.single, initial.copyWith(hwid: saves.single.hwid));
      expect(generate, findsNothing);
      expect(copy.hitTestable(), findsOneWidget);
      expect(tester.getSize(copy).width, tester.getSize(import).width);

      final regenerate = find.text('Regenerate');
      await tester.tap(regenerate);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.widgetWithText(FilledButton, 'Regenerate'),
        ),
      );
      await tester.pumpAndSettle();
      expect(saves, hasLength(2));
      expect(saves.last.hwid, isNot(saves.first.hwid));
      expect(saves.last, initial.copyWith(hwid: saves.last.hwid));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sending from an empty device still generates a usable identifier',
    (tester) async {
      _smallPhone(tester);
      const initial = SubscriptionIdentityOverride(userAgent: 'Demo/1.0');
      final saves = <SubscriptionIdentityOverride>[];
      await tester.pumpWidget(_app(initial, (value) async => saves.add(value)));
      final send = find.byKey(const ValueKey('device-send-hwid'));
      expect(send.hitTestable(), findsOneWidget);
      expect(tester.widget<SwitchListTile>(send).value, isFalse);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(saves, hasLength(1));
      expect(saves.single.hwid, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(
        saves.single,
        initial.copyWith(sendHwid: true, hwid: saves.single.hwid),
      );
      // The row may move down when the card gains the copy/regenerate controls;
      // check the same actual switch state now saved in the UI.
      expect(tester.widget<SwitchListTile>(send).value, isTrue);
      expect(find.byKey(const ValueKey('device-copy')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
