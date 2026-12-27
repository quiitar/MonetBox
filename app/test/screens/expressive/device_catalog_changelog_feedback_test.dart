import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/changelog_screen.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/screens/payloads/payload_catalog_screen.dart';
import 'package:lxbox/services/changelog_history.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/services/payloads/catalog.dart';
import 'package:lxbox/services/payloads/device_profile.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_dispatcher.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

class _Clock implements ThemeFeedbackClock {
  @override
  int nowMicros = 2000000;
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
  late final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock);
  final proposal = ThemeFeedback(
    defaults: ThemeFeedbackCue(
      sound: ThemeFeedbackSound.builtIn(
        ThemeFeedbackEarcon.tick,
        volumePermille: 500,
      ),
      haptic: const ThemeFeedbackHaptic.preset(
        ThemeFeedbackHapticPreset.mediumImpact,
      ),
    ),
  );
  Object token = Object();
  final route = Object();
  bool approved = true;
  bool hapticMaster = true;
  bool soundMaster = true;
  ThemeFeedbackEnvironment get environment => ThemeFeedbackEnvironment(
    hapticMasterEnabled: hapticMaster,
    soundMasterEnabled: soundMaster,
    foreground: true,
    routeVisible: true,
    systemSoundEnabled: true,
    systemHapticEnabled: true,
    audibleSoundVolume: true,
    soundSupported: true,
    hapticSupported: true,
    ringer: ThemeFeedbackRinger.normal,
    dndClear: true,
  );
  void refresh() => dispatcher.setSession(
    ThemeFeedbackSession(
      proposal: proposal,
      approved: approved,
      activationToken: token,
      routeToken: route,
      environment: environment,
    ),
  );
  List<ThemeFeedbackAction?> get actions =>
      driver.calls.map((c) => c.action).toList();
  Widget app(Widget child) => ThemeFeedbackScope(
    dispatcher: dispatcher,
    refresh: (_) => refresh(),
    child: MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: navigator!,
      ),
      home: child,
    ),
  );
  Future<void> tap(WidgetTester tester, Finder target) async {
    clock.nowMicros += 1000000;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }
}

