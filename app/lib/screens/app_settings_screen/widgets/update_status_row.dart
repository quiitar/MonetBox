import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../services/relative_time.dart';
import '../../../services/update_checker.dart';
import '../../../services/version_info.dart';
import '../../../widgets/updates/release_update_actions.dart';

/// Shared update panel for the settings sheet, General and About. Opening it
/// reads local status only; fetching a release is always a separate action.
class UpdateStatusRow extends StatefulWidget {
  const UpdateStatusRow({
    super.key,
    this.showInstalledVersion = true,
    this.showHeading = false,
    this.checkOnOpen = false,
  });

  final bool showInstalledVersion;
  final bool showHeading;

  /// Only the explicit update notification action requests a fresh check.
  /// Opening ordinary Settings or About never starts a network request.
  final bool checkOnOpen;

  @override
  State<UpdateStatusRow> createState() => _UpdateStatusRowState();
}

class _UpdateStatusRowState extends State<UpdateStatusRow> {
  DateTime? _lastCheck;
  bool _checking = false;
  UpdateCheckResult? _result;

  @override
  void initState() {
    super.initState();
    if (widget.checkOnOpen) {
      unawaited(_checkNow());
    } else {
      unawaited(_loadLastCheck());
    }
  }

  Future<void> _loadLastCheck() async {
    final dt = await UpdateChecker.I.lastCheckFor(
      localVersion: VersionInfo.I.version,
    );
    if (mounted && !_checking) setState(() => _lastCheck = dt);
  }

  Future<void> _checkNow() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _result = null;
    });
    UpdateCheckResult result;
    DateTime? dt = _lastCheck;
    try {
      result = await UpdateChecker.I.forceCheck(
        localVersion: VersionInfo.I.version,
      );
      dt = await UpdateChecker.I.lastCheckFor(
        localVersion: VersionInfo.I.version,
      );
    } catch (_) {
      result = UpdateCheckResult.failed(getLocalText.s("unknown error"));
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _lastCheck = dt;
      _result = result;
    });
  }

  String? _status(UpdateInfo? info) {
    if (info != null) {
      return widget.showInstalledVersion
          ? getLocalText.s(1, "%s available", info.tag)
          : getLocalText.s("%s available", info.tag);
    }
    switch (_result?.kind) {
      case UpdateCheckKind.upToDate:
        return getLocalText.s("You're up to date");
      case UpdateCheckKind.noRelease:
        return _result!.beta
            ? getLocalText.s(
                "No verified beta APK has been published on GitHub",
              )
            : getLocalText.s("No stable GitHub release has been published");
      case UpdateCheckKind.newer:
      case UpdateCheckKind.failed:
      case UpdateCheckKind.skipped:
        return null;
      case null:
        return _lastCheck == null || _checking
            ? null
            : getLocalText.s("No updates pending");
    }
  }

  String? get _notice => switch (_result?.kind) {
    UpdateCheckKind.failed => getLocalText.s(
      "Check failed: %s",
      _result?.message ?? getLocalText.s("unknown error"),
    ),
    UpdateCheckKind.skipped => getLocalText.s(
      "Check skipped: %s",
      _result?.message ?? '',
    ),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleStyle = theme.textTheme.titleMedium;
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final lastCheckText = _lastCheck == null
        ? getLocalText.s("Last check: never")
        : getLocalText.s(
            "Last check: %s",
            relativeTime(DateTime.now(), _lastCheck!),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: ValueListenableBuilder<UpdateInfo?>(
        valueListenable: UpdateChecker.I.latest,
        builder: (context, info, _) {
          final status = _status(info);
          final notice = _notice;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UpdatePanelReflow(
                key: const ValueKey('ota-metadata-reflow'),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.showHeading) ...[
                      Text(getLocalText.s("Updates"), style: titleStyle),
                      const SizedBox(height: 8),
                    ],
                    if (status != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          status,
                          style: titleStyle?.copyWith(
                            color: info == null
                                ? scheme.onSurface
                                : scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    if (widget.showInstalledVersion) ...[
                      Text(
                        getLocalText.s(
                          "Installed version: %s",
                          VersionInfo.I.version,
                        ),
                        style: status == null ? titleStyle : detailStyle,
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(lastCheckText, style: detailStyle),
                    if (info != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        info.publishedAt != null
                            ? getLocalText.s(
                                "Released %s",
                                relativeTime(DateTime.now(), info.publishedAt!),
                              )
                            : getLocalText.s("(cached info)"),
                        style: detailStyle,
                      ),
                    ],
                    if (notice != null) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          notice,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: _result?.kind == UpdateCheckKind.failed
                                ? scheme.error
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ReleaseUpdateActions(
                info: info,
                onCheckAgain: _checkNow,
                checking: _checking,
              ),
            ],
          );
        },
      ),
    );
  }
}
