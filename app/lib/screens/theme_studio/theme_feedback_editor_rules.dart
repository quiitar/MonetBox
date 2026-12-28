import '../../models/theme_feedback.dart';
import '../../ui/theme/theme_feedback_scope.dart';

enum StudioFeedbackPreset { standard, subtle, silent }

enum StudioFeedbackOrigin { system, defaults, category, action }

/// An inspector scope. Exactly one category or action is present, or neither
/// for all-control defaults; there is no string interpretation.
final class StudioFeedbackTarget {
  const StudioFeedbackTarget.defaults() : group = null, action = null;
  const StudioFeedbackTarget.category(this.group) : action = null;
  const StudioFeedbackTarget.action(this.action) : group = null;
  final ThemeFeedbackGroup? group;
  final ThemeFeedbackAction? action;
  ThemeFeedbackAction get previewAction =>
      action ?? group?.genericAction ?? ThemeFeedbackAction.commonGeneric;
}

ThemeFeedbackCue studioFeedbackPresetCue(StudioFeedbackPreset preset) =>
    switch (preset) {
      StudioFeedbackPreset.standard => const ThemeFeedbackCue(),
      StudioFeedbackPreset.subtle => const ThemeFeedbackCue(
        sound: ThemeFeedbackSound.off(),
        haptic: ThemeFeedbackHaptic.preset(
          ThemeFeedbackHapticPreset.lightImpact,
        ),
      ),
      StudioFeedbackPreset.silent => const ThemeFeedbackCue(
        sound: ThemeFeedbackSound.off(),
        haptic: ThemeFeedbackHaptic.off(),
      ),
    };

ThemeFeedback studioFeedbackApplyPreset(
  ThemeFeedback feedback,
  StudioFeedbackPreset preset,
) => feedback.withDefaults(studioFeedbackPresetCue(preset));

ThemeFeedbackCue studioFeedbackCueAt(
  ThemeFeedback feedback,
  StudioFeedbackTarget target,
) {
  final action = target.action;
  final group = target.group;
  if (action != null) {
    return feedback.actions[action] ?? const ThemeFeedbackCue();
  }
  if (group != null) return feedback.groups[group] ?? const ThemeFeedbackCue();
  return feedback.defaults;
}

ThemeFeedback studioFeedbackSetCue(
  ThemeFeedback feedback,
  StudioFeedbackTarget target,
  ThemeFeedbackCue cue,
) {
  final action = target.action;
  final group = target.group;
  if (action != null) return feedback.withAction(action, cue);
  if (group != null) return feedback.withGroup(group, cue);
  return feedback.withDefaults(cue);
}

/// Stock is deliberately contextual rather than a promise to produce an
/// effect even if Android's owner or the device has disabled it.
ThemeFeedbackCue studioFeedbackStock(
  ThemeFeedbackAction action,
) => switch (action.stock) {
  ThemeFeedbackStock.framework => ThemeFeedbackStockCues.materialTap,
  ThemeFeedbackStock.silent => const ThemeFeedbackCue(
    sound: ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.off(),
  ),
  ThemeFeedbackStock.selection => const ThemeFeedbackCue(
    sound: ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.selection),
  ),
  ThemeFeedbackStock.lightImpact => const ThemeFeedbackCue(
    sound: ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.lightImpact),
  ),
  ThemeFeedbackStock.mediumImpact => const ThemeFeedbackCue(
    sound: ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.mediumImpact),
  ),
};

typedef StudioFeedbackResolution = ({
  ThemeFeedbackCue cue,
  StudioFeedbackOrigin soundOrigin,
  StudioFeedbackOrigin hapticOrigin,
});

StudioFeedbackResolution studioFeedbackResolve(
  ThemeFeedback feedback,
  StudioFeedbackTarget target,
) {
  final action = target.action;
  final group = target.group ?? action?.group;
  final actionValue = action == null ? null : feedback.actions[action];
  final groupValue = group == null ? null : feedback.groups[group];
  final baseline = studioFeedbackStock(target.previewAction);
  final sound =
      actionValue?.sound ??
      groupValue?.sound ??
      feedback.defaults.sound ??
      baseline.sound;
  final haptic =
      actionValue?.haptic ??
      groupValue?.haptic ??
      feedback.defaults.haptic ??
      baseline.haptic;
  return (
    cue: ThemeFeedbackCue(sound: sound, haptic: haptic),
    soundOrigin: actionValue?.sound != null
        ? StudioFeedbackOrigin.action
        : groupValue?.sound != null
        ? StudioFeedbackOrigin.category
        : feedback.defaults.sound != null
        ? StudioFeedbackOrigin.defaults
        : StudioFeedbackOrigin.system,
    hapticOrigin: actionValue?.haptic != null
        ? StudioFeedbackOrigin.action
        : groupValue?.haptic != null
        ? StudioFeedbackOrigin.category
        : feedback.defaults.haptic != null
        ? StudioFeedbackOrigin.defaults
        : StudioFeedbackOrigin.system,
  );
}

