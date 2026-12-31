import 'package:flutter/material.dart';
import '../../widgets/expressive/expressive_widgets.dart';

import '../../controllers/home_controller.dart';
import '../../services/l10n/locale_controller.dart';
import '../../widgets/blocks.dart';
import '../../widgets/safe_bottom.dart';
import '../speed_test_screen.dart';
import 'diagnostic_summary_screen.dart';
import 'dns_tool.dart';
import 'exits_tool.dart';
import 'keys_tool.dart';
import 'network_quality_tab.dart';
import 'path_mtu_tab.dart';
import 'rule_sets_tool.dart';
import 'stun_tab.dart';
import 'time_tool.dart';
import 'url_check_tab.dart';

/// Инструменты раздела Diagnostics. Порядок — как у `kNudgeRouteTabs`
/// (адреса `route:diagnostics/<имя>`), место на экране задаёт [_blocks].
enum DiagnosticsTool {
  urlCheck,
  stun,
  networkQuality,
  speedTest,
  pathMtu,
  exits,
  ruleSets,
  dns,
  time,
  wireguardKeys,
  uuid,
}

/// §687, задача 822 — раздел Diagnostics: список инструментов тремя блоками.
/// С [tool] — сразу экран инструмента.
class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({super.key, required this.homeController, this.tool});

  final HomeController homeController;
  final DiagnosticsTool? tool;

  static List<(String, List<DiagnosticsTool>)> _blocks() => [
    (
      getLocalText.s("Site"),
      const [
        DiagnosticsTool.urlCheck,
        DiagnosticsTool.exits,
        DiagnosticsTool.ruleSets,
        DiagnosticsTool.dns,
      ],
    ),
    (
      getLocalText.s("Network"),
      const [
        DiagnosticsTool.networkQuality,
        DiagnosticsTool.speedTest,
        DiagnosticsTool.stun,
        DiagnosticsTool.pathMtu,
      ],
    ),
    (
      getLocalText.s("Keys and time"),
      const [
        DiagnosticsTool.time,
        DiagnosticsTool.wireguardKeys,
        DiagnosticsTool.uuid,
      ],
    ),
  ];

  static (IconData, String, String) _about(DiagnosticsTool t) => switch (t) {
    DiagnosticsTool.urlCheck => (
      Icons.web_asset,
      getLocalText.s("Address check"),
      getLocalText.s("Where a site or an app goes and whether it opens"),
    ),
    DiagnosticsTool.exits => (
      Icons.dns_outlined,
      getLocalText.s("Which server opens it"),
      getLocalText.s("Tries the site through your servers"),
    ),
    DiagnosticsTool.ruleSets => (
      Icons.list,
      getLocalText.s("Which rule set holds it"),
      getLocalText.s("Looks for the site in the downloaded lists"),
    ),
    DiagnosticsTool.dns => (
      Icons.search,
      getLocalText.s("DNS and WHOIS"),
      getLocalText.s("DNS records and who owns the site"),
    ),
    DiagnosticsTool.networkQuality => (
      Icons.network_check,
      getLocalText.s("Network Quality"),
      getLocalText.s("Latency and response under load"),
    ),
    DiagnosticsTool.speedTest => (
      Icons.speed_outlined,
      getLocalText.s("Speed Test"),
      getLocalText.s("Download and upload"),
    ),
    DiagnosticsTool.stun => (
      Icons.swap_vert,
      getLocalText.s("NAT and UDP"),
      getLocalText.s("STUN check: external address and NAT type"),
    ),
    DiagnosticsTool.pathMtu => (
      Icons.straighten,
      getLocalText.s("Packet size"),
      getLocalText.s("Path MTU: the largest packet that gets through whole"),
    ),
    DiagnosticsTool.time => (
      Icons.schedule,
      getLocalText.s("Exact time"),
      getLocalText.s("How far the phone clock is off"),
    ),
    DiagnosticsTool.wireguardKeys => (
      Icons.key_outlined,
      getLocalText.s("WireGuard keys"),
      getLocalText.s("A new pair of keys"),
    ),
    DiagnosticsTool.uuid => (
      Icons.pin_outlined,
      'UUID', // l10n-exempt: a name
      getLocalText.s("A new identifier"),
    ),
  };

  Widget _toolBody(DiagnosticsTool t) => switch (t) {
    DiagnosticsTool.urlCheck => UrlCheckTab(homeController: homeController),
    DiagnosticsTool.stun => StunTab(homeController: homeController),
    DiagnosticsTool.networkQuality => NetworkQualityTab(
      homeController: homeController,
    ),
    DiagnosticsTool.speedTest => SpeedTestScreen(
      homeController: homeController,
      embedded: true,
    ),
    DiagnosticsTool.pathMtu => const PathMtuTab(),
    DiagnosticsTool.exits => ExitsTool(homeController: homeController),
    DiagnosticsTool.ruleSets => RuleSetsTool(homeController: homeController),
    DiagnosticsTool.dns => DnsTool(homeController: homeController),
    DiagnosticsTool.time => const TimeTool(),
    DiagnosticsTool.wireguardKeys => const WireguardKeysTool(),
    DiagnosticsTool.uuid => const UuidTool(),
  };

  @override
  Widget build(BuildContext context) {
    if (tool case final t?) {
      return Scaffold(
        // Полное имя рядом со стрелкой «назад» не помещается.
        appBar: ExpressiveTopBar(
          title: Text(
            t == DiagnosticsTool.exits
                ? getLocalText.s("Which server")
                : _about(t).$2,
          ),
        ),
        body: _toolBody(t),
      );
    }
    return _DiagnosticsWorkspace(homeController: homeController);
  }
}

