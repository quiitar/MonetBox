import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/install_source.dart';
import '../../../models/theme_feedback.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/ota/github_ota_controller.dart';
import '../../../services/relative_time.dart';
import '../../../services/settings_storage.dart';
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
  bool _loadingLocal = true;
  bool _savingBeta = false;
  bool? _betaEnabled;
  String? _preferenceError;
  int _statusGeneration = 0;
  UpdateCheckResult? _result;

  bool get _github => InstallSourceResolver.current == InstallSource.github;

  @override
  void initState() {
    super.initState();
    UpdateChecker.I.channelChanges.addListener(_channelChanged);
    unawaited(_initialize());
  }

  @override
  void dispose() {
    UpdateChecker.I.channelChanges.removeListener(_channelChanged);
    super.dispose();
  }

  Future<void> _initialize() async {
    await _loadLocalStatus();
    if (mounted && widget.checkOnOpen) await _checkNow();
  }

  void _channelChanged() {
    // The writer reads the new status once its own save/hydration completes.
    // Other mounted panels may have a result from the previously selected feed.
    if (!_savingBeta && mounted) {
      unawaited(_loadLocalStatus(clearResult: true));
    }
  }

  Future<void> _loadLocalStatus({
    bool clearResult = false,
    bool finishSaving = false,
    String? error,
  }) async {
    final generation = ++_statusGeneration;
    setState(() {
      _loadingLocal = true;
      _preferenceError = error;
      if (clearResult) {
        _checking = false;
        _result = null;
        _lastCheck = null;
      }
    });
    final localVersion = VersionInfo.I.version;
    bool? beta = _betaEnabled;
    DateTime? dt;
    try {
      beta = _github
          ? await UpdateChecker.I.betaUpdatesEnabled(localVersion: localVersion)
          : null;
      dt = await UpdateChecker.I.lastCheckFor(localVersion: localVersion);
    } catch (_) {
      error ??= getLocalText.s("Could not load update preferences.");
    }
    if (!mounted || generation != _statusGeneration) return;
    setState(() {
      _betaEnabled = beta;
      _loadingLocal = false;
      if (finishSaving) _savingBeta = false;
      _lastCheck = dt;
      _preferenceError = error;
    });
  }

  Future<void> _changeBeta(bool enabled) async {
    if (!_github ||
        _betaEnabled == null ||
        _betaEnabled == enabled ||
        _loadingLocal ||
        _savingBeta ||
        _checking ||
        GitHubOtaController.I.busy) {
      return;
    }
    ThemeFeedbackScope.recordAccepted(
      context,
      ThemeFeedbackAction.settingsUpdateChannel,
      stock: ThemeFeedbackStockCues.materialTap,
      legacyMaterialTap: true,
    );
    final previous = _betaEnabled!;
    _statusGeneration++;
    setState(() {
      _betaEnabled = enabled;
      _savingBeta = true;
      _result = null;
      _lastCheck = null;
      _preferenceError = null;
    });
    String? error;
    try {
      await UpdateChecker.I.setBetaUpdatesEnabled(
        localVersion: VersionInfo.I.version,
        enabled: enabled,
      );
    } catch (_) {
      error = getLocalText.s("Could not save update preferences.");
      if (mounted) setState(() => _betaEnabled = previous);
    }
    if (!mounted) return;
    // Local reads and cache hydration only: a check is always explicit.
    await _loadLocalStatus(clearResult: true, finishSaving: true, error: error);
  }

  Future<void> _checkNow() async {
    if (_checking ||
        _loadingLocal ||
        _savingBeta ||
        GitHubOtaController.I.busy) {
      return;
    }
    final generation = ++_statusGeneration;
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
    if (!mounted || generation != _statusGeneration) return;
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
                "No compatible verified stable or beta APK was found on GitHub",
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
      child: ListenableBuilder(
        listenable: Listenable.merge([
          UpdateChecker.I.latest,
          GitHubOtaController.I,
          SettingsStorage.nativePrefsGeneration,
        ]),
        builder: (context, _) {
          // A release from the previous feed must never expose an actionable
          // download while saving/reloading the selected channel.
          final candidate = UpdateChecker.I.latest.value;
          final offer = candidate?.ota;
          final info =
              _savingBeta || _loadingLocal ||
                  (offer != null && !UpdateChecker.I.isCurrentOffer(offer))
              ? null
              : candidate;
          final checksBlocked =
              _loadingLocal || _savingBeta || GitHubOtaController.I.busy;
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
                          VersionInfo.I.versionAndBuild,
                        ),
                        style: status == null ? titleStyle : detailStyle,
                      ),
                      const SizedBox(height: 4),
                    ],
                    if (info == null && _result?.checkedTag != null)
                      Text(
                        getLocalText.s("Latest checked release: %s", _result!.checkedTag!),
                        style: detailStyle,
                      ),
                    if (!_loadingLocal && !_savingBeta)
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

              if (_github && _betaEnabled != null) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const ValueKey('ota-beta-updates'),
                  enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
                  contentPadding: EdgeInsets.zero,
                  title: Text(getLocalText.s("Receive beta updates")),
                  subtitle: Text(
                    getLocalText.s(
                      "Check preliminary releases in addition to stable ones. Beta versions may be less reliable.",
                    ),
                  ),
                  value: _betaEnabled!,
                  controlAffinity: ListTileControlAffinity.trailing,
                  onChanged: checksBlocked || _checking ? null : _changeBeta,
                ),
              ],
              if (_preferenceError != null) ...[
                const SizedBox(height: 4),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _preferenceError!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ReleaseUpdateActions(
                info: info,
                onCheckAgain: _checkNow,
                checking: _checking,
                checkEnabled: !checksBlocked,
              ),
            ],
          );
        },
      ),
    );
  }
}
