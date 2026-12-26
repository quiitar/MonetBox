import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../main.dart';
import '../models/server_list.dart';
import '../services/ai_chat/chat_controller.dart';
import '../services/haptic_service.dart';
import '../services/l10n/locale_controller.dart';
import '../services/lxbox_chat/lxbox_chat.dart';
import '../services/nudges/nudge_nav.dart';
import '../services/payloads/catalog.dart';
import '../services/settings_storage.dart';
import '../services/subscription/subscription_identity.dart';
import '../services/version_info.dart';
import '../services/subscription/auto_updater.dart';
import '../ui/app_brand.dart';
import '../widgets/blocks.dart';
import '../widgets/expressive/expressive_theme.dart';
import '../widgets/expressive/expressive_widgets.dart';
import 'about_screen.dart';
import 'ai_chat/ai_chats_screen.dart';
import 'app_settings_screen.dart';
import 'app_settings_screen/widgets/update_status_row.dart';
import 'config_screen.dart';
import 'debug_screen.dart';
import 'diagnostics/diagnostics_screen.dart';
import 'home/widgets/workspace_menu.dart';
import 'payloads/device_identity_screen.dart';
import 'payloads/payload_catalog_screen.dart';
import 'routing_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'subscriptions_screen.dart';

/// The Settings destination keeps daily controls up front without removing
/// any of the engineering or support routes formerly in the navigation drawer.
class ExpressiveSettingsScreen extends StatefulWidget {
  const ExpressiveSettingsScreen({
    super.key,
    required this.controller,
    required this.subController,
    required this.autoUpdater,
    required this.buildRouteScreen,
    this.stopForWorkspaceSwitch,
    this.onOpenConnectionTools,
    this.embedded = true,
  });

  final HomeController controller;
  final SubscriptionController subController;
  final AutoUpdater autoUpdater;
  final Widget? Function(NudgeLinkAction) buildRouteScreen;
  final Future<bool> Function()? stopForWorkspaceSwitch;
  final VoidCallback? onOpenConnectionTools;
  final bool embedded;

  @override
  State<ExpressiveSettingsScreen> createState() =>
      _ExpressiveSettingsScreenState();
}

class _ExpressiveSettingsScreenState extends State<ExpressiveSettingsScreen> {
  late Future<String?> _routingMode = _readRoutingMode();
  int _lastConfigGeneration = SettingsStorage.configDirtyGeneration;

