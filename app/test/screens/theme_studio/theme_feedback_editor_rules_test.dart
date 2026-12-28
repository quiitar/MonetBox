import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/screens/theme_studio/theme_feedback_editor_rules.dart';
import 'package:lxbox/screens/theme_studio/theme_feedback_labels.dart';

void main() {
  test('presets only modify defaults and axes keep independent sources', () {
    final original = ThemeFeedback.empty
        .withGroup(
          ThemeFeedbackGroup.home,
          const ThemeFeedbackCue(sound: ThemeFeedbackSound.off()),
        )
        .withAction(
          ThemeFeedbackAction.homeConnect,
          const ThemeFeedbackCue(
            haptic: ThemeFeedbackHaptic.preset(
              ThemeFeedbackHapticPreset.heavyImpact,
            ),
          ),
        );
    final silent = studioFeedbackApplyPreset(
      original,
      StudioFeedbackPreset.silent,
    );
    expect(silent.groups, original.groups);
    expect(silent.actions, original.actions);
    final target = const StudioFeedbackTarget.action(
      ThemeFeedbackAction.homeConnect,
    );
    final resolved = studioFeedbackResolve(silent, target);
    expect(resolved.cue.sound, const ThemeFeedbackSound.off());
    expect(resolved.soundOrigin, StudioFeedbackOrigin.category);
    expect(resolved.cue.haptic?.preset, ThemeFeedbackHapticPreset.heavyImpact);
    expect(resolved.hapticOrigin, StudioFeedbackOrigin.action);
    final next = studioFeedbackSetCue(
      silent,
      target,
      studioFeedbackCueAt(silent, target).withHaptic(null),
    );
    expect(next.actions, isEmpty);
    expect(
      studioFeedbackResolve(next, target).hapticOrigin,
      StudioFeedbackOrigin.defaults,
    );
    final standard = studioFeedbackApplyPreset(
      next,
      StudioFeedbackPreset.standard,
    );
    expect(standard.defaults.isEmpty, isTrue);
    expect(standard.groups, original.groups);
  });

  test(
    'inherited framework audition uses the actual Material owner stock cue',
    () {
      final resolved = studioFeedbackResolve(
        ThemeFeedback.empty,
        const StudioFeedbackTarget.action(ThemeFeedbackAction.sourceRefreshAll),
      );
      expect(resolved.cue, ThemeFeedbackStockCues.materialTap);
      expect(resolved.soundOrigin, StudioFeedbackOrigin.system);
      expect(resolved.hapticOrigin, StudioFeedbackOrigin.system);
    },
  );

  test('bounded pattern safely adds, adjusts and removes pulses', () {
    final pattern = studioDefaultPattern();
    final twice = studioPatternAdd(pattern.pulses);
    expect(twice.length, 2);
    expect(twice.first.gapAfterMs, greaterThan(0));
    final thrice = studioPatternAdd(twice);
    expect(thrice.length, 3);
    expect(studioPatternAdd(thrice), thrice);
    final changed = studioPatternEdit(
      thrice,
      0,
      durationMs: 180,
      amplitudePermille: 1400,
    );
    expect(ThemeFeedbackHaptic.pattern(changed).pulses, changed);
    expect(changed.first.amplitudePermille, 1000);
    final removed = studioPatternRemove(changed, 2);
    expect(removed.last.gapAfterMs, 0);
    expect(studioPatternRemove([removed.last], 0), [removed.last]);
  });

  test(
    'coverage distinguishes accepted bindings, category fallback and preview-only actions',
    () {
      expect(
        studioFeedbackCoverage(ThemeFeedbackAction.studioSave),
        StudioFeedbackCoverage.bound,
      );
      expect(
        studioFeedbackCoverage(ThemeFeedbackAction.homeGeneric),
        StudioFeedbackCoverage.categoryFallback,
      );
      expect(
        studioFeedbackCoverage(ThemeFeedbackAction.homeConnected),
        StudioFeedbackCoverage.previewOnly,
      );
      expect(
        studioFeedbackCoverage(ThemeFeedbackAction.homeDisconnected),
        StudioFeedbackCoverage.previewOnly,
      );
      // A type in the portable registry is not a promise of a live hook.
      // These four intentionally remain audition-only on this source version.
      expect(studioFeedbackBoundActions, hasLength(85));
      expect(studioFeedbackCoverage(ThemeFeedbackAction.navRoutes), StudioFeedbackCoverage.bound);
      expect(studioFeedbackPreviewOnlyActions, {
        ThemeFeedbackAction.homeConnected,
        ThemeFeedbackAction.homeDisconnected,
        ThemeFeedbackAction.navGeneric,
        ThemeFeedbackAction.commonSlider,
      });
      expect(
        studioFeedbackCoverage(ThemeFeedbackAction.commonGeneric),
        StudioFeedbackCoverage.categoryFallback,
      );
      expect(
        studioFeedbackCoverage(ThemeFeedbackAction.overlaysGeneric),
        StudioFeedbackCoverage.categoryFallback,
      );
    },
  );

  test('canonical searchable registry covers every stable action', () {
    expect(ThemeFeedbackAction.values.length, 95);
    final titles = <String>{};
    for (final action in ThemeFeedbackAction.values) {
      final label = studioFeedbackActionLabel(action);
      expect(label, isNot(action.wireName));
      expect(label, isNotEmpty);
      expect(titles.add('${action.group.name}:$label'), isTrue);
    }
    expect(
      studioFeedbackSearch('connect', ThemeFeedbackGroup.home),
      contains(ThemeFeedbackAction.homeConnect),
    );
    expect(
      studioFeedbackSearch('refresh', ThemeFeedbackGroup.servers),
      contains(ThemeFeedbackAction.sourceRefreshAll),
    );
    expect(studioFeedbackSearch('none foo bar', null), isEmpty);
  });
}
