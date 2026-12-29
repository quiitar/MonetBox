import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/app_picker_screen.dart';
import 'package:lxbox/services/app_info_cache.dart';
import 'package:lxbox/widgets/dpad_text_field_exit.dart';
import 'package:lxbox/widgets/mouse_drag_scroll_behavior.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.leadaxe.lxbox/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    AppInfoCache.resetForTest();
    AppInfoCache.retryDelays = const [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAppIcon') return '';
      if (call.method == 'getInstalledApps') {
        return <dynamic>[
          {
            'packageName': 'org.example.alpha',
            'appName': 'Alpha',
            'isSystemApp': false,
          },
          {
            'packageName': 'org.example.beta',
            'appName': 'Beta',
            'isSystemApp': false,
          },
          {
            'packageName': 'org.example.gamma',
            'appName': 'Gamma',
            'isSystemApp': false,
          },
        ];
      }
      return null;
    });
  });
  tearDown(() {
    AppInfoCache.resetForTest();
    messenger.setMockMethodCallHandler(channel, null);
  });
  testWidgets(
    'TV app picker keyboard focus follows package after selection reorders rows',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          scrollBehavior: const MouseDragScrollBehavior(),
          builder: (context, nav) => DpadTextFieldExit(child: nav!),
          home: const AppPickerScreen(selected: {'org.example.alpha'}),
        ),
      );
      Future<void> settle() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 500));
      }

      await settle();
      Finder checkbox(String name) => find.descendant(
        of: find.ancestor(of: find.text(name), matching: find.byType(ListTile)),
        matching: find.byType(Checkbox),
      );
      bool checked(String name) =>
          t.widget<Checkbox>(checkbox(name)).value == true;
      String focusName() {
        final ctx = FocusManager.instance.primaryFocus?.context;
        final tile = ctx?.findAncestorWidgetOfExactType<ListTile>();
        return (tile?.title as Text?)?.data ?? '<outside list>';
      }

      final initialOrder = [
        'Alpha',
        'Beta',
        'Gamma',
      ].map((n) => '$n=${t.getTopLeft(checkbox(n)).dy}').toList();
      // Reach Gamma via the same arrow navigation used by a D-pad.
      await t.tap(find.byType(TextField));
      await t.pump();
      for (var i = 0; i < 8 && focusName() != 'Gamma'; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.pump();
      }
      expect(
        focusName(),
        'Gamma',
        reason: 'D-pad must reach last checkbox first',
      );
      expect(checked('Gamma'), isFalse);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await settle();
      final selected = checked('Gamma');
      final focused = focusName();
      final newOrder = [
        'Alpha',
        'Beta',
        'Gamma',
      ].map((n) => '$n=${t.getTopLeft(checkbox(n)).dy}').toList();
      debugPrint(
        'A11Y2 app-focus initial=$initialOrder after=$newOrder GammaSelected=$selected focusedApp=$focused',
      );
      // Simulate second press without any directional move; must uncheck the same package.
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await settle();
      debugPrint(
        'A11Y2 app-focus secondPress BetaChecked=${checked("Beta")} GammaChecked=${checked("Gamma")} focused=${focusName()}',
      );
      final betaAfter = checked('Beta');
      final gammaAfter = checked('Gamma');
      await t.pumpWidget(const SizedBox.shrink());
      expect(selected, isTrue);
      expect(
        focused,
        'Gamma',
        reason: 'Restore focus by package, not recycled row index.',
      );
      expect(
        betaAfter,
        isFalse,
        reason: 'Second activation must not accidentally select a different package.',
      );
      expect(
        gammaAfter,
        isFalse,
        reason: 'Second activation should undo original package selection.',
      );
    },
  );
}
