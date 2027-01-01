import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import '../main.dart';
import '../models/server_list.dart';
import '../models/theme_personalization.dart';
import '../models/theme_feedback.dart';
import '../ui/theme/client_design.dart';
import '../ui/theme/expressive_theme_extension.dart';
import '../ui/theme/theme_feedback_scope.dart';
import '../services/ai_chat/chat_controller.dart';
import '../services/haptic_service.dart';
import '../services/install_source.dart';
import '../services/l10n/locale_controller.dart';
import '../services/lxbox_chat/lxbox_chat.dart';
import '../services/nudges/nudge_nav.dart';
import '../services/payloads/catalog.dart';
import '../services/settings_storage.dart';
import '../services/update_checker.dart';
import '../services/subscription/subscription_identity.dart';
import '../services/version_info.dart';
import '../services/subscription/auto_updater.dart';
import '../widgets/blocks.dart';
import '../widgets/mosaic_navigation_grid.dart';
import '../widgets/expressive/expressive_glyph_plate.dart';
import '../widgets/expressive/expressive_theme.dart';
import '../widgets/expressive/expressive_widgets.dart';
import 'about_screen.dart';
import 'ai_chat/ai_chats_screen.dart';
import 'app_settings_screen.dart';
import 'app_settings_screen/widgets/update_status_sheet.dart';
import 'changelog_screen.dart';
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

