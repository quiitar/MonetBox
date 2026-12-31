import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../models/home_design.dart';
import '../models/theme_feedback.dart';
import '../services/l10n/locale_controller.dart';
import '../services/settings_storage.dart';
import '../ui/theme/client_design.dart';
import '../widgets/blocks.dart';
import '../widgets/mosaic_navigation_grid.dart';
import '../widgets/expressive/expressive_widgets.dart';
import '../widgets/expressive/expressive_glyph_plate.dart';
import 'routing_screen.dart';
import 'settings_screen.dart';

part 'routes_workspace_design.dart';

/// Routes owns the navigation into the existing routing editors, not their data.
/// The editors remain normal pushed routes: their write-on-exit contracts and
/// controller ownership are unchanged.
enum RoutesWorkspaceTarget { mode, directions, rules, presets, dns, apps }

String _modeLabel(String? mode) => switch (mode) {
  'vpn' => getLocalText.s('VPN only'),
  'proxy' => getLocalText.s('Proxy only'),
  'vpn_proxy' => getLocalText.s('VPN and proxy'),
  _ => getLocalText.s('Choose VPN, proxy, or both'),
};

class RoutesWorkspaceScreen extends StatefulWidget {
  const RoutesWorkspaceScreen({
    super.key,
    required this.homeController,
    required this.subController,
  });
  final HomeController homeController;
  final SubscriptionController subController;

  @override
  State<RoutesWorkspaceScreen> createState() => _RoutesWorkspaceScreenState();
}

class _RoutesWorkspaceScreenState extends State<RoutesWorkspaceScreen> {
  late Future<String?> _mode = _readMode();
  int _configGeneration = SettingsStorage.configDirtyGeneration;
  bool _opening = false;

  Future<String?> _readMode() async {
    try {
      return (await SettingsStorage.getVpnMode()).mode;
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(RoutesWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_configGeneration != SettingsStorage.configDirtyGeneration) {
      _configGeneration = SettingsStorage.configDirtyGeneration;
      _mode = _readMode();
    }
  }

  Future<void> _open(RoutesWorkspaceTarget target) async {
    if (_opening) return;
    _opening = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) {
            if (target == RoutesWorkspaceTarget.mode) {
              return SettingsScreen.routingMode(
                subController: widget.subController,
                homeController: widget.homeController,
              );
            }
            return RoutingScreen(
              subController: widget.subController,
              homeController: widget.homeController,
              focusedDestination: true,
              initialTab: switch (target) {
                RoutesWorkspaceTarget.directions => RoutingTab.directions,
                RoutesWorkspaceTarget.rules => RoutingTab.rules,
                RoutesWorkspaceTarget.presets => RoutingTab.presets,
                RoutesWorkspaceTarget.dns => RoutingTab.dns,
                RoutesWorkspaceTarget.apps => RoutingTab.tunnelApps,
                RoutesWorkspaceTarget.mode => throw StateError(
                  'mode has its own editor',
                ),
              },
            );
          },
        ),
      );
    } finally {
      _opening = false;
      if (mounted) {
        setState(() {
          _configGeneration = SettingsStorage.configDirtyGeneration;
          _mode = _readMode();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LocaleController.I,
    builder: (context, _) => Scaffold(
      key: const ValueKey('routes-workspace'),
      appBar: ExpressiveTopBar(
        automaticallyImplyLeading: false,
        title: Text(getLocalText.s('Routes')),
      ),
      body: FutureBuilder<String?>(
        future: _mode,
        builder: (_, snapshot) => ListView(
          key: const PageStorageKey('routes-workspace-list'),
          padding: const EdgeInsets.only(
            bottom: 24,
          ), // bottom-inset: handled by the primary shell dock.
          children: [
            RoutesWorkspaceContent(
              modeLabel: _modeLabel(
                snapshot.connectionState == ConnectionState.done
                    ? snapshot.data
                    : null,
              ),
              onOpen: (target) => unawaited(_open(target)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The same real UI vocabulary is reused in the non-operational Studio preview.
class RoutesWorkspaceContent extends StatelessWidget {
  const RoutesWorkspaceContent({
    super.key,
    required this.modeLabel,
    required this.onOpen,
    this.feedbackManagedByOwner = false,
  });
  final String modeLabel;
  final ValueChanged<RoutesWorkspaceTarget> onOpen;
  final bool feedbackManagedByOwner;

  BlockRow _row(
    BuildContext context,
    RoutesWorkspaceTarget target,
    String title,
    IconData icon, {
    String? subtitle,
    ThemeFeedbackAction? action,
  }) => BlockRow(
    key: ValueKey('routes-${target.name}'),
    title: title,
    // A navigation row owns the whole hit target, including its description.
    details: subtitle == null ? null : Text(subtitle),
    leading:
        MediaQuery.sizeOf(context).width < 380 &&
            MediaQuery.textScalerOf(context).scale(16) > 22
        ? null
        : ExpressiveGlyphPlate(icon),
    trailing: const Icon(Icons.chevron_right_rounded),
    feedbackAction: action ?? ThemeFeedbackAction.settingsRouting,
    feedbackManagedByOwner: feedbackManagedByOwner,
    onTap: () => onOpen(target),
  );

  @override
  Widget build(BuildContext context) {
    final design = ClientDesign.of(context);
    if (design == HomeDesign.editorial ||
        design == HomeDesign.instrument ||
        design == HomeDesign.mosaic) {
      return _RoutesWorkspaceDesign(
        design: design,
        modeLabel: modeLabel,
        onOpen: onOpen,
        feedbackManagedByOwner: feedbackManagedByOwner,
      );
    }
    return _legacy(context);
  }

  Widget _legacy(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BlockTitle(getLocalText.s('Connection')),
      Block(
        rowTint: (context, row) => row.key == const ValueKey('routes-mode')
            ? Theme.of(context).colorScheme.secondary
            : null,
        children: [
          _row(
            context,
            RoutesWorkspaceTarget.mode,
            getLocalText.s('Routing mode'),
            Icons.alt_route_outlined,
            subtitle: modeLabel,
          ),
          _row(
            context,
            RoutesWorkspaceTarget.apps,
            getLocalText.s('Split tunneling'),
            Icons.call_split_rounded,
            subtitle: getLocalText.s('Choose which apps use the VPN'),
            action: ThemeFeedbackAction.settingsConnection,
          ),
        ],
      ),
      BlockTitle(getLocalText.s('Routing and DNS')),
      _routingLinks(context),
    ],
  );
  Widget _routingLinks(BuildContext context) {
    final links = <Widget>[
      _row(
        context,
        RoutesWorkspaceTarget.directions,
        getLocalText.s('Directions'),
        Icons.route_outlined,
        subtitle: getLocalText.s('Choose where traffic goes'),
      ),
      _row(
        context,
        RoutesWorkspaceTarget.rules,
        getLocalText.s('Rules'),
        Icons.rule_rounded,
        subtitle: getLocalText.s('Manage routing rules'),
      ),
      _row(
        context,
        RoutesWorkspaceTarget.presets,
        getLocalText.s('Presets'),
        Icons.tune_rounded,
        subtitle: getLocalText.s('Use ready-made rules'),
      ),
      _row(
        context,
        RoutesWorkspaceTarget.dns,
        getLocalText.s('DNS'),
        Icons.dns_outlined,
        subtitle: getLocalText.s('Configure name resolution'),
      ),
    ];
    return MosaicNavigationGrid(
      fallback: Block(children: links),
      children: links,
    );
  }
}
