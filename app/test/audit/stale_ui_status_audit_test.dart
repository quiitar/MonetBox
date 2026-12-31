import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/group_status_poller.dart';
import 'package:lxbox/services/masque_tunnel_status.dart';
import 'package:lxbox/services/wg_peer_status.dart';
import 'package:lxbox/vpn/cc_channel.dart';
import 'package:lxbox/widgets/wg_peers_section.dart';

const _oldPeer = CcWireGuardStatus(
  endpointState: CcEndpointState.up,
  peers: [CcWireGuardPeer(publicKey: 'OLD_FIXTURE_PEER')],
);
const _freshPeer = CcWireGuardStatus(
  endpointState: CcEndpointState.up,
  peers: [CcWireGuardPeer(publicKey: 'CURRENT_FIXTURE_PEER')],
);

Widget _wg(
  bool tunnelUp,
  Future<CcWireGuardStatus> Function(String) fetch, {
  String tag = 'wg_fixture',
}) => MaterialApp(
  home: Scaffold(
    body: WgPeersSection(tag: tag, tunnelUp: tunnelUp, fetch: fetch),
  ),
);

const _oldMasque = CcMasqueStatus(state: CcMasqueState.down);
const _currentMasque = CcMasqueStatus(state: CcMasqueState.up);

void main() {
  testWidgets('WG old success must not appear in newly connected session', (
    tester,
  ) async {
    final old = Completer<CcWireGuardStatus>();
    var calls = 0;
    Future<CcWireGuardStatus> fetch(String _) {
      calls++;
      return calls == 1 ? old.future : Future.value(_freshPeer);
    }

    try {
      await tester.pumpWidget(_wg(true, fetch));
      expect(calls, 1, reason: 'initial fixture request did start');
      await tester.pumpWidget(_wg(false, fetch));
      await tester.pumpWidget(_wg(true, fetch));
      expect(calls, 1, reason: 'no overlapping status request');
      old.complete(_oldPeer);
      await tester.pump();
      await tester.pump();
      expect(
        find.text('OLD_FIXTURE_PEER'),
        findsNothing,
        reason: 'a reply from an ended tunnel cannot label the new tunnel',
      );
      await tester.pump(kWgStatusPollInterval * 2);
      await tester.pump();
      expect(find.text('CURRENT_FIXTURE_PEER'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('WG old not_found must not disable later valid session', (
    tester,
  ) async {
    final old = Completer<CcWireGuardStatus>();
    var calls = 0;
    Future<CcWireGuardStatus> fetch(String _) {
      calls++;
      return calls == 1 ? old.future : Future.value(_freshPeer);
    }

    try {
      await tester.pumpWidget(_wg(true, fetch));
      expect(calls, 1);
      await tester.pumpWidget(_wg(false, fetch));
      await tester.pumpWidget(_wg(true, fetch));
      expect(calls, 1, reason: 'no overlapping status request');
      old.completeError(PlatformException(code: CcStatusError.notFound));
      await tester.pump();
      await tester.pump(kWgStatusPollInterval * 2);
      await tester.pump();
      expect(
        calls,
        greaterThan(1),
        reason: 'fatal reply from ended session must not cancel new polling',
      );
      expect(find.text('CURRENT_FIXTURE_PEER'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'MASQUE old success before next refresh must not publish after reconnect',
    (tester) async {
      final old = Completer<CcMasqueStatus>();
      var calls = 0;
      final poller = MasqueTunnelPoller(
        'warp_fixture',
        fetch: (_) {
          calls++;
          return calls == 1 ? old.future : Future.value(_currentMasque);
        },
      );
      final emittedStates = <String?>[];
      poller.addListener(() => emittedStates.add(poller.value?.state));
      try {
        poller.update(tunnelUp: true, foreground: true);
        expect(calls, 1);
        poller.update(tunnelUp: false, foreground: true);
        poller.update(tunnelUp: true, foreground: true);
        expect(calls, 1, reason: 'no overlapping status request');
        old.complete(_oldMasque);
        await tester.pump();
        expect(
          emittedStates,
          isNot(contains(CcMasqueState.down)),
          reason: 'old status cannot be published in a new session',
        );
        await tester.pump(kMasqueStatusPollInterval * 2);
        await tester.pump();
        expect(poller.value?.state, CcMasqueState.up);
      } finally {
        poller.dispose();
      }
    },
  );

  testWidgets('MASQUE old not_found must not disable later valid session', (
    tester,
  ) async {
    final old = Completer<CcMasqueStatus>();
    var calls = 0;
    final poller = MasqueTunnelPoller(
      'warp_fixture',
      fetch: (_) {
        calls++;
        return calls == 1 ? old.future : Future.value(_currentMasque);
      },
    );
    try {
      poller.update(tunnelUp: true, foreground: true);
      expect(calls, 1);
      poller.update(tunnelUp: false, foreground: true);
      poller.update(tunnelUp: true, foreground: true);
      expect(calls, 1, reason: 'no overlapping status request');
      old.completeError(PlatformException(code: CcStatusError.notFound));
      await tester.pump();
      expect(
        poller.polling,
        isTrue,
        reason: 'ended-session error must not stop new session polling',
      );
      await tester.pump(kMasqueStatusPollInterval * 2);
      await tester.pump();
      expect(calls, greaterThan(1));
      expect(poller.value?.state, CcMasqueState.up);
    } finally {
      poller.dispose();
    }
  });

  testWidgets('late auto-group reply is ignored when the tunnel is down', (
    tester,
  ) async {
    var tunnelUp = true;
    var calls = 0;
    final response = Completer<CcGroup?>();
    final poller = GroupStatusPoller(
      tag: 'auto_fixture',
      tunnelUp: () => tunnelUp,
      fetch: (_) {
        calls++;
        return response.future;
      },
    );
    try {
      poller.start();
      expect(calls, 1);
      tunnelUp = false;
      response.complete(
        const CcGroup(
          tag: 'auto_fixture',
          type: 'urltest',
          selectable: false,
          selected: 'OLD_FIXTURE',
          isExpand: false,
          items: [],
        ),
      );
      await tester.pump();
      expect(
        poller.group,
        isNull,
        reason:
            'a stopped VPN must not show old group status after an async reply',
      );
    } finally {
      poller.dispose();
    }
  });

  testWidgets('WG old response cannot label a different selected peer group', (
    tester,
  ) async {
    final old = Completer<CcWireGuardStatus>();
    final tags = <String>[];
    Future<CcWireGuardStatus> fetch(String tag) {
      tags.add(tag);
      return tags.length == 1 ? old.future : Future.value(_freshPeer);
    }

    try {
      await tester.pumpWidget(_wg(true, fetch, tag: 'old_fixture'));
      expect(tags, ['old_fixture']);
      await tester.pumpWidget(_wg(true, fetch, tag: 'current_fixture'));
      expect(tags, ['old_fixture']);
      old.complete(_oldPeer);
      await tester.pump();
      await tester.pump();
      expect(find.text('OLD_FIXTURE_PEER'), findsNothing);
      await tester.pump(kWgStatusPollInterval * 2);
      await tester.pump();
      expect(tags.last, 'current_fixture');
      expect(find.text('CURRENT_FIXTURE_PEER'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'WG old missing-plugin response after reconnect cannot stop later polling',
    (tester) async {
      final old = Completer<CcWireGuardStatus>();
      var calls = 0;
      Future<CcWireGuardStatus> fetch(String _) =>
          ++calls == 1 ? old.future : Future.value(_freshPeer);
      try {
        await tester.pumpWidget(_wg(true, fetch));
        expect(calls, 1);
        await tester.pumpWidget(_wg(false, fetch));
        await tester.pumpWidget(_wg(true, fetch));
        expect(calls, 1);
        old.completeError(MissingPluginException());
        await tester.pump();
        await tester.pump(kWgStatusPollInterval * 2);
        await tester.pump();
        expect(calls, greaterThan(1));
        expect(find.text('CURRENT_FIXTURE_PEER'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'MASQUE old missing-plugin response after reconnect cannot stop later polling',
    (tester) async {
      final old = Completer<CcMasqueStatus>();
      var calls = 0;
      final poller = MasqueTunnelPoller(
        'warp_fixture',
        fetch: (_) => ++calls == 1 ? old.future : Future.value(_currentMasque),
      );
      try {
        poller.update(tunnelUp: true, foreground: true);
        expect(calls, 1);
        poller.update(tunnelUp: false, foreground: true);
        poller.update(tunnelUp: true, foreground: true);
        expect(calls, 1);
        old.completeError(MissingPluginException());
        await tester.pump();
        expect(poller.polling, isTrue);
        await tester.pump(kMasqueStatusPollInterval * 2);
        await tester.pump();
        expect(calls, greaterThan(1));
        expect(poller.value?.state, CcMasqueState.up);
      } finally {
        poller.dispose();
      }
    },
  );

  testWidgets('old auto-group response is ignored after an observed down-up', (
    tester,
  ) async {
    var tunnelUp = true;
    var calls = 0;
    final response = Completer<CcGroup?>();
    const newGroup = CcGroup(
      tag: 'auto_fixture',
      type: 'urltest',
      selectable: false,
      selected: 'CURRENT_FIXTURE',
      isExpand: false,
      items: [],
    );
    final poller = GroupStatusPoller(
      tag: 'auto_fixture',
      tunnelUp: () => tunnelUp,
      fetch: (_) => ++calls == 1 ? response.future : Future.value(newGroup),
    );
    try {
      poller.start();
      expect(calls, 1);
      tunnelUp = false;
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 1);
      tunnelUp = true;
      response.complete(
        const CcGroup(
          tag: 'auto_fixture',
          type: 'urltest',
          selectable: false,
          selected: 'OLD_FIXTURE',
          isExpand: false,
          items: [],
        ),
      );
      await tester.pump();
      expect(poller.group, isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(poller.group?.selected, 'CURRENT_FIXTURE');
    } finally {
      poller.dispose();
    }
  });

  testWidgets(
    'WG new connection starts with a new displayed traffic baseline',
    (tester) async {
      var calls = 0;
      final oldHandshake = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 400;
      Future<CcWireGuardStatus> fetch(String _) async => CcWireGuardStatus(
        endpointState: CcEndpointState.up,
        peers: [
          CcWireGuardPeer(
            publicKey: 'SAME_FIXTURE_PEER',
            lastHandshakeUnix: oldHandshake,
            sessionRxBytes: ++calls * 1000,
          ),
        ],
      );
      try {
        await tester.pumpWidget(_wg(true, fetch));
        await tester.pump();
        expect(find.textContaining('no active session'), findsOneWidget);
        await tester.pumpWidget(_wg(false, fetch));
        await tester.pumpWidget(_wg(true, fetch));
        await tester.pump();
        expect(calls, 2);
        expect(
          find.textContaining('no active session'),
          findsOneWidget,
          reason: 'difference across sessions is not receive growth',
        );
      } finally {
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'auto-group clears existing display when a pending reply sees VPN down',
    (tester) async {
      var tunnelUp = true;
      var calls = 0;
      final response = Completer<CcGroup?>();
      const firstGroup = CcGroup(
        tag: 'auto_fixture',
        type: 'urltest',
        selectable: false,
        selected: 'OLD_FIXTURE',
        isExpand: false,
        items: [],
      );
      final poller = GroupStatusPoller(
        tag: 'auto_fixture',
        tunnelUp: () => tunnelUp,
        fetch: (_) => ++calls == 1 ? Future.value(firstGroup) : response.future,
      );
      try {
        poller.start();
        await tester.pump();
        expect(poller.group, firstGroup);
        await tester.pump(const Duration(seconds: 2));
        expect(calls, 2);
        tunnelUp = false;
        response.complete(firstGroup);
        await tester.pump();
        expect(
          poller.group,
          isNull,
          reason: 'do not retain an old group while disconnected',
        );
      } finally {
        poller.dispose();
      }
    },
  );

  testWidgets('WG old response is ignored across background and resume', (
    tester,
  ) async {
    final old = Completer<CcWireGuardStatus>();
    var calls = 0;
    Future<CcWireGuardStatus> fetch(String _) =>
        ++calls == 1 ? old.future : Future.value(_freshPeer);
    try {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(_wg(true, fetch));
      expect(calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(calls, 1);
      old.complete(_oldPeer);
      await tester.pump();
      await tester.pump();
      expect(find.text('OLD_FIXTURE_PEER'), findsNothing);
      await tester.pump(kWgStatusPollInterval * 2);
      await tester.pump();
      expect(find.text('CURRENT_FIXTURE_PEER'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
  });

  testWidgets('MASQUE ignores late old display across background and resume', (
    tester,
  ) async {
    final old = Completer<CcMasqueStatus>();
    var calls = 0;
    final poller = MasqueTunnelPoller(
      'warp_fixture',
      fetch: (_) => ++calls == 1 ? old.future : Future.value(_currentMasque),
    );
    try {
      poller.update(tunnelUp: true, foreground: true);
      expect(calls, 1);
      poller.update(tunnelUp: true, foreground: false);
      poller.update(tunnelUp: true, foreground: true);
      expect(calls, 1);
      old.complete(_oldMasque);
      await tester.pump();
      expect(poller.value, isNull);
      await tester.pump(kMasqueStatusPollInterval * 2);
      await tester.pump();
      expect(poller.value?.state, CcMasqueState.up);
    } finally {
      poller.dispose();
    }
  });

  testWidgets(
    'auto-group does not render late reply from before background/resume',
    (tester) async {
      final old = Completer<CcGroup?>();
      var calls = 0;
      const newGroup = CcGroup(
        tag: 'auto_fixture',
        type: 'urltest',
        selectable: false,
        selected: 'CURRENT_FIXTURE',
        isExpand: false,
        items: [],
      );
      final poller = GroupStatusPoller(
        tag: 'auto_fixture',
        tunnelUp: () => true,
        fetch: (_) => ++calls == 1 ? old.future : Future.value(newGroup),
      );
      try {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        poller.start();
        expect(calls, 1);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        expect(calls, 1);
        old.complete(
          const CcGroup(
            tag: 'auto_fixture',
            type: 'urltest',
            selectable: false,
            selected: 'OLD_FIXTURE',
            isExpand: false,
            items: [],
          ),
        );
        await tester.pump();
        expect(poller.group, isNull);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump();
        expect(poller.group?.selected, 'CURRENT_FIXTURE');
      } finally {
        poller.dispose();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
    },
  );
}
