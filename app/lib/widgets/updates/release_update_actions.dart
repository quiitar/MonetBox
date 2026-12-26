import 'package:flutter/material.dart';

import '../../services/install_source.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/ota/github_ota_controller.dart';
import '../../services/update_checker.dart';
import '../../services/url_launcher.dart' as url_launcher;
import '../expressive/expressive_widgets.dart';

/// Shared Settings/About controls. Store builds keep their store destination;
/// a cached or rate-limit fallback release can only open its GitHub page.
class ReleaseUpdateActions extends StatelessWidget {
  const ReleaseUpdateActions({super.key, required this.info});

  final UpdateInfo info;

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
      return Align(alignment: AlignmentDirectional.centerStart, child: browser);
    }

    return ListenableBuilder(
      listenable: update,
      builder: (context, _) {
        final matching = update.tag == release.tag;
        final phase = matching ? update.phase : OtaPhase.idle;
        final problem = matching ? update.problem : null;
        final progress = matching ? update.progress : null;
        final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (status != null)
              Semantics(liveRegion: true, child: Text(status, style: style)),
            if (phase == OtaPhase.downloading && progress != null) ...[
              const SizedBox(height: 8),
              ExpressiveProgress(value: progress),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (phase == OtaPhase.downloading ||
                    phase == OtaPhase.verifying)
                  TextButton(
                    onPressed: update.cancel,
                    child: Text(getLocalText.s("Cancel")),
                  )
                else if (phase != OtaPhase.installing &&
                    phase != OtaPhase.installed)
                  if (matching && update.canInstall)
                    FilledButton.icon(
                      onPressed: () => update.install(release),
                      icon: const Icon(Icons.system_update_alt),
                      label: Text(getLocalText.s("Install update")),
                    )
                  else
                    FilledButton.icon(
                      onPressed: update.busy
                          ? null
                          : () => update.download(release),
                      icon: const Icon(Icons.download_outlined),
                      label: Text(getLocalText.s("Download APK")),
                    ),
                if (phase == OtaPhase.permissionRequired)
                  OutlinedButton(
                    onPressed: update.openPermissionSettings,
                    child: Text(getLocalText.s("Android settings")),
                  ),
                browser,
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
