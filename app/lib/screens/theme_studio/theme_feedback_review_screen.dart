import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'theme_feedback_labels.dart';
import 'theme_feedback_editor_rules.dart';
import 'theme_studio_controls.dart';
import 'theme_feedback_workbench.dart';
import 'theme_studio_services.dart';
import 'theme_studio_quiet.dart';

/// Local, post-Apply review. It can only act on the adapter's immutable
/// current saved revision, never on a portable file or the editor's draft.
class ThemeFeedbackReviewScreen extends StatefulWidget {
  const ThemeFeedbackReviewScreen({
    super.key,
    required this.actions,
    required this.session,
  });
  final StudioFeedbackActions actions;
  final StudioSession session;

  @override
  State<ThemeFeedbackReviewScreen> createState() =>
      _ThemeFeedbackReviewScreenState();
}

class _ThemeFeedbackReviewScreenState extends State<ThemeFeedbackReviewScreen> {
  late StudioSession _session = widget.session;
  StudioFeedbackLocalStatus? _local;
  StudioFeedbackReview? _review;
  bool _busy = true;
  bool _stale = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final review = await widget.actions.reviewActive(_session);
      final local = review?.local ?? await widget.actions.loadLocalStatus();
      if (!mounted) return;
      setState(() {
        _review = review;
        _local = local;
      });
    } catch (_) {
      if (mounted) setState(() => _stale = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change(Future<StudioSession> Function() action) async {
    if (_busy || _stale) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final next = await action();
      _session = next;
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _notice = getLocalText.s(
            'Could not confirm changes. Reopen Theme Studio to check.',
          );
          _stale = true;
        });
      }
    }
  }

  void _back() {
    if (!_busy && mounted) Navigator.pop(context, _stale ? null : _session);
  }

  String _soundDetail(ThemeFeedbackSound? value, ThemeFeedback feedback) {
    final parts = <String>[studioSoundLabel(value)];
    final volume = value?.volumePermille;
    if (volume != null) parts.add(studioPercent(volume));
    final hash = value?.sha256;
    final clip = hash == null ? null : feedback.clips[hash];
    if (clip != null) {
      final number = feedback.clips.keys.toList().indexOf(hash!) + 1;
      parts.add(getLocalText.s(r'Clip %d', number));
      parts.add(
        getLocalText.s(
          r'%d ms · WAV',
          clip.sampleCount * 1000 ~/ ThemeFeedbackClip.sampleRate,
        ),
      );
    }
    return parts.join(' · ');
  }

  String _hapticDetail(ThemeFeedbackHaptic? value) {
    final parts = <String>[studioHapticLabel(value)];
    if (value?.mode == ThemeFeedbackHapticMode.pattern) {
      parts.add(
        getLocalText.s(
          r'Total: %d / 180 ms',
          studioPatternDuration(value!.pulses),
        ),
      );
      parts.addAll([
        for (final (index, pulse) in value.pulses.indexed)
          '${getLocalText.s(r'Pulse %d', index + 1)}: '
              '${getLocalText.s(r'%d ms', pulse.durationMs)}, '
              '${studioPercent(pulse.amplitudePermille)}',
      ]);
    }
    return parts.join(' · ');
  }

  Widget _cue(
    BuildContext context,
    String title,
    ThemeFeedbackCue value,
    ThemeFeedback feedback,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            Text(
              '${getLocalText.s('Sound')}: ${_soundDetail(value.sound, feedback)}',
            ),
            Text(
              '${getLocalText.s('Vibration')}: ${_hapticDetail(value.haptic)}',
            ),
          ],
        ),
      ),
    ),
  );

  Widget _summary(BuildContext context, StudioFeedbackReview review) {
    final feedback = review.profile.feedback;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          review.profile.name,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(
            review.local.approved
                ? getLocalText.s('Theme feedback enabled')
                : getLocalText.s('Theme feedback not enabled'),
            key: const ValueKey('feedback-approval-status'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          review.local.approved
              ? getLocalText.s(
                  'This active theme is approved for local sound and vibration. You can turn its feedback off at any time.',
                )
              : getLocalText.s(
                  'The appearance is already applied. Sounds and vibration stay unapproved until you explicitly enable this theme’s feedback.',
                ),
        ),
        const SizedBox(height: 8),
        Text(getLocalText.s(r'Included WAV clips: %d', feedback.clips.length)),
        Text(
          getLocalText.s(
            r'Edited scopes: %d',
            feedback.actions.length +
                feedback.groups.length +
                (feedback.defaults.isEmpty ? 0 : 1),
          ),
        ),
        Text(
          getLocalText.s(
            'Review the individual feedback settings below. You can turn approval off at any time.',
          ),
        ),
        const SizedBox(height: 12),
        if (review.local.approved)
          FilledButton.tonalIcon(
            key: const ValueKey('feedback-disable'),
            onPressed: _busy || _stale
                ? null
                : () => _change(() => widget.actions.disableFeedback(_session)),
            icon: const Icon(Icons.volume_off_outlined),
            label: Text(getLocalText.s('Disable theme feedback')),
          )
        else
          FilledButton.icon(
            key: const ValueKey('feedback-enable'),
            onPressed: _busy || _stale || feedback.isEmpty
                ? null
                : () => _change(() => widget.actions.enableFeedback(review)),
            icon: const Icon(Icons.check_rounded),
            label: Text(getLocalText.s('Enable theme feedback')),
          ),
      ],
    );
  }

  Widget _details(BuildContext context, StudioFeedbackReview review) {
    final feedback = review.profile.feedback;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (feedback.defaults.isEmpty == false)
          _cue(
            context,
            getLocalText.s('Theme defaults'),
            feedback.defaults,
            feedback,
          ),
        for (final entry in feedback.groups.entries)
          _cue(
            context,
            studioFeedbackGroupLabel(entry.key),
            entry.value,
            feedback,
          ),
        for (final entry in feedback.actions.entries)
          _cue(
            context,
            studioFeedbackActionLabel(entry.key),
            entry.value,
            feedback,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => StudioQuiet(
    child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        key: const ValueKey('studio-feedback-review'),
        appBar: ExpressiveTopBar(
          title: Text(getLocalText.s('Sound and vibration')),
          leading: ExpressiveIconButton(
            icon: const BackButtonIcon(),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: _busy ? null : _back,
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListView(
                padding: const EdgeInsets.all(
                  16,
                ), // bottom-inset: handled — body SafeArea consumes the navigation inset.
                children: [
                  if (_stale)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _notice ??
                            getLocalText.s(
                              'Workspace changed. Reopen Theme Studio.',
                            ),
                      ),
                    ),
                  if (_review case final review?) ...[
                    _summary(context, review),
                    const SizedBox(height: 20),
                  ],
                  if (_local case final local?) ...[
                    Text(
                      getLocalText.s('For all themes on this device'),
                      key: const ValueKey('feedback-device-controls'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Card(
                      child: Column(
                        children: [
                          SwitchListTile(
                            key: const ValueKey('feedback-master-sound'),
                            title: Text(getLocalText.s('Allow theme sounds')),
                            value: local.soundEnabled,
                            onChanged: _busy || _stale
                                ? null
                                : (v) => _change(
                                    () => widget.actions.setFeedbackMasters(
                                      _session,
                                      soundEnabled: v,
                                    ),
                                  ),
                          ),
                          SwitchListTile(
                            key: const ValueKey('feedback-master-haptic'),
                            title: Text(
                              getLocalText.s('Allow theme vibration'),
                            ),
                            value: local.hapticEnabled,
                            onChanged: _busy || _stale
                                ? null
                                : (v) => _change(
                                    () => widget.actions.setFeedbackMasters(
                                      _session,
                                      hapticEnabled: v,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      getLocalText.s(
                        'Local controls apply only on this device. System volume, silent mode, Do Not Disturb and hardware limits always take priority.',
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_review case final review?)
                    _details(context, review)
                  else if (!_busy && !_stale)
                    Text(
                      getLocalText.s('No theme feedback awaiting approval.'),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    key: const ValueKey('feedback-review-done'),
                    onPressed: _busy ? null : _back,
                    child: Text(getLocalText.s('Done')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