ThemeFeedbackPulse _pulse({
  int durationMs = 24,
  int gapAfterMs = 0,
  int amplitudePermille = 400,
}) => ThemeFeedbackPulse(
  durationMs: durationMs,
  gapAfterMs: gapAfterMs,
  amplitudePermille: amplitudePermille,
);

ThemeFeedbackHaptic studioDefaultPattern() =>
    ThemeFeedbackHaptic.pattern([_pulse()]);

int studioPatternDuration(List<ThemeFeedbackPulse> pulses) => pulses.fold(
  0,
  (total, pulse) => total + pulse.durationMs + pulse.gapAfterMs,
);

List<ThemeFeedbackPulse> studioPatternAdd(List<ThemeFeedbackPulse> pulses) {
  if (pulses.length >= ThemeFeedbackHaptic.maxPulses ||
      studioPatternDuration(pulses) + 2 > ThemeFeedbackHaptic.maxPatternMs) {
    return pulses;
  }
  final remaining =
      ThemeFeedbackHaptic.maxPatternMs - studioPatternDuration(pulses);
  final gap = (remaining ~/ 3).clamp(1, 8);
  final last = pulses.last;
  return [
    ...pulses.take(pulses.length - 1),
    _pulse(
      durationMs: last.durationMs,
      gapAfterMs: gap,
      amplitudePermille: last.amplitudePermille,
    ),
    _pulse(durationMs: (remaining - gap).clamp(1, 24)),
  ];
}

List<ThemeFeedbackPulse> studioPatternEdit(
  List<ThemeFeedbackPulse> pulses,
  int index, {
  int? durationMs,
  int? gapAfterMs,
  int? amplitudePermille,
}) {
  final pulse = pulses[index];
  final available =
      ThemeFeedbackHaptic.maxPatternMs -
      (studioPatternDuration(pulses) - pulse.durationMs - pulse.gapAfterMs);
  final trailing = index == pulses.length - 1;
  final gapFloor = trailing ? 0 : 1;
  final duration = (durationMs ?? pulse.durationMs).clamp(
    1,
    available - gapFloor,
  );
  final gap = trailing
      ? 0
      : (gapAfterMs ?? pulse.gapAfterMs).clamp(gapFloor, available - duration);
  return [
    ...pulses.take(index),
    _pulse(
      durationMs: duration,
      gapAfterMs: gap,
      amplitudePermille: (amplitudePermille ?? pulse.amplitudePermille).clamp(
        1,
        1000,
      ),
    ),
    ...pulses.skip(index + 1),
  ];
}

List<ThemeFeedbackPulse> studioPatternRemove(
  List<ThemeFeedbackPulse> pulses,
  int index,
) {
  if (pulses.length <= 1) return pulses;
  final next = [...pulses]..removeAt(index);
  final last = next.last;
  next[next.length - 1] = _pulse(
    durationMs: last.durationMs,
    amplitudePermille: last.amplitudePermille,
  );
  return next;
}

bool studioFeedbackClipReferenced(ThemeFeedback feedback, String digest) => [
  feedback.defaults,
  ...feedback.groups.values,
  ...feedback.actions.values,
].any((cue) => cue.sound?.sha256 == digest);

enum StudioFeedbackCoverage { bound, categoryFallback, previewOnly }

