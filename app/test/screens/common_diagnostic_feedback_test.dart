import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/app_picker_screen.dart';
import 'package:lxbox/screens/diagnostics/url_check_tab.dart';
import 'package:lxbox/services/diagnostics/url_check_history.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_dispatcher.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

import '../parser/engine_test_setup.dart';
import '../services/assistant/assistant_fixtures.dart';

class _Clock implements ThemeFeedbackClock {
  @override
  int nowMicros = 1000000;
}

class _Driver implements ThemeFeedbackDriver {
  final calls = <ThemeFeedbackDelivery>[];
  @override
  void invalidate(int generation) {}
  @override
  Future<ThemeFeedbackDriverResult> play(ThemeFeedbackDelivery delivery) async {
    calls.add(delivery);
    return const ThemeFeedbackDriverResult(
      sound: ThemeFeedbackChannelResult.played,
      haptic: ThemeFeedbackChannelResult.played,
    );
  }
}

class _Harness {
  final clock = _Clock();
  final driver = _Driver();
  final token = Object();
  late final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock);
  final proposal = ThemeFeedback(
    defaults: ThemeFeedbackCue(
      sound: ThemeFeedbackSound.builtIn(
        ThemeFeedbackEarcon.tick,
        volumePermille: 400,
      ),
      haptic: const ThemeFeedbackHaptic.preset(
        ThemeFeedbackHapticPreset.mediumImpact,
      ),
    ),
  );
  void refresh(BuildContext c) => dispatcher.setSession(
    ThemeFeedbackSession(
      proposal: proposal,
      approved: true,
      activationToken: token,
      routeToken: ModalRoute.of(c),
      environment: ThemeFeedbackEnvironment(
        foreground: true,
        routeVisible: ModalRoute.of(c)?.isCurrent ?? false,
        systemSoundEnabled: true,
        systemHapticEnabled: true,
        audibleSoundVolume: true,
        soundSupported: true,
        hapticSupported: true,
        ringer: ThemeFeedbackRinger.normal,
        dndClear: true,
      ),
    ),
  );
  List<ThemeFeedbackAction?> get actions =>
      driver.calls.map((c) => c.action).toList();
  Widget app(Widget child) => ThemeFeedbackScope(
    dispatcher: dispatcher,
    refresh: refresh,
    child: MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      builder: (c, n) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: true),
        child: n!,
      ),
      home: Scaffold(body: child),
    ),
  );
  Future<void> tap(WidgetTester t, Finder f) async {
    clock.nowMicros += 1000000;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadEngineSections);
  const methods = MethodChannel(PlatformChannels.methods);
  const stages = EventChannel(PlatformChannels.ccConnectionTest);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late HomeController home;
  late List<Map> requests;
  late List<Map> routes;
  MockStreamHandlerEventSink? sink;
  setUp(() {
    requests = [];
    routes = [];
    sink = null;
    UrlCheckHistory.instance.clear();
    messenger.setMockStreamHandler(
      stages,
      MockStreamHandler.inline(
        onListen: (_, s) {
          sink = s;
        },
      ),
    );
    messenger.setMockMethodCallHandler(methods, (call) async {
      switch (call.method) {
        case 'getVpnStatus':
          return 'Started';
        case 'getInstalledApps':
          return <dynamic>[];
        case 'ccStartConnectionTest':
          requests.add(call.arguments as Map);
          return true;
        case 'ccMatchRoute':
          routes.add(call.arguments as Map);
          return {
            'rule_index': 0,
            'rule': 'rule_set=video',
            'action': 'route',
            'outbound': 'vpn-1',
            'chain': ['vpn-1', 'a'],
            'rule_set': 'video',
            'rule_sets': ['video'],
            'addresses': ['192.0.2.1'],
            'dns_server': 'cf',
          };
        default:
          return null;
      }
    });
    home = HomeController()
      ..debugSeedNodeState(group: 'vpn-1', activeNode: 'a', groups: ['vpn-1'])
      ..debugSetConfigRaw(
        '{"outbounds":[{"type":"selector","tag":"vpn-1","outbounds":["a"]},{"type":"vless","tag":"a"}]}',
      );
  });
  tearDown(() {
    home.dispose();
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(stages, null);
  });
  Future<void> open(WidgetTester t, _Harness h) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 1400);
    addTearDown(t.view.reset);
    await t.runAsync(setUpTempStorage);
    await t.pumpWidget(h.app(UrlCheckTab(homeController: home)));
    await t.pump();
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets(
    'actual diagnostic app/depth picker and changed/same choice exact actions',
    (t) async {
      final h = _Harness();
      await open(t, h);
      expect(h.actions, isEmpty);
      await h.tap(t, find.text('App'));
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.byType(AppPickerScreen), findsOneWidget);
      expect(h.actions, [ThemeFeedbackAction.commonPicker]);
      await h.tap(
        t,
        find.descendant(
          of: find.byType(AppPickerScreen),
          matching: find.byIcon(Icons.arrow_back),
        ),
      );
      expect(find.byType(AppPickerScreen), findsNothing);
      await h.tap(t, find.text('Depth'));
      await h.tap(t, find.text('Route').last);
      expect(h.actions, [
        ThemeFeedbackAction.commonPicker,
        ThemeFeedbackAction.commonPicker,
        ThemeFeedbackAction.commonRadio,
      ]);
      await h.tap(t, find.text('Depth'));
      await h.tap(t, find.text('Route').last);
      expect(h.actions, [
        ThemeFeedbackAction.commonPicker,
        ThemeFeedbackAction.commonPicker,
        ThemeFeedbackAction.commonRadio,
        ThemeFeedbackAction.commonPicker,
        ThemeFeedbackAction.overlaysSheetDismiss,
      ]);
      expect(routes, isEmpty);
      expect(requests, isEmpty);
    },
  );
  testWidgets(
    'invalid or duplicate submit silent; valid submit and actual trace copy accepted once',
    (t) async {
      final h = _Harness();
      String? copied;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await open(t, h);
      final field = find.byType(TextField).first;
      await t.enterText(field, 'ftp://example.com');
      await t.testTextInput.receiveAction(TextInputAction.go);
      await settle(t);
      expect(routes, isEmpty);
      expect(h.actions, isEmpty);
      await h.tap(t, find.text('Check the site'));
      expect(routes, isEmpty);
      expect(h.actions, isEmpty);
      await t.enterText(field, 'a.com');
      await t.testTextInput.receiveAction(TextInputAction.go);
      await settle(t);
      expect(routes, hasLength(1));
      expect(requests, hasLength(1));
      expect(h.actions, [ThemeFeedbackAction.commonSubmit]);
      await t.tap(field);
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.go);
      await settle(t);
      expect(routes, hasLength(1));
      expect(h.actions, [ThemeFeedbackAction.commonSubmit]);
      final copy = find.byIcon(Icons.copy);
      if (copy.evaluate().isNotEmpty) {
        expect(
          t
              .widget<IconButton>(
                find.ancestor(of: copy, matching: find.byType(IconButton)),
              )
              .onPressed,
          isNull,
        );
      }
      sink!.success([
        {
          'event': 'stage',
          'id': 1,
          'kind': 'dial',
          'subject': 'direct-out',
          'duration_ms': 5,
          'result': 1,
          'attrs': [],
        },
        {'event': 'result', 'http_status': 200, 'elapsed_ms': 50},
      ]);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await settle(t);
      expect(h.actions, [ThemeFeedbackAction.commonSubmit]);
      await h.tap(t, find.byIcon(Icons.copy));
      expect(copied, contains('a.com'));
      expect(h.actions, [
        ThemeFeedbackAction.commonSubmit,
        ThemeFeedbackAction.commonCopy,
      ]);
      await h.tap(t, find.text('Check again'));
      await settle(t);
      expect(requests, hasLength(2));
      expect(h.actions, [
        ThemeFeedbackAction.commonSubmit,
        ThemeFeedbackAction.commonCopy,
        ThemeFeedbackAction.commonSubmit,
      ]);
    },
  );
  testWidgets(
    'value and pick row explicit action overrides, disabled rows silent',
    (t) async {
      final h = _Harness();
      var picks = 0;
      await t.pumpWidget(
        h.app(
          Block(
            children: [
              BlockValueRow(
                title: 'Value',
                value: 'A',
                feedbackAction: ThemeFeedbackAction.commonPicker,
                onTap: () => picks++,
              ),
              BlockPickRow(
                title: 'Choice',
                selected: false,
                feedbackAction: ThemeFeedbackAction.commonRadio,
                onTap: () => picks++,
              ),
              BlockValueRow(
                title: 'Disabled',
                value: 'B',
                enabled: false,
                feedbackAction: ThemeFeedbackAction.commonPicker,
                onTap: () => picks++,
              ),
            ],
          ),
        ),
      );
      await h.tap(t, find.text('Value'));
      await h.tap(t, find.text('Choice'));
      await h.tap(t, find.text('Disabled'));
      expect(picks, 2);
      expect(h.actions, [
        ThemeFeedbackAction.commonPicker,
        ThemeFeedbackAction.commonRadio,
      ]);
    },
  );
}
