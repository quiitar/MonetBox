import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/screens/subscriptions_screen/clipboard_analysis.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_import_sheet.dart';
import 'package:lxbox/screens/subscriptions_screen/paste_dialogs.dart';
import 'package:lxbox/services/lxbox_links.dart';

const _secret = 'private-token-should-not-be-shown';
const _url = 'https://example.invalid/path?auth=$_secret';

void main() {
  testWidgets('unknown pasted input is not echoed in an error', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showUnknownFormatDialog(context, _secret),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Unknown format'), findsOneWidget);
    expect(find.textContaining(_secret), findsNothing);
  });

  testWidgets('subscription preview identifies origin without showing token', (
    tester,
  ) async {
    final analysis = analyzeLxboxLink(LxboxSubLink(_url, 'My subscription'));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showConfirmAddDialog(context, analysis),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('example.invalid'), findsOneWidget);
    expect(find.textContaining(_secret), findsNothing);
  });

  testWidgets(
    'manual onboarding import requires separate review confirmation',
    (tester) async {
      final controller = SubscriptionController();
      final draft = TextEditingController(text: _url);
      addTearDown(controller.dispose);
      addTearDown(draft.dispose);
      var submits = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SubscriptionImportSheet(
              controller: controller,
              draft: draft,
              onSubmit: () async {
                submits++;
                return false;
              },
              hasCamera: true,
              hasPublicServers: false,
              autoUpdateEnabled: false,
              startWithLink: true,
              onboarding: true,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('servers-submit-link')));
      await tester.pumpAndSettle();
      expect(submits, 0);
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(of: dialog, matching: find.textContaining(_secret)),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.widgetWithText(TextButton, 'Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(submits, 0);
      expect(draft.text, _url);
      await tester.tap(find.byKey(const ValueKey('servers-submit-link')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.widgetWithText(FilledButton, 'Add'),
        ),
      );
      await tester.pumpAndSettle();
      expect(submits, 1);
      expect(draft.text, _url);
    },
  );
}
