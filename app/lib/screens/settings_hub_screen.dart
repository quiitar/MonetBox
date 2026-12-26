import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../models/server_list.dart';
import '../services/ai_chat/chat_controller.dart';
import '../services/haptic_service.dart';
import '../services/l10n/locale_controller.dart';
import '../services/lxbox_chat/lxbox_chat.dart';
import '../services/nudges/nudge_nav.dart';
import '../services/subscription/auto_updater.dart';
import '../ui/app_brand.dart';
import '../widgets/blocks.dart';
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
class ExpressiveSettingsScreen extends StatelessWidget {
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

  void _openAdapters(BuildContext context) => _openSettingsRoute(
    context,
    (_) => ListenableBuilder(
      listenable: subController,
      builder: (context, _) => PayloadCatalogScreen(
        activeAdapterIds: {
          for (final entry in subController.entries)
            if (entry.list case SubscriptionServers(
              enabled: true,
              payloadId: final String id,
            ))
              id,
        },
        onUse: (id) => _openSettingsRoute(
          context,
          (_) => SubscriptionsScreen(
            subController: subController,
            homeController: controller,
            autoUpdater: autoUpdater,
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
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('settings-hub'),
      appBar: ExpressiveTopBar(
        automaticallyImplyLeading: !embedded,
        title: Text(getLocalText.s('Settings')),
        actions: [
          ExpressiveIconButton(
            tooltip: getLocalText.s('Updates'),
            icon: const Icon(Icons.system_update_alt_rounded),
            onPressed: () => _openUpdates(context),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + (embedded ? 0 : MediaQuery.paddingOf(context).bottom),
        ),
        children: [
          BlockTitle(getLocalText.s('Basics')),
          Block(
            children: [
              _SettingsLink(
                key: const ValueKey('settings-appearance'),
                icon: Icons.palette_outlined,
                title: getLocalText.s('Appearance'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => const AppSettingsScreen.appearance(),
                ),
              ),
              _SettingsLink(
                key: const ValueKey('settings-device'),
                icon: Icons.fingerprint_rounded,
                title: getLocalText.s('Device profile (HWID)'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => DeviceIdentityScreen.global(),
                ),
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
                    subController: subController,
                    homeController: controller,
                    initialTab: RoutingTab.tunnelApps,
                  ),
                ),
              ),
              _SettingsLink(
                key: const ValueKey('settings-route-mode'),
                icon: Icons.alt_route_rounded,
                title: getLocalText.s('Routing mode'),
                subtitle: getLocalText.s('Choose VPN, proxy, or both'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => SettingsScreen.routingMode(
                    subController: subController,
                    homeController: controller,
                  ),
                ),
              ),
            ],
          ),
          BlockTitle('$kAppName ${getLocalText.s('Core')}'),
          Block(
            children: [
              _SettingsLink(
                key: const ValueKey('settings-advanced'),
                icon: Icons.construction_outlined,
                title: getLocalText.s('Advanced tools'),
                onTap: () => _openSettingsRoute(
                  context,
                  (_) => _AdvancedSettingsScreen(
                    controller: controller,
                    subController: subController,
                    buildRouteScreen: buildRouteScreen,
                    stopForWorkspaceSwitch: stopForWorkspaceSwitch,
                    onOpenConnectionTools: onOpenConnectionTools,
                  ),
                ),
              ),
            ],
          ),
        ],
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
  Widget build(BuildContext context) => BlockRow(
    title: title,
    // These are short instructions, not previews: let them wrap at large text.
    details: subtitle == null ? null : Text(subtitle!),
    leading: Icon(icon),
    trailing: indicator ?? const Icon(Icons.chevron_right_rounded),
    enabled: onTap != null,
    onTap: onTap,
  );
}

void _openSettingsRoute(
  BuildContext context,
  WidgetBuilder builder, {
  String? name,
}) {
  HapticService.I.onSelection();
  unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: name),
        builder: builder,
      ),
    ),
  );
}
