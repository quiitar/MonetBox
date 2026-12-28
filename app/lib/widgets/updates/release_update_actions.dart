import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/install_source.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/ota/github_ota_controller.dart';
import '../../services/update_checker.dart';
import '../../services/url_launcher.dart' as url_launcher;
import '../../ui/motion/expressive_motion.dart';
import '../expressive/expressive_widgets.dart';

/// Bounded reflow of changing informational sections. Keep the primary CTA
/// outside these clipping boundaries: new metadata and secondary links must
/// not temporarily obscure the current primary action. Reduced motion
/// bypasses the controller.
class UpdatePanelReflow extends StatelessWidget {
  const UpdatePanelReflow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ExpressiveMotion.reduce(context)
      ? child
      : AnimatedSize(
          duration: ExpressiveMotion.quickSpatial,
          reverseDuration: ExpressiveMotion.effects,
          curve: ExpressiveMotion.spatialCurve,
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.hardEdge,
          child: child,
        );
}

/// Keep status and CTA semantics current on the very first frame. Only the
/// new content receives a short opacity settle; the old label is never kept
/// in a switcher's outgoing stack (where it could suggest the wrong action).
class _CurrentCue extends StatefulWidget {
  const _CurrentCue({required this.identity, required this.child});

  final Object identity;
  final Widget child;

  @override
  State<_CurrentCue> createState() => _CurrentCueState();
}

class _CurrentCueState extends State<_CurrentCue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: ExpressiveMotion.effects,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExpressiveMotion.reduce(context)) _settle.value = 1;
  }

  @override
  void didUpdateWidget(_CurrentCue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity) {
      if (ExpressiveMotion.reduce(context)) {
        _settle.value = 1;
      } else {
        _settle.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _settle,
    child: widget.child,
    builder: (context, child) => Opacity(
      // Text stays readable throughout, never an initially invisible CTA.
      opacity: .8 + .2 * ExpressiveMotion.effectsCurve.transform(_settle.value),
      alwaysIncludeSemantics: true,
      child: child,
    ),
  );
}