part 'settings_hub_layout.dart';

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
  final _search = TextEditingController();
  final _searchFieldKey = GlobalKey();
  bool _searching = false;
  late Future<bool?> _betaChannel = _readUpdateChannel();

  @override
  void initState() {
    super.initState();
    UpdateChecker.I.channelChanges.addListener(_channelChanged);
  }

  @override
  void dispose() {
    UpdateChecker.I.channelChanges.removeListener(_channelChanged);
    _search.dispose();
    super.dispose();
  }

  Future<bool?> _readUpdateChannel() async {
    final version = VersionInfo.I.version;
    if (InstallSourceResolver.current != InstallSource.github ||
        version.trim().isEmpty ||
        version == '0.0.0') {
      return null;
    }
    try {
      // This reads a local preference, not the release API.
      return await UpdateChecker.I.betaUpdatesEnabled(localVersion: version);
    } catch (_) {
      return null;
    }
  }

  void _channelChanged() {
    if (mounted) setState(() => _betaChannel = _readUpdateChannel());
  }

  void _toggleSearch() {
    _settingsSelection(context, ThemeFeedbackAction.settingsGeneric);
    if (_searching) {
      FocusManager.instance.primaryFocus?.unfocus();
      _search.clear();
    }
    setState(() => _searching = !_searching);
  }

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

  String _identitySummary() {
    final id = SubscriptionIdentity.hwid;
    if (id.trim().isEmpty || !isIdentityHeaderValue(id)) {
      return getLocalText.s('No identifier');
    }
    return SubscriptionIdentity.sendHwid
        ? getLocalText.s('Send HWID: On')
        : getLocalText.s('Send HWID: Off');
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
    FocusManager.instance.primaryFocus?.unfocus();
    _settingsSelection(context, ThemeFeedbackAction.settingsGeneric);
    unawaited(showUpdateStatusSheet(context));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      themeNotifier,
      LocaleController.I,
      AiChatController.I,
      LxboxChat.I,
    ]),
    builder: (context, _) => _buildHub(context),
  );

  _AdvancedSettingsScreen _advancedScreen() => _AdvancedSettingsScreen(
    controller: widget.controller,
    subController: widget.subController,
    buildRouteScreen: widget.buildRouteScreen,
    stopForWorkspaceSwitch: widget.stopForWorkspaceSwitch,
    onOpenConnectionTools: widget.onOpenConnectionTools,
  );

  List<_SettingsSection> _dailySections(BuildContext context, String? mode) {
    return [
      _SettingsSection(getLocalText.s('Basics'), [
        _SettingsLink(
          key: const ValueKey('settings-appearance'),
          action: ThemeFeedbackAction.settingsAppearance,
          icon: Icons.palette_outlined,
          title: getLocalText.s('Appearance'),
          aliasId: ThemeLabelId.settingsAppearance,
          subtitle: _appearanceSummary(),
          searchTerms: [
            getLocalText.s('Theme'),
            getLocalText.s('Color palette'),
            getLocalText.s('Home screen design'),
            getLocalText.s('Interface design'),
            getLocalText.s('Signal'),
            getLocalText.s('Poster'),
            getLocalText.s('Section'),
            getLocalText.s('Axis'),
            getLocalText.s('Mosaic'),
            getLocalText.s('Prism'),
            getLocalText.s('Obsidian'),
            getLocalText.s('Atlas'),
            getLocalText.s('Control panel'),
            getLocalText.s('Form'),
            getLocalText.s('Layout'),
            getLocalText.s('Language'),
            getLocalText.s('AMOLED black'),
            getLocalText.s('System'),
            getLocalText.s('Light'),
            getLocalText.s('Dark'),
            getLocalText.s('System colors'),
            getLocalText.s('Copper'),
            getLocalText.s('Ocean'),
            getLocalText.s('Forest'),
            getLocalText.s('Iris'),
            getLocalText.s('Rose'),
            getLocalText.s('Slate'),
            getLocalText.s('Default'),
            getLocalText.s('Allow rotation'),
            getLocalText.s('Two columns on wide screens'),
            getLocalText.s('System default'),
            'English', // l10n-exempt: endonym
            'Русский', // l10n-exempt: endonym
            '中文（简体）', // l10n-exempt: endonym
          ],
          onTap: () =>
              _openDailyRoute((_) => const AppSettingsScreen.appearance()),
        ),
        _SettingsLink(
          key: const ValueKey('settings-device'),
          action: ThemeFeedbackAction.settingsDevice,
          icon: Icons.fingerprint_rounded,
          title: getLocalText.s('Device profile (HWID)'),
          subtitle: _identitySummary(),
          searchTerms: [
            getLocalText.s('Actual request headers'),
            getLocalText.s('Send HWID'),
          ],
          onTap: () => _openDailyRoute((_) => DeviceIdentityScreen.global()),
        ),
        _SettingsLink(
          key: const ValueKey('settings-adapters'),
          action: ThemeFeedbackAction.settingsAdapters,
          icon: Icons.extension_outlined,
          title: getLocalText.s('Community adapters'),
          subtitle: getLocalText.s('Import links from more providers'),
          onTap: () => _openAdapters(context),
        ),
      ]),
      _SettingsSection(getLocalText.s('Connection'), [
        _SettingsLink(
          key: const ValueKey('settings-split-tunnel'),
          action: ThemeFeedbackAction.settingsConnection,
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
        _SettingsLink(
          key: const ValueKey('settings-route-mode'),
          action: ThemeFeedbackAction.settingsRouting,
          icon: Icons.alt_route_outlined,
          title: getLocalText.s('Routing mode'),
          subtitle: _modeSummary(mode),
          onTap: () => _openDailyRoute(
            (_) => SettingsScreen.routingMode(
              subController: widget.subController,
              homeController: widget.controller,
            ),
          ),
        ),
      ]),
    ];
  }

  Widget _searchInput(
    BuildContext context,
    String query, {
    required bool compactSearch,
  }) => Padding(
    key: _searchFieldKey,
    padding: compactSearch
        ? const EdgeInsets.fromLTRB(8, 12, 8, 2)
        : const EdgeInsets.fromLTRB(16, 4, 16, 6),
    child: TextField(
      key: const ValueKey('settings-search-input'),
      controller: _search,
      autofocus: true,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      decoration: InputDecoration(
        isDense: compactSearch ? true : null,
        contentPadding: compactSearch
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
            : null,
        labelText: getLocalText.s('Search'),
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                tooltip: getLocalText.s('Clear'),
                onPressed: () {
                  _search.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close_rounded),
              ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
    ),
  );

  Widget _buildHub(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final media = MediaQuery.of(context);
        final availableHeight = (media.size.height - media.viewInsets.bottom)
            .clamp(0.0, bounds.maxHeight);
        final compactSearch = _searching && availableHeight < 220;
        final query = _searching ? _search.text.trim().toLowerCase() : '';
        final searchField = _searching
            ? _searchInput(context, query, compactSearch: compactSearch)
            : null;
        final searchAction = ExpressiveIconButton(
          key: const ValueKey('settings-search'),
          feedbackManagedByOwner: true,
          tooltip: _searching
              ? getLocalText.s('Close')
              : getLocalText.s('Search settings'),
          icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
          onPressed: _toggleSearch,
        );
        final colors = Theme.of(context).colorScheme;
        return Scaffold(
          key: const ValueKey('settings-hub'),
          appBar: compactSearch
              ? AppBar(
                  key: const ValueKey('settings-compact-search-bar'),
                  automaticallyImplyLeading: !widget.embedded,
                  centerTitle: false,
                  toolbarHeight: (media.textScaler.scale(16) + 44).clamp(
                    72.0,
                    100.0,
                  ),
                  titleSpacing: 0,
                  backgroundColor: colors.surface,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  title: Builder(
                    builder: (barContext) => MediaQuery(
                      data: MediaQuery.of(
                        barContext,
                      ).copyWith(textScaler: media.textScaler),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 16,
                          end: 4,
                        ),
                        child: Row(
                          children: [
                            if (bounds.maxWidth >= 560) ...[
                              Text(
                                getLocalText.s('Settings'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(child: searchField!),
                          ],
                        ),
                      ),
                    ),
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 16),
                      child: searchAction,
                    ),
                  ],
                )
              : ExpressiveTopBar(
                  automaticallyImplyLeading: !widget.embedded,
                  title: Text(getLocalText.s('Settings')),
                  actions: [searchAction],
                ),
          body: FutureBuilder<String?>(
            future: _routingMode,
            builder: (context, mode) => FutureBuilder<bool?>(
              future: _betaChannel,
              builder: (context, channel) {
                final source = InstallSourceResolver.current;
                // Do not show a previous channel as current while the new local
                // preference is being loaded, nor infer it on storage failure.
                final channelLabel = source != InstallSource.github
                    ? source.label
                    : channel.connectionState == ConnectionState.done &&
                          channel.hasData
                    ? channel.data!
                          ? getLocalText.s('Beta channel')
                          : getLocalText.s('Stable channel')
                    : null;
                final daily = _dailySections(context, mode.data);
                final advanced = _advancedScreen();
                final primarySections = advanced
                    .sections(context)
                    .skip(2)
                    .toList();
                final advancedLink = _SettingsLink(
                  key: const ValueKey('settings-advanced'),
                  action: ThemeFeedbackAction.settingsAdvanced,
                  icon: Icons.construction_outlined,
                  title: getLocalText.s('Advanced tools'),
                  subtitle: getLocalText.s('DNS, diagnostics and logs'),
                  onTap: () => _openDailyRoute((_) => advanced),
                );
                final changelogLink = _SettingsLink(
                  key: const ValueKey('settings-search-changelog'),
                  icon: Icons.history_rounded,
                  title: getLocalText.s('Changelog'),
                  subtitle: getLocalText.s('Browse release history offline'),
                  onTap: () => _openDailyRoute(
                    (_) => ChangelogScreen(
                      installedVersion: VersionInfo.I.version,
                    ),
                  ),
                );
                final updates = SettingsReleaseFooter(
                  version: VersionInfo.I.version,
                  channelLabel: channelLabel,
                  padding: EdgeInsets.zero,
                  onUpdates: () => _openUpdates(context),
                );
                final listPadding = EdgeInsets.only(
                  bottom:
                      24 +
                      (widget.embedded
                          ? 0
                          : MediaQuery.paddingOf(context).bottom),
                );
                final results = query.isEmpty
                    ? ListView(
                        // Distinct compositions have different order and row heights.
                        // Retain each design's own reading position without carrying
                        // an unrelated offset over to a freshly selected design.
                        key: ClientDesign.of(context).isLegacy
                            ? const PageStorageKey('settings-list')
                            : PageStorageKey(
                                'settings-list-${ClientDesign.of(context).name}',
                              ),
                        padding: listPadding,
                        children: _settingsLanding(
                          context,
                          daily: daily.first,
                          general: _SettingsSection(getLocalText.s('General'), [
                            ...primarySections.first.links,
                            advancedLink,
                          ]),
                          support: primarySections.last,
                          updates: updates,
                        ),
                      )
                    : ListenableBuilder(
                        listenable: Listenable.merge([
                          widget.controller,
                          AiChatController.I,
                          LxboxChat.I,
                        ]),
                        builder: (context, _) {
                          final sections =
                              [
                                    for (final section in daily)
                                      section.filtered(query),
                                    for (final section in advanced.sections(
                                      context,
                                    ))
                                      section.filtered(
                                        query,
                                        prefix: getLocalText.s(
                                          'Advanced tools',
                                        ),
                                      ),
                                  ]
                                  .where((section) => section.links.isNotEmpty)
                                  .toList();
                          final matchesUpdates = _matchesSettingsQuery(query, [
                            getLocalText.s('Updates'),
                            getLocalText.s('Receive beta updates'),
                            channelLabel ?? '',
                            VersionInfo.I.version,
                          ]);
                          final matchesChangelog = changelogLink.matches(query);
                          final matchesAdvanced = _matchesSettingsQuery(query, [
                            advancedLink.title,
                          ]);
                          final matchesWorkspaces =
                              widget.stopForWorkspaceSwitch != null &&
                              _matchesSettingsQuery(query, [
                                getLocalText.s('Workspaces'),
                              ]);
                          final hasMatches =
                              sections.isNotEmpty ||
                              matchesUpdates ||
                              matchesChangelog ||
                              matchesAdvanced ||
                              matchesWorkspaces;
                          return ListView(
                            key: const PageStorageKey(
                              'settings-search-results',
                            ),
                            padding: listPadding,
                            children: [
                              for (final section in sections)
                                ...section.widgets,
                              if (matchesUpdates ||
                                  matchesChangelog ||
                                  matchesAdvanced) ...[
                                BlockTitle(getLocalText.s('General')),
                                Block(
                                  rowTint: _settingsRowTint,
                                  children: [
                                    if (matchesUpdates) updates,
                                    if (matchesChangelog) changelogLink,
                                    if (matchesAdvanced) advancedLink,
                                  ],
                                ),
                              ],
                              if (matchesWorkspaces) ...[
                                BlockTitle(getLocalText.s('Workspaces')),
                                Block(
                                  children: [
                                    WorkspaceMenuButton(
                                      stopVpn: widget.stopForWorkspaceSwitch!,
                                    ),
                                  ],
                                ),
                              ],
                              if (!hasMatches)
                                Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    getLocalText.s('No matches'),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                            ],
                          );
                        },
                      );
                return Column(
                  children: [
                    if (!compactSearch) ?searchField,
                    Expanded(child: results),
                  ],
                );
              },
            ),
          ),
        );
      },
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
    this.channelLabel,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 0),
  });

  final String version;
  final VoidCallback onUpdates;
  final String? channelLabel;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final installed = version.trim();
    final known = installed.isNotEmpty && installed != '0.0.0';
    return Padding(
      padding: padding,
      child: BlockRow(
        key: const ValueKey('settings-updates'),
        feedbackManagedByOwner: true,
        title: getLocalText.s('Updates'),
        details: known || channelLabel != null
            ? Wrap(
                spacing: 8,
                runSpacing: 2,
                children: [
                  if (known)
                    Text(
                      installed.startsWith('v')
                          ? installed
                          : 'v$installed', // l10n-exempt: installed version
                      key: const ValueKey('settings-release-version'),
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (channelLabel != null) Text(channelLabel!),
                ],
              )
            : null,
        leading:
            MediaQuery.sizeOf(context).width < 380 &&
                MediaQuery.textScalerOf(context).scale(16) > 22
            ? null
            : const ExpressiveGlyphPlate(Icons.system_update_alt_rounded),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onUpdates,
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

  // Search indexes these exact routes, not a separate list of labels with
  // different callbacks. Both paths retain the existing authorization and
  // tunnel-state guards.
  List<_SettingsSection> sections(BuildContext context) {
    final chats = AiChatController.I;
    final colors = Theme.of(context).colorScheme;
    return [
      _SettingsSection(getLocalText.s('Connection'), [
        _SettingsLink(
          key: const ValueKey('settings-search-routing-dns'),
          action: ThemeFeedbackAction.settingsRouting,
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
          action: ThemeFeedbackAction.settingsConnection,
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
            action: ThemeFeedbackAction.settingsConnection,
            selectionHaptic: false,
            onTap: tools,
          ),
      ]),
      _SettingsSection(getLocalText.s('Diagnostics'), [
        _SettingsLink(
          icon: Icons.troubleshoot_outlined,
          title: getLocalText.s('Diagnostics'),
          action: ThemeFeedbackAction.settingsDiagnostics,
          subtitle: getLocalText.s('URL check and speed test'),
          searchTerms: [
            getLocalText.s('Summary for support'),
            getLocalText.s('Preview and copy basic app status'),
          ],
          onTap: () => _openSettingsRoute(
            context,
            (_) => DiagnosticsScreen(homeController: controller),
          ),
        ),
        _SettingsLink(
          icon: Icons.bar_chart_outlined,
          title: getLocalText.s('Statistics'),
          subtitle: controller.state.tunnelUp
              ? getLocalText.s('Traffic by outbound')
              : getLocalText.s('Connect the VPN to see live statistics'),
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
          subtitle: getLocalText.s('App and core logs, crashes, profiling'),
          onTap: () => _openSettingsRoute(context, (_) => const DebugScreen()),
        ),
      ]),
      _SettingsSection(getLocalText.s('General'), [
        _SettingsLink(
          key: const ValueKey('settings-app-prefs'),
          icon: Icons.settings_outlined,
          title: getLocalText.s('App Settings'),
          subtitle: getLocalText.s('Updates, notifications and startup'),
          searchTerms: [getLocalText.s('Backup & restore')],
          onTap: () =>
              _openSettingsRoute(context, (_) => const AppSettingsScreen()),
        ),
      ]),
      _SettingsSection(getLocalText.s('Support'), [
        _SettingsLink(
          key: const ValueKey('settings-support-chats'),
          icon: Icons.forum_outlined,
          title: getLocalText.s('Chats'),
          subtitle: getLocalText.s('Ask for help with the setup'),
          indicator:
              chats.unseenAnywhere || LxboxChat.I.unseen || chats.letters.unseen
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
        _SettingsLink(
          key: const ValueKey('settings-about'),
          icon: Icons.info_outline,
          title: getLocalText.s('About'),
          onTap: () => _openSettingsRoute(context, (_) => const AboutScreen()),
        ),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, AiChatController.I, LxboxChat.I]),
    builder: (context, _) {
      final groups = sections(context);
      return Scaffold(
        appBar: ExpressiveTopBar(title: Text(getLocalText.s('Advanced tools'))),
        body: ListView(
          padding: EdgeInsets.only(
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            // App preferences and support are directly in Settings now;
            // only connection engineering and diagnostics live here.
            for (final group in groups.take(2))
              ..._settingsDesignSection(context, group),
            if (stopForWorkspaceSwitch case final stop?) ...[
              BlockTitle(getLocalText.s('Workspaces')),
              Block(children: [WorkspaceMenuButton(stopVpn: stop)]),
            ],
          ],
        ),
      );
    },
  );
}

bool _matchesSettingsQuery(String query, List<String> labels) {
  final words = query.split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
  final haystack = labels.join(' ').toLowerCase();
  return words.every(haystack.contains);
}

class _SettingsSection {
  const _SettingsSection(this.title, this.links);
  final String title;
  final List<_SettingsLink> links;

  _SettingsSection filtered(String query, {String? prefix}) =>
      _SettingsSection(prefix == null ? title : '$prefix · $title', [
        for (final link in links)
          if (link.matches(query)) link,
      ]);

  List<Widget> get widgets => [
    if (links.isNotEmpty) ...[
      BlockTitle(title),
      MosaicNavigationGrid(
        fallback: Block(rowTint: _settingsRowTint, children: links),
        children: links,
      ),
    ],
  ];
}

class _SettingsLink extends StatelessWidget {
  const _SettingsLink({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.indicator,
    this.searchTerms = const [],
    this.aliasId,
    this.action = ThemeFeedbackAction.settingsGeneric,
    this.selectionHaptic = true,
  });

  final IconData icon;
  final String title;
  final ThemeLabelId? aliasId;
  final ThemeFeedbackAction action;
  final bool selectionHaptic;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? indicator;
  final List<String> searchTerms;

  bool matches(String query) =>
      _matchesSettingsQuery(query, [title, subtitle ?? '', ...searchTerms]);

  VoidCallback? activationFor(BuildContext context) => onTap == null
      ? null
      : () {
          if (selectionHaptic) {
            _settingsSelection(context, action);
          } else {
            ThemeFeedbackScope.recordAccepted(
              context,
              action,
              stock: ThemeFeedbackStockCues.materialTap,
              legacyMaterialTap: true,
            );
          }
          onTap!();
        };

  @override
  Widget build(BuildContext context) {
    // At narrow widths and large system text, keep the full meaningful label
    // instead of retaining a decorative leading icon at the word's expense.
    final compact =
        MediaQuery.sizeOf(context).width < 380 &&
        MediaQuery.textScalerOf(context).scale(16) > 22;
    return BlockRow(
      title: title,
      aliasId: aliasId,
      // These are short instructions, not previews: let them wrap at large text.
      details: subtitle == null ? null : Text(subtitle!),
      leading: compact ? null : ExpressiveGlyphPlate(icon),
      trailing:
          indicator ??
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
      enabled: onTap != null,
      feedbackManagedByOwner: true,
      onTap: activationFor(context),
    );
  }
}

// A tonal role signals the purpose of a section; the original monochrome
// glyphs remain stable across palettes and never compete with the main M.
Color? _settingsRowTint(BuildContext context, Widget row) {
  final cs = Theme.of(context).colorScheme;
  if (row is! _SettingsLink) return null;
  return switch (row.action) {
    ThemeFeedbackAction.settingsConnection ||
    ThemeFeedbackAction.settingsRouting => cs.secondary,
    _ => null,
  };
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
  FocusManager.instance.primaryFocus?.unfocus();
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: RouteSettings(name: name),
      builder: builder,
    ),
  );
}

void _settingsSelection(BuildContext context, ThemeFeedbackAction action) {
  final feedback = ThemeFeedbackScope.recordAccepted(
    context,
    action,
    stock: ThemeFeedbackStockCues.selectionWithClick,
    legacyMaterialTap: true,
  );
  if (!feedback.owned) HapticService.I.onSelection();
}