/// Conservative coverage of the accepted-action hooks in the shipping UI.
/// New actual owner bindings update this allowlist; never infer live coverage
/// from the registry, preview examples or localized titles.
const studioFeedbackBoundActions = <ThemeFeedbackAction>{
  ThemeFeedbackAction.adaptersDetail,
  ThemeFeedbackAction.adaptersRefresh,
  ThemeFeedbackAction.adaptersSelect,
  ThemeFeedbackAction.changelogVersion,
  ThemeFeedbackAction.commonBack,
  ThemeFeedbackAction.commonCheckbox,
  ThemeFeedbackAction.commonCopy,
  ThemeFeedbackAction.commonExpand,
  ThemeFeedbackAction.commonLongPress,
  ThemeFeedbackAction.commonMenu,
  ThemeFeedbackAction.commonPicker,
  ThemeFeedbackAction.commonRadio,
  ThemeFeedbackAction.commonSubmit,
  ThemeFeedbackAction.commonSwitch,
  ThemeFeedbackAction.commonTap,
  ThemeFeedbackAction.deviceCopyHwid,
  ThemeFeedbackAction.deviceHeadersExpand,
  ThemeFeedbackAction.deviceImportHwid,
  ThemeFeedbackAction.deviceRegenerateHwid,
  ThemeFeedbackAction.homeCancel,
  ThemeFeedbackAction.homeConnect,
  ThemeFeedbackAction.homeConnectionTools,
  ThemeFeedbackAction.homeDisconnect,
  ThemeFeedbackAction.homePingTest,
  ThemeFeedbackAction.homeRoutePicker,
  ThemeFeedbackAction.homeRoutingMode,
  ThemeFeedbackAction.homeSelectRoute,
  ThemeFeedbackAction.homeStop,
  ThemeFeedbackAction.homeTrafficDetails,
  ThemeFeedbackAction.navHome,
  ThemeFeedbackAction.navServers,
  ThemeFeedbackAction.navSettings,
  ThemeFeedbackAction.navRoutes,
  ThemeFeedbackAction.nodeAutoSelect,
  ThemeFeedbackAction.nodeDetail,
  ThemeFeedbackAction.nodeMenu,
  ThemeFeedbackAction.nodePing,
  ThemeFeedbackAction.nodePingAll,
  ThemeFeedbackAction.nodeSelect,
  ThemeFeedbackAction.overlaysDialogCancel,
  ThemeFeedbackAction.overlaysMenuSelect,
  ThemeFeedbackAction.overlaysSheetDismiss,
  ThemeFeedbackAction.overlaysSheetOpen,
  ThemeFeedbackAction.overlaysSheetTab,
  ThemeFeedbackAction.serversFilter,
  ThemeFeedbackAction.serversNodesTab,
  ThemeFeedbackAction.serversSearch,
  ThemeFeedbackAction.serversSourcesTab,
  ThemeFeedbackAction.settingsAccent,
  ThemeFeedbackAction.settingsAdapters,
  ThemeFeedbackAction.settingsAdvanced,
  ThemeFeedbackAction.settingsAppearance,
  ThemeFeedbackAction.settingsAppearanceMode,
  ThemeFeedbackAction.settingsConnection,
  ThemeFeedbackAction.settingsDevice,
  ThemeFeedbackAction.settingsDiagnostics,
  ThemeFeedbackAction.settingsDynamicColor,
  ThemeFeedbackAction.settingsRouting,
  ThemeFeedbackAction.settingsStudio,
  ThemeFeedbackAction.settingsUpdateChannel,
  ThemeFeedbackAction.sourceAdd,
  ThemeFeedbackAction.sourceDetail,
  ThemeFeedbackAction.sourceEdit,
  ThemeFeedbackAction.sourceImportClipboard,
  ThemeFeedbackAction.sourceImportLink,
  ThemeFeedbackAction.sourceImportQr,
  ThemeFeedbackAction.sourceMenu,
  ThemeFeedbackAction.sourceRefreshAll,
  ThemeFeedbackAction.sourceRefreshOne,
  ThemeFeedbackAction.sourceReorder,
  ThemeFeedbackAction.sourceToggle,
  ThemeFeedbackAction.studioApply,
  ThemeFeedbackAction.studioBrowseCommunity,
  ThemeFeedbackAction.studioCompare,
  ThemeFeedbackAction.studioCreate,
  ThemeFeedbackAction.studioEditField,
  ThemeFeedbackAction.studioExport,
  ThemeFeedbackAction.studioImport,
  ThemeFeedbackAction.studioPreview,
  ThemeFeedbackAction.studioRedo,
  ThemeFeedbackAction.studioReset,
  ThemeFeedbackAction.studioSave,
  ThemeFeedbackAction.studioSelectComponent,
  ThemeFeedbackAction.studioSelectTheme,
  ThemeFeedbackAction.studioUndo,
};
StudioFeedbackCoverage studioFeedbackCoverage(ThemeFeedbackAction action) {
  if (studioFeedbackBoundActions.contains(action)) {
    return StudioFeedbackCoverage.bound;
  }
  // Only surface roles actually installed in the app are fallback actions.
  // Navigation has three explicit action IDs, so its group defaults still
  // inherit but its reserved generic action is not independently emitted.
  // The common fallback also covers an explicit stop-check action.
  if (const {
    ThemeFeedbackAction.homeGeneric,
    ThemeFeedbackAction.serversGeneric,
    ThemeFeedbackAction.settingsGeneric,
    ThemeFeedbackAction.studioGeneric,
    ThemeFeedbackAction.overlaysGeneric,
    ThemeFeedbackAction.commonGeneric,
  }.contains(action)) {
    return StudioFeedbackCoverage.categoryFallback;
  }
  return StudioFeedbackCoverage.previewOnly;
}

Set<ThemeFeedbackAction> get studioFeedbackPreviewOnlyActions =>
    Set.unmodifiable(
      ThemeFeedbackAction.values.where(
        (action) =>
            studioFeedbackCoverage(action) ==
            StudioFeedbackCoverage.previewOnly,
      ),
    );
