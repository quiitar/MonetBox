import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/home_state.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/version_info.dart';
import '../../ui/app_brand.dart';
import '../../widgets/blocks.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../../widgets/safe_bottom.dart';

String _versionLabel() {
  final version = VersionInfo.I.version;
  // PackageInfo has a 0.0.0 fallback; only show a known version shape.
  final valid = RegExp(
    r'^\d{1,6}\.\d{1,6}\.\d{1,6}(?:-(?:alpha|beta|rc|dev)(?:\.\d{1,9})?){0,2}$',
  );
  return version != '0.0.0' && valid.stringMatch(version) == version
      ? version
      : getLocalText.s('Unknown');
}

String _platformLabel() => kIsWeb
    ? 'Web'
    : switch (defaultTargetPlatform) {
        TargetPlatform.android => 'Android',
        TargetPlatform.iOS => 'iOS',
        TargetPlatform.linux => 'Linux',
        TargetPlatform.macOS => 'macOS',
        TargetPlatform.windows => 'Windows',
        TargetPlatform.fuchsia => 'Fuchsia',
      };

/// A snapshot of allowlisted UI facts, not a redacted diagnostic dump.
/// Do not render route/node names, error payloads, logs or cached delay maps.
String captureDiagnosticSummary(HomeState? state) {
  final tunnel = state?.tunnel ?? TunnelStatus.unknown;
  return [
    kAppName,
    getLocalText.s('App version: %s', _versionLabel()),
    getLocalText.s('Platform: %s', _platformLabel()),
    getLocalText.s('VPN state in app: %s', tunnel.label()),
    if (state?.configLoadError == true) getLocalText.s('Config loading error'),
    if (state?.autoApplying == true)
      getLocalText.s('Applying…')
    else if (tunnel.isUp && state?.configChangedNeedRestart == true)
      getLocalText.s('Saved configuration has pending changes'),
    if (!tunnel.isUp &&
        state?.lastStartErrorAt != null &&
        state?.lastStartError.isNotEmpty == true)
      getLocalText.s('Last start reported an error'),
    '',
    getLocalText.s('Snapshot of the app state, not a connection test.'),
  ].join('\n');
}

class DiagnosticSummaryScreen extends StatefulWidget {
  const DiagnosticSummaryScreen({super.key, required this.summary});

  final String summary;

  @override
  State<DiagnosticSummaryScreen> createState() =>
      _DiagnosticSummaryScreenState();
}

class _DiagnosticSummaryScreenState extends State<DiagnosticSummaryScreen> {
  bool _copying = false;

  Future<void> _copy() async {
    if (_copying) return;
    setState(() => _copying = true);
    bool success = false;
    try {
      await Clipboard.setData(ClipboardData(text: widget.summary));
      success = true;
    } catch (_) {
      // Do not display or log arbitrary platform error payloads.
    }
    if (!mounted) return;
    setState(() => _copying = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? getLocalText.s('Copied')
              : getLocalText.s('Could not copy summary'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ExpressiveTopBar(title: Text(getLocalText.s('Diagnostics'))),
    body: ListView(
      padding: const EdgeInsets.only(
        top: 12,
        bottom: 16,
      ).withSafeBottom(context),
      children: [
        BlockTitle(getLocalText.s('Summary for support')),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            getLocalText.s(
              'Only basic app status is included. No server names, addresses, keys or logs. Review before sharing.',
            ),
          ),
        ),
        Block(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                key: const ValueKey('diagnostic-summary-text'),
                widget.summary,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        BlockMainButton(
          key: const ValueKey('diagnostic-summary-copy'),
          label: getLocalText.s('Copy summary'),
          onPressed: _copying ? null : _copy,
        ),
      ],
    ),
  );
}