  @override
  void didUpdateWidget(ExpressiveSettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lastConfigGeneration != SettingsStorage.configDirtyGeneration) {
      _lastConfigGeneration = SettingsStorage.configDirtyGeneration;
      _routingMode = _readRoutingMode();
    }
  }

  Future<String?> _readRoutingMode() async {
    try {
      return (await SettingsStorage.getVpnMode()).mode;
    } catch (_) {
      // The summary is optional: don't make settings access depend on storage.
      return null;
    }
  }

  String _appearanceSummary() => switch (themeNotifier.appearanceMode) {
    ExpressiveAppearance.system => getLocalText.s('System'),
    ExpressiveAppearance.light => getLocalText.s('Light'),
    ExpressiveAppearance.dark => getLocalText.s('Dark'),
    ExpressiveAppearance.amoled => getLocalText.s('AMOLED black'),
  };

  String? _identitySummary() {
    final id = SubscriptionIdentity.hwid;
    if (id.trim().isEmpty || !isIdentityHeaderValue(id)) return null;
    return SubscriptionIdentity.sendHwid
        ? getLocalText.s('Enabled')
        : getLocalText.s('Disabled');
  }

  String _modeSummary(String? mode) => switch (mode) {
    'vpn' => getLocalText.s('VPN only'),
    'proxy' => getLocalText.s('Proxy only'),
    'vpn_proxy' => getLocalText.s('VPN and proxy'),
    _ => getLocalText.s('Choose VPN, proxy, or both'),
  };

  /// A setting is read again after its editor closes, without persisting or
  /// polling on this landing page.
  void _openDailyRoute(WidgetBuilder builder) {
    unawaited(
      _openSettingsRouteFuture(context, builder).then((_) {
        if (mounted) {
          setState(() {
            _lastConfigGeneration = SettingsStorage.configDirtyGeneration;
            _routingMode = _readRoutingMode();
          });
        }
      }),
    );
  }

  void _openAdapters(BuildContext context) => _openSettingsRoute(
    context,
    (_) => ListenableBuilder(
      listenable: widget.subController,
      builder: (context, _) => PayloadCatalogScreen(
        activeAdapterIds: {
          for (final entry in widget.subController.entries)
            if (entry.list case SubscriptionServers(
              enabled: true,
              payloadId: final String id,
            ))
              id,
        },
        onUse: (id) => _openSettingsRoute(
          context,
          (_) => SubscriptionsScreen(
            subController: widget.subController,
            homeController: widget.controller,
            autoUpdater: widget.autoUpdater,
            initialPayloadId: id,
          ),
        ),
      ),
    ),
  );

  void _openUpdates(BuildContext context) {
    HapticService.I.onSelection();
    unawaited(
      showExpressiveBottomSheet<void>(
        context: context,
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.only(
            bottom: 12,
          ), // bottom-inset: handled — the shared modal supplies SafeArea.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BlockTitle(getLocalText.s('Updates')),
              const UpdateStatusRow(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([themeNotifier, LocaleController.I]),
    builder: (context, _) => _buildHub(context),
  );

  Widget _buildHub(BuildContext context) {
    return Scaffold(
      key: const ValueKey('settings-hub'),
      appBar: ExpressiveTopBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(getLocalText.s('Settings')),
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom:
              24 + (widget.embedded ? 0 : MediaQuery.paddingOf(context).bottom),
        ),
        children: [
          BlockTitle(getLocalText.s('Basics')),
          Block(
            children: [
              _SettingsLink(
                key: const ValueKey('settings-appearance'),
                icon: Icons.palette_outlined,
                title: getLocalText.s('Appearance'),
                subtitle: _appearanceSummary(),
                onTap: () => _openDailyRoute(
                  (_) => const AppSettingsScreen.appearance(),
                ),
              ),
              _SettingsLink(
                key: const ValueKey('settings-device'),
                icon: Icons.fingerprint_rounded,
                title: getLocalText.s('Device profile (HWID)'),
                subtitle: _identitySummary(),
                onTap: () =>
                    _openDailyRoute((_) => DeviceIdentityScreen.global()),
              ),
              _SettingsLink(
                key: const ValueKey('settings-adapters'),
                icon: Icons.extension_outlined,
                title: getLocalText.s('Community adapters'),
                onTap: () => _openAdapters(context),
              ),
            ],
          ),
          BlockTitle(getLocalText.s('Connection')),
          Block(
            children: [
              _SettingsLink(
                key: const ValueKey('settings-split-tunnel'),
                icon: Icons.call_split_rounded,
                title: getLocalText.s('Split tunneling'),
                subtitle: getLocalText.s('Choose which apps use the VPN'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => RoutingScreen(
                    subController: widget.subController,
                    homeController: widget.controller,
                    initialTab: RoutingTab.tunnelApps,
                  ),
                ),
              ),
              FutureBuilder<String?>(
                future: _routingMode,
                builder: (context, state) => _SettingsLink(
                  key: const ValueKey('settings-route-mode'),
                  icon: Icons.alt_route_outlined,
                  title: getLocalText.s('Routing mode'),
                  subtitle: _modeSummary(state.data),
                  onTap: () => _openDailyRoute(
                    (_) => SettingsScreen.routingMode(
                      subController: widget.subController,
                      homeController: widget.controller,
                    ),
                  ),
                ),
              ),
            ],
          ),
          // l10n-exempt: L×Box Core product name, not a localizable phrase.
          BlockTitle('$kAppName Core'),
          Block(
            children: [
              _SettingsLink(
                key: const ValueKey('settings-advanced'),
                icon: Icons.construction_outlined,
                title: getLocalText.s('Advanced tools'),
                onTap: () => _openDailyRoute(
                  (_) => _AdvancedSettingsScreen(
                    controller: widget.controller,
                    subController: widget.subController,
                    buildRouteScreen: widget.buildRouteScreen,
                    stopForWorkspaceSwitch: widget.stopForWorkspaceSwitch,
                    onOpenConnectionTools: widget.onOpenConnectionTools,
                  ),
                ),
              ),
            ],
          ),
          SettingsReleaseFooter(
            version: VersionInfo.I.version,
            onUpdates: () => _openUpdates(context),
          ),
        ],
      ),
    );
  }
}

