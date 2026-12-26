import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/install_source.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/ota/github_ota_controller.dart';
import '../../services/update_checker.dart';
import '../../services/url_launcher.dart' as url_launcher;
import '../expressive/expressive_widgets.dart';

/// The same check control is the primary action until verified binary
/// metadata is available, and a quiet secondary action afterwards.
class UpdateCheckAction extends StatelessWidget {
  const UpdateCheckAction({
    super.key,
    required this.onPressed,
    this.checking = false,
    this.primary = true,
  });

  final VoidCallback onPressed;
  final bool checking;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      checking ? getLocalText.s("Checking…") : getLocalText.s("Check now"),
    );
    if (!primary) {
      return TextButton(onPressed: checking ? null : onPressed, child: label);
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: checking ? null : onPressed,
        icon: ExpressiveRotatingIcon(
          active: checking,
          child: const Icon(Icons.refresh),
        ),
        label: label,
      ),
    );
  }
}

/// Shared Settings/About controls. Store builds retain their store destination;
/// a cached or rate-limit fallback release cannot enable APK installation.
class ReleaseUpdateActions extends StatelessWidget {
  const ReleaseUpdateActions({
    super.key,
    required this.info,
    this.onCheckAgain,
    this.checking = false,
  });

  final UpdateInfo info;
  final VoidCallback? onCheckAgain;
  final bool checking;

  Widget _check({required bool primary}) => UpdateCheckAction(
    onPressed: onCheckAgain!,
    checking: checking,
    primary: primary,
  );

  Widget _primary(Widget button) =>
      SizedBox(width: double.infinity, child: button);

  @override
  Widget build(BuildContext context) {
    final source = InstallSourceResolver.current;
    final release = info.ota;
    final update = GitHubOtaController.I;
    final browser = TextButton.icon(
      onPressed: () => url_launcher.UrlLauncher.open(
        source.updateUrl(info.tag),
        fallbackUrl: source.updateUrlFallback,
      ),
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text(
        source == InstallSource.github
            ? getLocalText.s("View release")
            : getLocalText.s("Open in %s", source.label),
      ),
    );
    if (!GitHubOtaController.isSupported() ||
        release == null ||
        !release.canDownload) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Rechecking can recover the API metadata required for verified OTA.
          if (onCheckAgain != null && source == InstallSource.github)
            _check(primary: true),
          Wrap(
            spacing: 8,
            children: [
              browser,
              if (onCheckAgain != null && source != InstallSource.github)
                _check(primary: false),
            ],
          ),
        ],
      );
    }

    return ListenableBuilder(
      listenable: update,
      builder: (context, _) {
        final matching = update.tag == release.tag;
        final phase = matching ? update.phase : OtaPhase.idle;
        final problem = matching ? update.problem : null;
        final progress = matching ? update.progress : null;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final statusStyle = theme.textTheme.bodyMedium?.copyWith(
          color: phase == OtaPhase.failed
              ? scheme.error
              : scheme.onSurfaceVariant,
        );
        final status = switch (phase) {
          OtaPhase.downloading => getLocalText.s("Downloading update…"),
          OtaPhase.verifying => getLocalText.s("Verifying APK…"),
          OtaPhase.ready => getLocalText.s("APK verified and ready to install"),
          OtaPhase.installing => getLocalText.s(
            "Confirm the update in Android",
          ),
          OtaPhase.permissionRequired => getLocalText.s(
            "Allow installation in Android settings, then try again.",
          ),
          OtaPhase.installCanceled => getLocalText.s("Installation canceled"),
          OtaPhase.installed => getLocalText.s("Update installed"),
          OtaPhase.failed => _errorText(problem),
          OtaPhase.idle => null,
        };
        final transferring =
            phase == OtaPhase.downloading || phase == OtaPhase.verifying;
        final permissionRequired = phase == OtaPhase.permissionRequired;
        final actionable =
            phase != OtaPhase.installing &&
            phase != OtaPhase.installed &&
            !transferring;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (status != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(status, style: statusStyle),
              ),
              const SizedBox(height: 8),
            ],
            if (phase == OtaPhase.downloading && progress != null) ...[
              ExpressiveProgress(value: progress),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ExcludeSemantics(
                  child: Text(
                    NumberFormat.percentPattern(
                      LocaleController.I.effectiveTag,
                    ).format(progress),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
            if (permissionRequired)
              _primary(
                FilledButton.icon(
                  onPressed: update.openPermissionSettings,
                  icon: const Icon(Icons.settings_outlined),
                  label: Text(getLocalText.s("Android settings")),
                ),
              )
            else if (actionable)
              if (matching && update.canInstall)
                _primary(
                  FilledButton.icon(
                    onPressed: () => update.install(release),
                    icon: const Icon(Icons.system_update_alt),
                    label: Text(getLocalText.s("Install update")),
                  ),
                )
              else
                _primary(
                  FilledButton.icon(
                    onPressed: update.busy
                        ? null
                        : () => update.download(release),
                    icon: const Icon(Icons.download_outlined),
                    label: Text(getLocalText.s("Download APK")),
                  ),
                ),
            Wrap(
              spacing: 8,
              runSpacing: 0,
              children: [
                if (transferring)
                  TextButton(
                    onPressed: update.cancel,
                    child: Text(getLocalText.s("Cancel")),
                  ),
                if (permissionRequired)
                  TextButton(
                    onPressed: matching && update.canInstall
                        ? () => update.install(release)
                        : null,
                    child: Text(getLocalText.s("Install update")),
                  ),
                browser,
                if (onCheckAgain != null &&
                    !transferring &&
                    !permissionRequired &&
                    phase != OtaPhase.installing)
                  _check(primary: false),
              ],
            ),
          ],
        );
      },
    );
  }

  static String _errorText(OtaProblem? problem) => switch (problem) {
    OtaProblem.network => getLocalText.s(
      "Download failed. Check your connection and try again.",
    ),
    OtaProblem.integrity => getLocalText.s(
      "The APK failed its integrity check.",
    ),
    OtaProblem.storage => getLocalText.s(
      "Could not read or save the APK. Download it again.",
    ),
    OtaProblem.incompatible => getLocalText.s(
      "No compatible APK was found for this device.",
    ),
    OtaProblem.package => getLocalText.s("The APK belongs to a different app."),
    OtaProblem.version => getLocalText.s(
      "The APK is not a newer build of this app.",
    ),
    OtaProblem.signature => getLocalText.s(
      "The APK was signed with a different key.",
    ),
    OtaProblem.installer ||
    null => getLocalText.s("Android could not install this update."),
  };
}