/// The diagnostic catalogue is a navigation workspace, not a running test.
/// Search only the local descriptions; opening a tool keeps its existing
/// explicit operation/consent behavior and returns to the same query.
class _DiagnosticsWorkspace extends StatefulWidget {
  const _DiagnosticsWorkspace({required this.homeController});
  final HomeController homeController;

  @override
  State<_DiagnosticsWorkspace> createState() => _DiagnosticsWorkspaceState();
}

class _DiagnosticsWorkspaceState extends State<_DiagnosticsWorkspace> {
  final _query = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    if (_searching) {
      FocusManager.instance.primaryFocus?.unfocus();
      _query.clear();
    }
    setState(() => _searching = !_searching);
  }

  @override
  Widget build(BuildContext context) {
    final words = _query.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    final sections = [
      for (final (title, tools) in DiagnosticsScreen._blocks())
        (
          title,
          [
            for (final tool in tools)
              if (words.every(
                (word) => [
                  title,
                  DiagnosticsScreen._about(tool).$2,
                  DiagnosticsScreen._about(tool).$3,
                ].join(' ').toLowerCase().contains(word),
              ))
                tool,
          ],
        ),
    ].where((section) => section.$2.isNotEmpty).toList();
    final support = getLocalText.s('Support');
    final summaryTitle = getLocalText.s('Summary for support');
    final summarySubtitle = getLocalText.s('Preview and copy basic app status');
    final summaryMatches = words.every(
      (word) => [
        support,
        summaryTitle,
        summarySubtitle,
      ].join(' ').toLowerCase().contains(word),
    );
    return PopScope<Object?>(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) _toggleSearch();
      },
      child: Scaffold(
        appBar: ExpressiveTopBar(
          title: Text(getLocalText.s('Diagnostics')),
          actions: [
            ExpressiveIconButton(
              key: const ValueKey('diagnostics-search'),
              tooltip: _searching
                  ? getLocalText.s('Close')
                  : getLocalText.s('Search'),
              icon: Icon(
                _searching ? Icons.close_rounded : Icons.search_rounded,
              ),
              onPressed: _toggleSearch,
            ),
          ],
        ),
        body: Column(
          children: [
            if (_searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  key: const ValueKey('diagnostics-search-input'),
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  decoration: InputDecoration(
                    labelText: getLocalText.s('Search'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: getLocalText.s('Clear'),
                            onPressed: () {
                              _query.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear_rounded),
                          ),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                key: const PageStorageKey('diagnostics-workspace-list'),
                padding: const EdgeInsets.only(
                  bottom: 16,
                ).withSafeBottom(context),
                children: [
                  if (summaryMatches) ...[
                    BlockTitle(support),
                    Block(
                      children: [
                        BlockLinkRow(
                          key: const ValueKey('diagnostics-support-summary'),
                          icon: Icons.fact_check_outlined,
                          title: summaryTitle,
                          subtitle: summarySubtitle,
                          onTap: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            final home = widget.homeController;
                            final report = captureDiagnosticSummary(
                              home.stale ? null : home.state,
                            );
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    DiagnosticSummaryScreen(summary: report),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                  if (sections.isEmpty && !summaryMatches)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(getLocalText.s('No matches')),
                      ),
                    ),
                  for (final (title, tools) in sections) ...[
                    BlockTitle(title),
                    Block(
                      children: [
                        for (final t in tools)
                          BlockLinkRow(
                            key: ValueKey('diagnostics-${t.name}'),
                            icon: DiagnosticsScreen._about(t).$1,
                            title: DiagnosticsScreen._about(t).$2,
                            subtitle: DiagnosticsScreen._about(t).$3,
                            onTap: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => DiagnosticsScreen(
                                    homeController: widget.homeController,
                                    tool: t,
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