/// The transfer bar may ease towards its next value; the displayed percentage
/// and the progress indicator's spoken value are always the actual byte ratio.
class _DownloadMeter extends StatelessWidget {
  const _DownloadMeter({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final end = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final percent = NumberFormat.percentPattern(
      LocaleController.I.effectiveTag,
    ).format(end);
    Widget meter(double value) => LinearProgressIndicator(
      value: value,
      semanticsValue: percent,
      minHeight: 6,
      borderRadius: BorderRadius.circular(999),
      color: scheme.primary,
      backgroundColor: scheme.surfaceContainerHighest,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ExpressiveMotion.reduce(context))
          meter(end)
        else
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: end),
            duration: ExpressiveMotion.effects,
            curve: ExpressiveMotion.effectsCurve,
            builder: (context, value, _) => meter(value),
          ),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ExcludeSemantics(
            child: Text(
              percent,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({
    required this.label,
    required this.icon,
    this.onPressed,
    this.rotating = false,
    this.tonal = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool rotating;
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onPressed,
        // Cancel stays in the same full-width position, with a quiet tone,
        // rather than leaving a vanished download button or shifting links.
        style: tonal
            ? FilledButton.styleFrom(
                backgroundColor: scheme.secondaryContainer,
                foregroundColor: scheme.onSecondaryContainer,
              )
            : null,
        icon: _CurrentCue(
          identity: icon,
          child: icon == Icons.refresh
              ? ExpressiveRotatingIcon(active: rotating, child: Icon(icon))
              : Icon(icon),
        ),
        label: _CurrentCue(identity: label, child: Text(label)),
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
    this.checkEnabled = true,
    this.controller,
  });

  final UpdateInfo? info;
  final VoidCallback? onCheckAgain;
  final bool checking;
  final bool checkEnabled;
  final GitHubOtaController? controller;

  String get _checkLabel =>
      checking ? getLocalText.s("Checking…") : getLocalText.s("Check now");

  Widget _checkPrimary() => _PrimaryAction(
    label: _checkLabel,
    icon: Icons.refresh,
    rotating: checking,
    onPressed: checking || !checkEnabled ? null : onCheckAgain,
  );

  Widget _checkSecondary() => TextButton(
    onPressed: checking || !checkEnabled ? null : onCheckAgain,
    child: Text(_checkLabel),
  );

  @override
  Widget build(BuildContext context) {
    final source = InstallSourceResolver.current;
    final currentInfo = info;
    final release = currentInfo?.ota;
    final notes = currentInfo?.notes?.forLanguage(LocaleController.I.effectiveTag);
    final update = controller ?? GitHubOtaController.I;
    return ListenableBuilder(
      listenable: update,
      builder: (context, _) {
        final activeRelease =
            GitHubOtaController.isSupported() &&
                release != null &&
                release.canDownload
            ? release
            : null;
        final matching =
            activeRelease != null && update.matchesRelease(activeRelease);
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
        final checkIsPrimary =
            onCheckAgain != null &&
            (currentInfo == null ||
                (activeRelease == null && source == InstallSource.github));
        Widget? primary;
        if (activeRelease != null) {
          if (transferring) {
            primary = _PrimaryAction(
              label: getLocalText.s("Cancel"),
              icon: Icons.close,
              tonal: true,
              onPressed: update.cancel,
            );
          } else if (permissionRequired) {
            primary = _PrimaryAction(
              label: getLocalText.s("Android settings"),
              icon: Icons.settings_outlined,
              onPressed: update.openPermissionSettings,
            );
          } else if (phase != OtaPhase.installing &&
              phase != OtaPhase.installed) {
            primary = matching && update.canInstall
                ? _PrimaryAction(
                    label: getLocalText.s("Install update"),
                    icon: Icons.system_update_alt,
                    onPressed: () => update.install(activeRelease),
                  )
                : _PrimaryAction(
                    label: getLocalText.s("Download APK"),
                    icon: Icons.download_outlined,
                    onPressed: update.busy
                        ? null
                        : () => update.download(activeRelease),
                  );
          }
        } else if (checkIsPrimary) {
          // Rechecking can recover the API metadata required for verified OTA.
          primary = _checkPrimary();
        }
        final secondaryCheck =
            onCheckAgain != null &&
            !checkIsPrimary &&
            !transferring &&
            !permissionRequired &&
            phase != OtaPhase.installing;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Animate the measured detail height, not the interactive CTA.
            UpdatePanelReflow(
              key: const ValueKey('ota-details-reflow'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (status != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: _CurrentCue(
                        identity: status,
                        child: Text(status, style: statusStyle),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (phase == OtaPhase.downloading && progress != null)
                    _DownloadMeter(progress: progress),
                ],
              ),
            ),
            if (primary != null)
              KeyedSubtree(
                key: const ValueKey('ota-primary-action'),
                child: primary,
              ),
            UpdatePanelReflow(
              key: const ValueKey('ota-links-reflow'),
              child: Wrap(
                spacing: 8,
                runSpacing: 0,
                children: [
                  if (source == InstallSource.github && notes != null)
                    TextButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text('${getLocalText.s("What's new")} · ${currentInfo!.tag}'),
                          scrollable: true,
                          content: SelectableText(notes),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(getLocalText.s("Close")),
                            ),
                          ],
                        ),
                      ),
                      icon: const Icon(Icons.notes_outlined, size: 18),
                      label: Text(getLocalText.s("What's new")),
                    ),
                  if (currentInfo != null)
                    TextButton.icon(
                      onPressed: () => url_launcher.UrlLauncher.open(
                        source.updateUrl(currentInfo.tag),
                        fallbackUrl: source.updateUrlFallback,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(
                        source == InstallSource.github
                            ? getLocalText.s("View release")
                            : getLocalText.s("Open in %s", source.label),
                      ),
                    ),
                  if (permissionRequired && activeRelease != null)
                    TextButton(
                      onPressed: matching && update.canInstall
                          ? () => update.install(activeRelease)
                          : null,
                      child: Text(getLocalText.s("Install update")),
                    ),
                  if (secondaryCheck) _checkSecondary(),
                ],
              ),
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