Finder key(String name) => find.byKey(ValueKey(name));
Finder _vertical() => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;
void main() {
  // The fake dispatcher clock does not advance the legacy service's real
  // throttle. Each independently tested accepted interaction starts fresh.
  setUp(HapticService.I.resetForTesting);
  tearDown(HapticService.I.resetForTesting);

  testWidgets(
    'without local consent copy keeps one original click and success haptic',
    (tester) async {
      final originalPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final h = _Harness()..approved = false;
        final native = <String>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          native.add(call.method);
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.pumpWidget(
          h.app(
            DeviceIdentityScreen(
              initialProfile: const SubscriptionIdentityOverride(
                hwid: 'test-id',
              ),
              onSave: (_) async {},
              loadHeaders: () async => {},
            ),
          ),
        );
        await h.tap(tester, key('device-copy'));
        expect(h.actions, isEmpty);
        expect(
          native.where((method) => method == 'Clipboard.setData'),
          hasLength(1),
        );
        expect(
          native.where((method) => method == 'SystemSound.play'),
          hasLength(1),
        );
        expect(
          native.where((method) => method == 'HapticFeedback.vibrate'),
          hasLength(1),
        );
        await tester.pump(const Duration(seconds: 2));
      } finally {
        // Flutter verifies debug globals before addTearDown runs.
        debugDefaultTargetPlatformOverride = originalPlatform;
      }
    },
  );

  testWidgets(
    'no consent haptic master off preserves immediate click during delayed copy',
    (tester) async {
      final oldPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final h = _Harness()
          ..approved = false
          ..hapticMaster = false;
        var pending = Completer<void>();
        final native = <String>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          native.add(call.method);
          if (call.method == 'Clipboard.setData') await pending.future;
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.pumpWidget(
          h.app(
            DeviceIdentityScreen(
              initialProfile: const SubscriptionIdentityOverride(
                hwid: 'test-id',
              ),
              onSave: (_) async {},
              loadHeaders: () async => {},
            ),
          ),
        );
        await h.tap(tester, key('device-copy'));
        // Click belongs to the accepted press, not the eventual clipboard result.
        expect(
          native.where((method) => method == 'SystemSound.play'),
          hasLength(1),
        );
        h.clock.nowMicros +=
            ThemeFeedbackDispatcher.activationBudget.inMicroseconds + 1;
        pending.complete();
        await tester.pumpAndSettle();
        expect(h.actions, isEmpty);
        expect(
          native.where((method) => method == 'HapticFeedback.vibrate'),
          isEmpty,
        );
        expect(
          native.where((method) => method == 'SystemSound.play'),
          hasLength(1),
        );
        // The inverse master setting also stays stock, not custom: suppress
        // only the framework click and preserve the original success haptic.
        h.hapticMaster = true;
        h.soundMaster = false;
        h.refresh();
        native.clear();
        pending = Completer<void>();
        await h.tap(tester, key('device-copy'));
        expect(native.where((method) => method == 'SystemSound.play'), isEmpty);
        h.clock.nowMicros +=
            ThemeFeedbackDispatcher.activationBudget.inMicroseconds + 1;
        pending.complete();
        await tester.pumpAndSettle();
        expect(
          native.where((method) => method == 'HapticFeedback.vibrate'),
          hasLength(1),
        );
        expect(native.where((method) => method == 'SystemSound.play'), isEmpty);
        expect(h.actions, isEmpty);
        await tester.pump(const Duration(seconds: 2));
      } finally {
        debugDefaultTargetPlatformOverride = oldPlatform;
      }
    },
  );
  testWidgets('copy once after real clipboard write; stale copy drops', (
    tester,
  ) async {
    final h = _Harness();
    const profile = SubscriptionIdentityOverride(
      hwid: 'test-local-id',
      sendHwid: true,
    );
    var copies = 0;
    var nativeFeedback = 0;
    var pending = Completer<void>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copies++;
        await pending.future;
      }
      if (call.method == 'SystemSound.play' ||
          call.method == 'HapticFeedback.vibrate') {
        nativeFeedback++;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      h.app(
        DeviceIdentityScreen(
          initialProfile: profile,
          onSave: (_) async {},
          loadHeaders: () async => {},
        ),
      ),
    );
    expect(h.actions, isEmpty);
    await h.tap(tester, key('device-copy'));
    expect(copies, 1);
    expect(h.actions, isEmpty);
    await tester.tap(key('device-copy'));
    await tester.pump();
    expect(copies, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(h.actions, [ThemeFeedbackAction.deviceCopyHwid]);
    expect(nativeFeedback, 0);
    pending = Completer<void>();
    await h.tap(tester, key('device-copy'));
    h.token = Object();
    h.refresh();
    pending.complete();
    await tester.pumpAndSettle();
    expect(h.actions, [ThemeFeedbackAction.deviceCopyHwid]);
    // Same visible activation, but the clipboard response misses the
    // original accepted input's budget: never mint a fresh late receipt.
    pending = Completer<void>();
    await h.tap(tester, key('device-copy'));
    h.clock.nowMicros +=
        ThemeFeedbackDispatcher.activationBudget.inMicroseconds + 1;
    pending.complete();
    await tester.pumpAndSettle();
    expect(h.actions, [ThemeFeedbackAction.deviceCopyHwid]);
    await tester.pump(const Duration(seconds: 2));
  });
  testWidgets(
    'invalid or cancelled import/regeneration silent; actual commit binds',
    (tester) async {
      final h = _Harness();
      const incoming = SubscriptionIdentityOverride(
        hwid: 'new-test-id',
        sendHwid: true,
      );
      String clipboard = 'invalid profile';
      Completer<void>? saveGate;
      final writes = <SubscriptionIdentityOverride>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': clipboard} : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        h.app(
          DeviceIdentityScreen(
            initialProfile: const SubscriptionIdentityOverride(
              hwid: 'old-test-id',
            ),
            onSave: (value) async {
              writes.add(value);
              await saveGate?.future;
            },
            loadHeaders: () async => {},
          ),
        ),
      );
      await h.tap(tester, key('device-import'));
      expect(h.actions, isEmpty);
      expect(writes, isEmpty);
      clipboard = exportDeviceProfile(incoming);
      await h.tap(tester, key('device-import'));
      await h.tap(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(h.actions, isEmpty);
      expect(writes, isEmpty);
      await h.tap(tester, key('device-import'));
      await h.tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(writes, [incoming]);
      expect(h.actions, [ThemeFeedbackAction.deviceImportHwid]);
      await h.tap(tester, find.widgetWithText(TextButton, 'Regenerate'));
      await h.tap(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(h.actions, [ThemeFeedbackAction.deviceImportHwid]);
      await h.tap(tester, find.widgetWithText(TextButton, 'Regenerate'));
      await h.tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(writes, hasLength(2));
      expect(h.actions, [
        ThemeFeedbackAction.deviceImportHwid,
        ThemeFeedbackAction.deviceRegenerateHwid,
      ]);
      const slow = SubscriptionIdentityOverride(
        hwid: 'slow-confirmed-id',
        sendHwid: true,
      );
      clipboard = exportDeviceProfile(slow);
      saveGate = Completer<void>();
      await h.tap(tester, key('device-import'));
      await h.tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(writes.last, slow);
      h.clock.nowMicros +=
          ThemeFeedbackDispatcher.activationBudget.inMicroseconds + 1;
      saveGate.complete();
      await tester.pumpAndSettle();
      expect(
        tester.widget<SelectableText>(key('device-current-hwid')).data,
        slow.hwid,
      );
      expect(h.actions, [
        ThemeFeedbackAction.deviceImportHwid,
        ThemeFeedbackAction.deviceRegenerateHwid,
      ]);
      await tester.pump(const Duration(seconds: 2));
    },
  );
  testWidgets('headers emit exact action and no duplicate', (tester) async {
    final h = _Harness();
    await tester.pumpWidget(
      h.app(
        DeviceIdentityScreen(
          initialProfile: const SubscriptionIdentityOverride(hwid: 'test-id'),
          onSave: (_) async {},
          loadHeaders: () async => {'x-hwid': 'test-id'},
        ),
      ),
    );
    final target = key('device-request-headers');
    await tester.scrollUntilVisible(target, 120, scrollable: _vertical());
    await h.tap(tester, target);
    expect(h.actions, [ThemeFeedbackAction.deviceHeadersExpand]);
    await h.tap(tester, target);
    expect(h.actions, [
      ThemeFeedbackAction.deviceHeadersExpand,
      ThemeFeedbackAction.deviceHeadersExpand,
    ]);
  });
  testWidgets('adapter startup and result silent; refresh/detail/select once', (
    tester,
  ) async {
    final h = _Harness();
    final data = PayloadCatalog.parse(
      File('assets/community_payloads.json').readAsBytesSync(),
    );
    final pending = Completer<PayloadCatalog>();
    var refreshes = 0;
    String? selected;
    await tester.pumpWidget(
      h.app(
        PayloadCatalogScreen(
          loadCatalog: () async => data,
          refreshCatalog: () {
            refreshes++;
            return pending.future;
          },
          onUse: (id) => selected = id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(h.actions, isEmpty);
    await h.tap(tester, key('catalog-refresh'));
    expect(refreshes, 1);
    expect(h.actions, [ThemeFeedbackAction.adaptersRefresh]);
    await tester.tap(key('catalog-refresh'));
    await tester.pump();
    expect(refreshes, 1);
    pending.complete(data);
    await tester.pumpAndSettle();
    expect(h.actions, [ThemeFeedbackAction.adaptersRefresh]);
    final adapter = key('catalog-adapter-forward-vpn');
    await tester.scrollUntilVisible(adapter, 120, scrollable: _vertical());
    await h.tap(tester, adapter);
    final use = key('catalog-use-forward-vpn');
    await tester.scrollUntilVisible(use, 120, scrollable: _vertical());
    await h.tap(tester, use);
    expect(selected, 'forward-vpn');
    expect(h.actions, [
      ThemeFeedbackAction.adaptersRefresh,
      ThemeFeedbackAction.adaptersDetail,
      ThemeFeedbackAction.adaptersSelect,
    ]);
  });
  testWidgets('changelog version feedback only follows selection change', (
    tester,
  ) async {
    final h = _Harness();
    final history = ReleaseHistory.parse(
      File('assets/changelog.json').readAsStringSync(),
    );
    await tester.pumpWidget(
      h.app(
        ChangelogScreen(
          installedVersion: '2.27.3',
          loadHistory: () async => history,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(h.actions, isEmpty);
    await h.tap(tester, key('changelog-version-2.27.3'));
    expect(h.actions, isEmpty);
    final older = key('changelog-version-2.27.0');
    await h.tap(tester, older);
    expect(h.actions, [ThemeFeedbackAction.changelogVersion]);
    await h.tap(tester, older);
    expect(h.actions, [ThemeFeedbackAction.changelogVersion]);
  });
}
