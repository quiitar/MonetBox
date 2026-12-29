import 'dart:async';

import 'package:flutter/material.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/home_state.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/networks_direction.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../home_menus.dart';
import '../tunnel_action_intent.dart';

enum _RecoveryAction {
  reload,
  connect,
  reconnect,
  rebuild,
  rebuildConnect,
  rebuildReconnect,
}

/// The operational picker, sorter and recovery actions are still reachable,
/// but no longer compete with the one-tap connection flow on Home.
class ConnectionTools extends StatelessWidget {
  const ConnectionTools({
    super.key,
    required this.controller,
    required this.state,
    required this.busy,
    required this.onRebuild,
    required this.onRebuildReconnect,
    required this.onRebuildConnect,
    required this.onStart,
    required this.onPing,
  });

  final HomeController controller;
  final HomeState state;
  final bool busy;
  final Future<void> Function() onRebuild;
  final Future<void> Function() onRebuildReconnect;
  final Future<void> Function() onRebuildConnect;
  final Future<void> Function() onStart;
  final VoidCallback? onPing;

  Future<void> _selectDirection(BuildContext context) async {
    final showNetworks = state.networksNodes.isNotEmpty;
    final choice = await showExpressiveBottomSheet<String>(
      context: context,
      builder: (context) => _ToolsSheet(
        title: getLocalText.s('Select direction'),
        items: [
          for (final tag in state.groups)
            ListTile(
              title: Text(state.groupLabelOf(tag)),
              trailing: tag == state.selectedGroup && !state.showingNetworks
                  ? const Icon(Icons.check_circle)
                  : null,
              onTap: () => Navigator.pop(context, tag),
            ),
          if (showNetworks)
            ListTile(
              title: const Text(kNetworksLabel), // l10n-exempt: synthetic name
              trailing: state.showingNetworks
                  ? const Icon(Icons.check_circle)
                  : null,
              onTap: () => Navigator.pop(context, kNetworksDirectionValue),
            ),
        ],
      ),
    );
    final current = controller.state;
    if (!context.mounted ||
        choice == null ||
        !current.tunnelUp ||
        current.busy) {
      return;
    }
    HapticService.I.onSelection();
    if (choice == kNetworksDirectionValue) {
      controller.openNetworks();
    } else if (current.groups.contains(choice)) {
      controller.setSelectedGroup(choice);
      await controller.applyGroup(choice);
    }
  }

  Future<void> _recover(BuildContext context) async {
    final intent = TunnelActionIntent(controller, state);
    final connected = state.tunnelUp;
    try {
      if (!intent.isCurrent) return;
      final choice = await showExpressiveBottomSheet<_RecoveryAction>(
        context: context,
        builder: (context) => _ToolsSheet(
          title: getLocalText.s('Connection tools'),
          items: [
            if (connected)
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: Text(getLocalText.s('Reload')),
                onTap: () => Navigator.pop(context, _RecoveryAction.reload),
              ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(
                connected
                    ? getLocalText.s('Reconnect')
                    : getLocalText.s('Connect'),
              ),
              onTap: () => Navigator.pop(
                context,
                connected ? _RecoveryAction.reconnect : _RecoveryAction.connect,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.build_outlined),
              title: Text(getLocalText.s('Rebuild config only')),
              onTap: () => Navigator.pop(context, _RecoveryAction.rebuild),
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: Text(
                connected
                    ? getLocalText.s('Rebuild config + reconnect')
                    : getLocalText.s('Rebuild config + connect'),
              ),
              onTap: () => Navigator.pop(
                context,
                connected
                    ? _RecoveryAction.rebuildReconnect
                    : _RecoveryAction.rebuildConnect,
              ),
            ),
          ],
        ),
      );
      if (!context.mounted || choice == null || controller.state.busy) return;
      final valid = switch (choice) {
        _RecoveryAction.reload ||
        _RecoveryAction.reconnect ||
        _RecoveryAction.rebuildReconnect => intent.canReconnect,
        _RecoveryAction.connect ||
        _RecoveryAction.rebuildConnect => intent.canConnect,
        _RecoveryAction.rebuild => true,
      };
      if (!valid) return;
      HapticService.I.onSelection();
      switch (choice) {
        case _RecoveryAction.reload:
          await controller.reloadVpn();
        case _RecoveryAction.connect:
          await onStart();
        case _RecoveryAction.reconnect:
          await controller.reconnect();
        case _RecoveryAction.rebuild:
          await onRebuild();
        case _RecoveryAction.rebuildConnect:
          await onRebuildConnect();
        case _RecoveryAction.rebuildReconnect:
          await onRebuildReconnect();
      }
    } finally {
      intent.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasDirections =
        state.tunnelUp &&
        (!state.showingNetworks && state.groups.isNotEmpty ||
            state.networksNodes.isNotEmpty);
    final group = state.selectedGroup;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasDirections)
            ExpressivePressable(
              onTap: state.busy
                  ? null
                  : () => unawaited(_selectDirection(context)),
              color: cs.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(Icons.alt_route_rounded, color: cs.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        state.showingNetworks
                            ? kNetworksLabel
                            : group == null
                            ? getLocalText.s('Select direction')
                            : state.groupLabelOf(group),
                      ),
                    ),
                    const Icon(Icons.expand_more),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              ExpressiveIconButton(
                tooltip: getLocalText.s('Connection tools'),
                icon: const Icon(Icons.build_circle_outlined),
                onPressed: busy || state.busy
                    ? null
                    : () => unawaited(_recover(context)),
              ),
              ExpressiveIconButton(
                tooltip: getLocalText.s('Test latency'),
                icon: Icon(
                  controller.massPingRunning
                      ? Icons.stop_circle_outlined
                      : Icons.speed,
                ),
                onPressed: onPing,
              ),
              ExpressiveIconButton(
                tooltip: getLocalText.s('Ping Settings'),
                icon: const Icon(Icons.tune),
                onPressed: () => showPingSettings(context, controller),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolsSheet extends StatelessWidget {
  const _ToolsSheet({required this.title, required this.items});

  final String title;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      ...items,
    ],
  );
}