/// Unboxed installed release details. The installed version comes from
/// VersionInfo; its unavailable sentinel is never presented as a build.
class SettingsReleaseFooter extends StatelessWidget {
  const SettingsReleaseFooter({
    super.key,
    required this.version,
    required this.onUpdates,
  });

  final String version;
  final VoidCallback onUpdates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final installed = version.trim();
    final known = installed.isNotEmpty && installed != '0.0.0';
    final versionLabel = known
        ? Text(
            installed.startsWith('v')
                ? installed
                : 'v$installed', // l10n-exempt: installed version
            key: const ValueKey('settings-release-version'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          )
        : null;
    final updates = TextButton.icon(
      key: const ValueKey('settings-updates'),
      onPressed: onUpdates,
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.chevron_right_rounded, size: 20),
      label: Text(getLocalText.s('Updates')),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: colors.onSurfaceVariant,
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (versionLabel == null) {
            return Align(
              alignment: AlignmentDirectional.centerEnd,
              child: updates,
            );
          }
          final stacked =
              constraints.maxWidth < 340 &&
              MediaQuery.textScalerOf(context).scale(14) > 18;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                versionLabel,
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: updates,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: versionLabel),
              const SizedBox(width: 8),
              updates,
            ],
          );
        },
      ),
    );
  }
}

class _AdvancedSettingsScreen extends StatelessWidget {
  const _AdvancedSettingsScreen({
    required this.controller,
    required this.subController,
    required this.buildRouteScreen,
    required this.stopForWorkspaceSwitch,
    required this.onOpenConnectionTools,
  });

  final HomeController controller;
  final SubscriptionController subController;
  final Widget? Function(NudgeLinkAction) buildRouteScreen;
  final Future<bool> Function()? stopForWorkspaceSwitch;
  final VoidCallback? onOpenConnectionTools;

  @override
  Widget build(BuildContext context) {
    final chats = AiChatController.I;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: ExpressiveTopBar(title: Text(getLocalText.s('Advanced tools'))),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          BlockTitle(getLocalText.s('Connection')),
          Block(
            children: [
              _SettingsLink(
                icon: Icons.alt_route_outlined,
                title: getLocalText.s('Routing and DNS'),
                subtitle: getLocalText.s('Directions, rules and DNS'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => RoutingScreen(
                    subController: subController,
                    homeController: controller,
                  ),
                ),
              ),
              _SettingsLink(
                icon: Icons.tune_rounded,
                title: getLocalText.s('VPN Settings'),
                subtitle: getLocalText.s('Config variables'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => SettingsScreen(
                    subController: subController,
                    homeController: controller,
                  ),
                ),
              ),
              if (onOpenConnectionTools case final tools?)
                _SettingsLink(
                  icon: Icons.lan_outlined,
                  title: getLocalText.s('Connection tools'),
                  onTap: tools,
                ),
            ],
          ),
          BlockTitle(getLocalText.s('Diagnostics')),
          Block(
            children: [
              _SettingsLink(
                icon: Icons.troubleshoot_outlined,
                title: getLocalText.s('Diagnostics'),
                subtitle: getLocalText.s('URL check and speed test'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => DiagnosticsScreen(homeController: controller),
                ),
              ),
              ListenableBuilder(
                listenable: controller,
                builder: (context, _) => _SettingsLink(
                  icon: Icons.bar_chart_outlined,
                  title: getLocalText.s('Statistics'),
                  subtitle: controller.state.tunnelUp
                      ? getLocalText.s('Traffic by outbound')
                      : getLocalText.s(
                          'Connect the VPN to see live statistics',
                        ),
                  onTap: controller.state.tunnelUp
                      ? () => _openSettingsRoute(
                          context,
                          (_) => StatsScreen(
                            configRaw: controller.state.activeConfigRaw,
                            subController: subController,
                            homeController: controller,
                          ),
                        )
                      : null,
                ),
              ),
              _SettingsLink(
                icon: Icons.description_outlined,
                title: getLocalText.s('Config Editor'),
                subtitle: getLocalText.s('View, edit, import JSON'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => ConfigScreen(
                    controller: controller,
                    subController: subController,
                  ),
                ),
              ),
              _SettingsLink(
                icon: Icons.bug_report_outlined,
                title: getLocalText.s('Debug'),
                subtitle: getLocalText.s(
                  'App and core logs, crashes, profiling',
                ),
                onTap: () =>
                    _openSettingsRoute(context, (_) => const DebugScreen()),
              ),
            ],
          ),
          BlockTitle(getLocalText.s('General')),
          Block(
            children: [
              _SettingsLink(
                icon: Icons.settings_outlined,
                title: getLocalText.s('App Settings'),
                subtitle: getLocalText.s('Updates, notifications and startup'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => const AppSettingsScreen(),
                ),
              ),
            ],
          ),
          if (stopForWorkspaceSwitch case final stop?) ...[
            BlockTitle(getLocalText.s('Workspaces')),
            Block(children: [WorkspaceMenuButton(stopVpn: stop)]),
          ],
          BlockTitle(getLocalText.s('Support')),
          Block(
            children: [
              ListenableBuilder(
                listenable: Listenable.merge([chats, LxboxChat.I]),
                builder: (context, _) => _SettingsLink(
                  icon: Icons.forum_outlined,
                  title: getLocalText.s('Chats'),
                  subtitle: getLocalText.s('Ask for help with the setup'),
                  indicator:
                      chats.unseenAnywhere ||
                          LxboxChat.I.unseen ||
                          chats.letters.unseen
                      ? Icon(Icons.circle, size: 10, color: colors.primary)
                      : null,
                  onTap: () => _openSettingsRoute(
                    context,
                    (_) => AiChatsScreen(
                      buildScreen: (action) =>
                          (currentRouteScreen ?? buildRouteScreen)(action),
                    ),
                    name: kAiChatRouteName,
                  ),
                ),
              ),
              _SettingsLink(
                icon: Icons.info_outline,
                title: getLocalText.s('About'),
                onTap: () =>
                    _openSettingsRoute(context, (_) => const AboutScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsLink extends StatelessWidget {
  const _SettingsLink({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.indicator,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? indicator;

  @override
  Widget build(BuildContext context) {
    // At narrow widths and large system text, keep the full meaningful label
    // instead of retaining a decorative leading icon at the word's expense.
    final compact =
        MediaQuery.sizeOf(context).width < 380 &&
        MediaQuery.textScalerOf(context).scale(16) > 22;
    return BlockRow(
      title: title,
      // These are short instructions, not previews: let them wrap at large text.
      details: subtitle == null ? null : Text(subtitle!),
      leading: compact
          ? null
          : Icon(
              icon,
              size: 22,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      trailing:
          indicator ??
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}

void _openSettingsRoute(
  BuildContext context,
  WidgetBuilder builder, {
  String? name,
}) => unawaited(_openSettingsRouteFuture(context, builder, name: name));

Future<void> _openSettingsRouteFuture(
  BuildContext context,
  WidgetBuilder builder, {
  String? name,
}) async {
  HapticService.I.onSelection();
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: RouteSettings(name: name),
      builder: builder,
    ),
  );
}
