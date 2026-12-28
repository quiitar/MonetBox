import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../../widgets/safe_bottom.dart';
import 'theme_feedback_editor_rules.dart';
import 'theme_feedback_labels.dart';
import 'theme_studio_controls.dart';
import 'theme_studio_documents.dart';
import 'theme_studio_services.dart';
import 'theme_studio_quiet.dart';
import 'theme_studio_feedback_binding.dart';

String studioFeedbackPresetLabel(StudioFeedbackPreset value) => switch (value) {
  StudioFeedbackPreset.standard => getLocalText.s('Standard'),
  StudioFeedbackPreset.subtle => getLocalText.s('Gentle'),
  StudioFeedbackPreset.silent => getLocalText.s('Silent defaults'),
};
String studioFeedbackOriginLabel(StudioFeedbackOrigin value) => switch (value) {
  StudioFeedbackOrigin.system => getLocalText.s('App and device defaults'),
  StudioFeedbackOrigin.defaults => getLocalText.s('Theme defaults'),
  StudioFeedbackOrigin.category => getLocalText.s('Category defaults'),
  StudioFeedbackOrigin.action => getLocalText.s('This action'),
};
String studioEarconLabel(ThemeFeedbackEarcon value) => switch (value) {
  ThemeFeedbackEarcon.tick => getLocalText.s('Tick'),
  ThemeFeedbackEarcon.pop => getLocalText.s('Pop'),
  ThemeFeedbackEarcon.confirm => getLocalText.s('Confirmation tone'),
  ThemeFeedbackEarcon.soft => getLocalText.s('Soft tone'),
};
String studioHapticPresetLabel(ThemeFeedbackHapticPreset value) =>
    switch (value) {
      ThemeFeedbackHapticPreset.selection => getLocalText.s('Selection click'),
      ThemeFeedbackHapticPreset.lightImpact => getLocalText.s('Light impact'),
      ThemeFeedbackHapticPreset.mediumImpact => getLocalText.s('Medium impact'),
      ThemeFeedbackHapticPreset.heavyImpact => getLocalText.s('Heavy impact'),
    };
String studioSoundLabel(ThemeFeedbackSound? value) => switch (value?.mode) {
  null => getLocalText.s('Inherit'),
  ThemeFeedbackSoundMode.off => getLocalText.s('Off'),
  ThemeFeedbackSoundMode.system => getLocalText.s('System'),
  ThemeFeedbackSoundMode.builtIn => studioEarconLabel(value!.earcon!),
  ThemeFeedbackSoundMode.clip => getLocalText.s('Local WAV'),
};
String studioHapticLabel(ThemeFeedbackHaptic? value) => switch (value?.mode) {
  null => getLocalText.s('Inherit'),
  ThemeFeedbackHapticMode.off => getLocalText.s('Off'),
  ThemeFeedbackHapticMode.system => getLocalText.s('System'),
  ThemeFeedbackHapticMode.preset => studioHapticPresetLabel(value!.preset!),
  ThemeFeedbackHapticMode.pattern => getLocalText.s('Custom pulse pattern'),
};
String studioFeedbackChannelLabel(
  StudioFeedbackChannel value,
) => switch (value) {
  StudioFeedbackChannel.notRequested => getLocalText.s('Not requested'),
  StudioFeedbackChannel.off => getLocalText.s('Off'),
  StudioFeedbackChannel.played => getLocalText.s('Cue sent'),
  StudioFeedbackChannel.blocked => getLocalText.s('Limited by device settings'),
  StudioFeedbackChannel.unsupported => getLocalText.s(
    'Not supported on this device',
  ),
  StudioFeedbackChannel.unready => getLocalText.s('Not ready yet. Try again.'),
  StudioFeedbackChannel.busy => getLocalText.s('Busy. Try again.'),
  StudioFeedbackChannel.failed => getLocalText.s('Could not play this cue'),
};

/// The only surface which requests output for an unapproved draft. Neither
/// route creation, ordinary taps, value edits, comparisons nor imported clips
/// contact the audition method. The parent owns unsaved profile persistence.
class ThemeFeedbackWorkbench extends StatefulWidget {
  const ThemeFeedbackWorkbench({
    super.key,
    required this.initial,
    required this.actions,
    this.onEditByPreview,
  });
  final ThemeFeedback initial;
  final StudioFeedbackActions actions;
  final Future<ThemeFeedbackAction?> Function(ThemeFeedback feedback)?
  onEditByPreview;

  @override
  State<ThemeFeedbackWorkbench> createState() => _ThemeFeedbackWorkbenchState();
}

class _ThemeFeedbackWorkbenchState extends State<ThemeFeedbackWorkbench> {
  late ThemeFeedback _draft = widget.initial;
  final _undo = <ThemeFeedback>[];
  final _redo = <ThemeFeedback>[];
  final _token = Object();
  final _search = TextEditingController();
  final _actionScroll = ScrollController();
  StudioFeedbackTarget? _target;
  bool _wide = false;
  StudioFeedbackTarget? get _visibleTarget =>
      _target ?? (_wide ? const StudioFeedbackTarget.defaults() : null);
  ThemeFeedbackGroup? _group;
  bool _showPresets = false;
  bool _showDevice = false;
  StudioFeedbackLocalStatus? _local;
  StudioFeedbackAuditionResult? _result;
  bool _combinedReceipt = false;
  String? _notice;
  bool _busy = false;
  bool _closed = false;
  // UI receipt tickets and the actual preview-bank lifetime are separate.
  // Repeated Play requests on identical data must not evict loaded audio.
  int _epoch = 0;
  int _auditionScope = 0;
  int _auditionsInFlight = 0;
  bool _auditionMayBePlaying = false;
  bool _dragging = false;
  bool _dragRecorded = false;

  @override
  void initState() {
    super.initState();
    widget.actions.beginPreview(_token);
    widget.actions.preparePreview(_token, _draft);
    unawaited(_readLocal());
  }

  Future<void> _readLocal() async {
    try {
      final result = await widget.actions.loadLocalStatus();
      if (mounted) setState(() => _local = result);
    } catch (_) {
      // Device status is unknown; never claim availability.
    }
  }

  @override
  void dispose() {
    _closePreview();
    _search.dispose();
    _actionScroll.dispose();
    super.dispose();
  }

  void _closePreview() {
    if (_closed) return;
    _closed = true;
    widget.actions.endPreview(_token);
  }

  void _clearReceipt() {
    _epoch++;
    _result = null;
  }

  void _quiet({bool invalidateBank = false}) {
    _clearReceipt();
    _auditionScope++;
    if (invalidateBank || _auditionMayBePlaying || _auditionsInFlight > 0) {
      widget.actions.cancelPreview(_token);
    }
    _auditionsInFlight = 0;
    _auditionMayBePlaying = false;
  }

  // A played receipt does not mean a finite sound or pulse has ended. A
  // failed/unknown native reply can also have arrived after starting output.
  // Definite rejections (busy, blocked, unready, unsupported) do not arm an
  // idle bank; nor can they erase earlier accepted output in the same scope.
  bool _possiblyPlayed(StudioFeedbackChannel axis) =>
      axis == StudioFeedbackChannel.played ||
      axis == StudioFeedbackChannel.failed;

  void _change(ThemeFeedback value) {
    if (_busy || value == _draft) return;
    setState(() {
      _quiet();
      if (!_dragging || !_dragRecorded) {
        _undo.add(_draft);
        if (_undo.length > 32) _undo.removeAt(0);
        _dragRecorded = _dragging;
      }
      _redo.clear();
      _draft = value;
      _notice = null;
    });
    if (!_dragging) widget.actions.preparePreview(_token, _draft);
  }

  void _history(bool redo) {
    final from = redo ? _redo : _undo;
    final to = redo ? _undo : _redo;
    if (_busy || from.isEmpty) return;
    setState(() {
      _quiet();
      to.add(_draft);
      _draft = from.removeLast();
      _notice = null;
    });
    widget.actions.preparePreview(_token, _draft);
  }

  void _inspect(StudioFeedbackTarget? target) {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _quiet();
      _notice = null;
      _target = target;
    });
    widget.actions.preparePreview(_token, _draft);
  }

  void _done() {
    if (_busy || !mounted) return;
    _closePreview();
    Navigator.of(context).pop(_draft);
  }

  void _back() => _target == null ? _done() : _inspect(null);
  void _setCue(ThemeFeedbackCue cue) {
    final target = _visibleTarget;
    if (target != null) _change(studioFeedbackSetCue(_draft, target, cue));
  }

  Future<void> _previewSelect() async {
    final select = widget.onEditByPreview;
    if (_busy || select == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _quiet();
    widget.actions.endPreview(_token);
    final target = await select(_draft);
    if (!mounted) return;
    widget.actions.beginPreview(_token);
    widget.actions.preparePreview(_token, _draft);
    if (target != null) _inspect(StudioFeedbackTarget.action(target));
  }

  Future<void> _pickClip() async {
    if (_busy) return;
    setState(() {
      _quiet();
      _busy = true;
      _notice = null;
    });
    ThemeFeedback? next;
    try {
      final clip = await widget.actions.pickSound();
      if (clip != null) next = _draft.withClip(clip);
    } on StudioDocumentException catch (error) {
      if (mounted) setState(() => _notice = studioDocumentMessage(error));
    } on ThemeProfileFormatException {
      if (mounted) {
        setState(() => _notice = getLocalText.s('Theme audio limit reached.'));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = getLocalText.s('Could not prepare this sound.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Import adds a bounded asset but never chooses or plays it.
    if (next != null && mounted) {
      _change(next);
      setState(
        () =>
            _notice = getLocalText.s('Clip added. Select it below to use it.'),
      );
    }
  }

  Future<void> _audition({required bool sound, required bool haptic}) async {
    final target = _visibleTarget;
    if (_busy || target == null || _closed) return;
    final resolved = studioFeedbackResolve(_draft, target).cue;
    final soundOff =
        sound &&
        (resolved.sound?.mode == ThemeFeedbackSoundMode.off ||
            resolved.sound?.volumePermille == 0);
    final hapticOff =
        haptic && resolved.haptic?.mode == ThemeFeedbackHapticMode.off;
    final cue = ThemeFeedbackCue(
      sound: sound && !soundOff ? resolved.sound : null,
      haptic: haptic && !hapticOff ? resolved.haptic : null,
    );
    if (cue.isEmpty) {
      setState(() {
        _clearReceipt();
        _combinedReceipt = sound && haptic;
        _notice = null;
        _result = StudioFeedbackAuditionResult(
          sound: soundOff
              ? StudioFeedbackChannel.off
              : StudioFeedbackChannel.notRequested,
          haptic: hapticOff
              ? StudioFeedbackChannel.off
              : StudioFeedbackChannel.notRequested,
        );
      });
      return;
    }
    setState(() {
      _clearReceipt();
      _combinedReceipt = sound && haptic;
      _notice = null;
    });
    final ticket = _epoch;
    final scope = _auditionScope;
    _auditionsInFlight++;
    try {
      // Let the trusted dispatcher/native driver enforce the cooldown and
      // readiness gates. No stop, preload reset or delayed retry on a new tap.
      final result = await widget.actions.audition(_token, cue, _draft);
      if (!mounted || _closed || scope != _auditionScope) return;
      _auditionMayBePlaying =
          _auditionMayBePlaying ||
          _possiblyPlayed(result.sound) ||
          _possiblyPlayed(result.haptic);
      // An earlier native acceptance still informs cancellation safety, but
      // cannot replace the receipt shown for a newer explicit request.
      if (ticket == _epoch) {
        setState(
          () => _result = StudioFeedbackAuditionResult(
            sound: soundOff ? StudioFeedbackChannel.off : result.sound,
            haptic: hapticOff ? StudioFeedbackChannel.off : result.haptic,
          ),
        );
      }
    } catch (_) {
      if (mounted && !_closed && scope == _auditionScope) {
        _auditionMayBePlaying = true;
        if (ticket == _epoch) {
          setState(() => _notice = getLocalText.s('Could not play this cue'));
        }
      }
    } finally {
      if (scope == _auditionScope) _auditionsInFlight--;
    }
  }

  Future<void> _resetAll() async {
    // The modal changes the active route even if nothing is currently playing.
    // Drop the adapter's cached preparation so Cancel can warm the visible
    // workbench again, without waiting for a later explicit Play retry.
    setState(() => _quiet(invalidateBank: true));
    final approved = await showDialog<bool>(
      context: context,
      // The dialog is a separate navigator route, outside the workbench's
      // inherited quiet subtree. Preserve its draft-only interaction policy.
      builder: (ctx) => StudioQuiet(
        child: AlertDialog(
          title: Text(getLocalText.s('Reset feedback?')),
          content: Text(
            getLocalText.s(
              'Remove all feedback overrides and imported sounds from this draft. Device settings will not change.',
            ),
          ),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(getLocalText.s('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(getLocalText.s('Reset')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || _closed) return;
    if (approved == true) {
      _change(ThemeFeedback.empty);
    } else {
      widget.actions.preparePreview(_token, _draft);
    }
  }

  void _startDrag(int _) {
    setState(_quiet);
    _dragging = true;
    _dragRecorded = false;
  }

  void _endDrag(int _) {
    _dragging = false;
    _dragRecorded = false;
    widget.actions.preparePreview(_token, _draft);
  }

  Widget _section(BuildContext context, String title, List<Widget> children) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          borderRadius: BorderRadius.circular(24),
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                ...children,
              ],
            ),
          ),
        ),
      );
  Widget _choice<T>(
    String prefix,
    T choice,
    T selected,
    String caption,
    String name,
    ValueChanged<T> change,
  ) => StudioChoicePill(
    key: ValueKey('feedback-$prefix-$name'),
    selected: choice == selected,
    label: Text(caption),
    onTap: _busy || choice == selected ? null : () => change(choice),
  );

  void _refreshActions() {
    if (_actionScroll.hasClients) _actionScroll.jumpTo(0);
    setState(() {});
  }

  void _selectGroup(ThemeFeedbackGroup? group) {
    // When browsing chips, keep their position and nearby category defaults.
    // A cross-category search, in contrast, starts a new result list.
    if (_search.text.trim().isNotEmpty) {
      _group = group;
      _refreshActions();
    } else {
      setState(() => _group = group);
    }
  }

  Widget _searchField() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: TextField(
      key: const ValueKey('feedback-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: getLocalText.s('Find an action'),
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                key: const ValueKey('feedback-clear-search'),
                tooltip: getLocalText.s('Clear'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  _refreshActions();
                },
              ),
      ),
      onChanged: (_) => _refreshActions(),
    ),
  );

  Widget _status(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_local case final local?)
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              '${getLocalText.s('Sound')}: ${local.soundEnabled ? getLocalText.s('On') : getLocalText.s('Off')}',
            ),
            Text(
              '${getLocalText.s('Vibration')}: ${local.hapticEnabled ? getLocalText.s('On') : getLocalText.s('Off')}',
            ),
          ],
        )
      else
        Text(getLocalText.s('Device status unavailable')),
      const SizedBox(height: 8),
      Text(
        getLocalText.s(
          'These are local settings. System silence, Do Not Disturb and hardware limits always take priority.',
        ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );

  Widget _disclosure({
    required String keyName,
    required String title,
    required bool expanded,
    required VoidCallback onTap,
    required Widget child,
  }) => Semantics(
    expanded: expanded,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          key: ValueKey(keyName),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          title: Text(title),
          trailing: Icon(
            expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
          ),
          onTap: onTap,
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: child,
          ),
      ],
    ),
  );

  Widget _overview(BuildContext context, int resultCount) {
    final overrides = _draft.actions.length + _draft.groups.length;
    final edited = overrides + (_draft.defaults.isEmpty ? 0 : 1);
    final searching = _search.text.trim().isNotEmpty;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!searching) ...[
          if (widget.onEditByPreview != null)
            FilledButton.tonalIcon(
              key: const ValueKey('feedback-edit-by-preview'),
              onPressed: _previewSelect,
              icon: const Icon(Icons.touch_app_outlined),
              label: Text(getLocalText.s('Edit by preview')),
            ),
          OutlinedButton.icon(
            key: const ValueKey('feedback-defaults'),
            icon: const Icon(Icons.tune_rounded),
            label: Text(getLocalText.s('Edit default feedback')),
            onPressed: () => _inspect(const StudioFeedbackTarget.defaults()),
          ),
          const SizedBox(height: 8),
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _disclosure(
                  keyName: 'feedback-presets-expand',
                  title: getLocalText.s('Feedback presets'),
                  expanded: _showPresets,
                  onTap: () => setState(() => _showPresets = !_showPresets),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        getLocalText.s(
                          'Choose a starting point. Existing category and action edits stay intact.',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final preset in StudioFeedbackPreset.values)
                            StudioChoicePill(
                              key: ValueKey('feedback-preset-${preset.name}'),
                              selected:
                                  _draft.defaults ==
                                  studioFeedbackPresetCue(preset),
                              label: Text(studioFeedbackPresetLabel(preset)),
                              onTap:
                                  _draft.defaults ==
                                      studioFeedbackPresetCue(preset)
                                  ? null
                                  : () => _change(
                                      studioFeedbackApplyPreset(_draft, preset),
                                    ),
                            ),
                        ],
                      ),
                      if (overrides > 0)
                        Text(
                          getLocalText.s(
                            r'%d existing overrides are kept.',
                            overrides,
                          ),
                        ),
                      TextButton(
                        onPressed: _draft.isEmpty ? null : _resetAll,
                        child: Text(getLocalText.s('Reset all feedback')),
                      ),
                    ],
                  ),
                ),
                _disclosure(
                  keyName: 'feedback-device-expand',
                  title: getLocalText.s('Device feedback'),
                  expanded: _showDevice,
                  onTap: () => setState(() => _showDevice = !_showDevice),
                  child: _status(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(getLocalText.s('Customize actions'), style: text.titleLarge),
          Text(
            getLocalText.s(r'Edited scopes: %d', edited),
            style: text.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _choice<ThemeFeedbackGroup?>(
                'group',
                null,
                _group,
                getLocalText.s('All categories'),
                'all',
                _selectGroup,
              ),
              for (final group in ThemeFeedbackGroup.values)
                _choice<ThemeFeedbackGroup?>(
                  'group',
                  group,
                  _group,
                  studioFeedbackGroupLabel(group),
                  group.name,
                  _selectGroup,
                ),
            ],
          ),
          if (_group case final group?)
            OutlinedButton.icon(
              key: const ValueKey('feedback-category-defaults'),
              icon: const Icon(Icons.settings_suggest_outlined),
              label: Text(getLocalText.s('Edit category defaults')),
              onPressed: () => _inspect(StudioFeedbackTarget.category(group)),
            ),
          const SizedBox(height: 8),
        ] else ...[
          Text(
            _group == null
                ? getLocalText.s('All categories')
                : studioFeedbackGroupLabel(_group!),
            style: text.titleSmall,
          ),
          if (_group != null)
            TextButton(
              key: const ValueKey('feedback-search-all'),
              onPressed: () => _selectGroup(null),
              child: Text(getLocalText.s('Search all categories')),
            ),
        ],
        Text(
          getLocalText.s(r'%d actions found', resultCount),
          style: text.bodySmall,
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _actionRow(BuildContext context, ThemeFeedbackAction action) {
    final target = StudioFeedbackTarget.action(action);
    final cue = studioFeedbackCueAt(_draft, target);
    final effective = studioFeedbackResolve(_draft, target);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: ExpressivePressable(
        key: ValueKey('feedback-action-${action.name}'),
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        padding: const EdgeInsets.all(12),
        onTap: () => _inspect(target),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      studioFeedbackActionLabel(action),
                      style: text.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${getLocalText.s('Sound')}: ${studioSoundLabel(effective.cue.sound)}',
                      style: text.bodySmall,
                    ),
                    Text(
                      '${getLocalText.s('Vibration')}: ${studioHapticLabel(effective.cue.haptic)}',
                      style: text.bodySmall,
                    ),
                    if (studioFeedbackCoverage(action) ==
                        StudioFeedbackCoverage.previewOnly)
                      Text(
                        getLocalText.s('Preview only in this version'),
                        style: text.bodySmall,
                      ),
                    Text(
                      cue.isEmpty
                          ? getLocalText.s('Inherited')
                          : getLocalText.s('Edited'),
                      style: text.labelSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }

  Widget _effective(
    BuildContext context,
    String label,
    String value,
    StudioFeedbackOrigin origin,
  ) => Card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Text('$label: $value · ${studioFeedbackOriginLabel(origin)}'),
    ),
  );

  Widget _sound(
    BuildContext context,
    ThemeFeedbackCue own,
    StudioFeedbackResolution effective,
  ) {
    final mode = own.sound?.mode;
    final value = own.sound;
    return _section(context, getLocalText.s('Sound'), [
      _effective(
        context,
        getLocalText.s('Effective sound'),
        studioSoundLabel(effective.cue.sound),
        effective.soundOrigin,
      ),
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          _choice<ThemeFeedbackSoundMode?>(
            'sound',
            null,
            mode,
            getLocalText.s('Inherit'),
            'inherit',
            (_) => _setCue(own.withSound(null)),
          ),
          for (final option in ThemeFeedbackSoundMode.values)
            _choice<ThemeFeedbackSoundMode?>(
              'sound',
              option,
              mode,
              switch (option) {
                ThemeFeedbackSoundMode.off => getLocalText.s('Off'),
                ThemeFeedbackSoundMode.system => getLocalText.s('System'),
                ThemeFeedbackSoundMode.builtIn => getLocalText.s(
                  'Built-in tone',
                ),
                ThemeFeedbackSoundMode.clip => getLocalText.s('Local WAV'),
              },
              option.name,
              (_) {
                if (option == ThemeFeedbackSoundMode.clip &&
                    _draft.clips.isEmpty) {
                  unawaited(_pickClip());
                  return;
                }
                _setCue(
                  own.withSound(switch (option) {
                    ThemeFeedbackSoundMode.off =>
                      const ThemeFeedbackSound.off(),
                    ThemeFeedbackSoundMode.system =>
                      const ThemeFeedbackSound.system(),
                    ThemeFeedbackSoundMode.builtIn =>
                      ThemeFeedbackSound.builtIn(
                        value?.earcon ?? ThemeFeedbackEarcon.soft,
                        volumePermille: value?.volumePermille ?? 400,
                      ),
                    ThemeFeedbackSoundMode.clip => ThemeFeedbackSound.clip(
                      value?.sha256 ?? _draft.clips.keys.first,
                      volumePermille: value?.volumePermille ?? 400,
                    ),
                  }),
                );
              },
            ),
        ],
      ),
      if (mode == ThemeFeedbackSoundMode.builtIn)
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final earcon in ThemeFeedbackEarcon.values)
              _choice(
                'earcon',
                earcon,
                value!.earcon!,
                studioEarconLabel(earcon),
                earcon.name,
                (v) => _setCue(
                  own.withSound(
                    ThemeFeedbackSound.builtIn(
                      v,
                      volumePermille: value.volumePermille!,
                    ),
                  ),
                ),
              ),
          ],
        ),
      if (mode == ThemeFeedbackSoundMode.builtIn ||
          mode == ThemeFeedbackSoundMode.clip)
        StudioSlider(
          onDragStart: _startDrag,
          onDragEnd: _endDrag,
          label: getLocalText.s('Volume'),
          value: value!.volumePermille!,
          min: 0,
          max: 1000,
          display: studioPercent,
          controlKey: 'feedback-volume',
          onChanged: (v) => _setCue(
            own.withSound(
              mode == ThemeFeedbackSoundMode.builtIn
                  ? ThemeFeedbackSound.builtIn(value.earcon!, volumePermille: v)
                  : ThemeFeedbackSound.clip(value.sha256!, volumePermille: v),
            ),
          ),
        ),
      const SizedBox(height: 8),
      _axisAudition(sound: true),
      const SizedBox(height: 8),
      Text(
        getLocalText.s('Local audio clips'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      Text(
        getLocalText.s(
          'Short PCM WAV only, 20–500 ms. Importing never plays or selects a clip.',
        ),
      ),
      OutlinedButton.icon(
        key: const ValueKey('feedback-import-clip'),
        onPressed: _busy || _draft.clips.length >= ThemeFeedback.maxClips
            ? null
            : _pickClip,
        icon: const Icon(Icons.upload_file_outlined),
        label: Text(getLocalText.s('Import WAV')),
      ),
      for (final (index, clip) in _draft.clips.values.indexed)
        _clipRow(context, own, index, clip),
    ]);
  }

  Widget _clipRow(
    BuildContext context,
    ThemeFeedbackCue own,
    int index,
    ThemeFeedbackClip clip,
  ) {
    final referenced = studioFeedbackClipReferenced(_draft, clip.sha256);
    return Card(
      child: ListTile(
        dense: false,
        key: ValueKey('feedback-clip-$index'),
        title: Text(getLocalText.s(r'Clip %d', index + 1)),
        subtitle: Text(
          getLocalText.s(
            r'%d ms · WAV',
            clip.sampleCount * 1000 ~/ ThemeFeedbackClip.sampleRate,
          ),
        ),
        selected: own.sound?.sha256 == clip.sha256,
        onTap: _busy
            ? null
            : () => _setCue(
                own.withSound(
                  ThemeFeedbackSound.clip(
                    clip.sha256,
                    volumePermille: own.sound?.volumePermille ?? 400,
                  ),
                ),
              ),
        trailing: IconButton(
          tooltip: referenced
              ? getLocalText.s('Clear references before removing this clip')
              : getLocalText.s('Remove'),
          onPressed: _busy || referenced
              ? null
              : () => _change(_draft.withoutClip(clip.sha256)),
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ),
    );
  }

  Widget _haptic(
    BuildContext context,
    ThemeFeedbackCue own,
    StudioFeedbackResolution effective,
  ) {
    final mode = own.haptic?.mode;
    final value = own.haptic;
    return _section(context, getLocalText.s('Vibration'), [
      _effective(
        context,
        getLocalText.s('Effective vibration'),
        studioHapticLabel(effective.cue.haptic),
        effective.hapticOrigin,
      ),
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          _choice<ThemeFeedbackHapticMode?>(
            'haptic',
            null,
            mode,
            getLocalText.s('Inherit'),
            'inherit',
            (_) => _setCue(own.withHaptic(null)),
          ),
          for (final option in ThemeFeedbackHapticMode.values)
            _choice<ThemeFeedbackHapticMode?>(
              'haptic',
              option,
              mode,
              switch (option) {
                ThemeFeedbackHapticMode.off => getLocalText.s('Off'),
                ThemeFeedbackHapticMode.system => getLocalText.s('System'),
                ThemeFeedbackHapticMode.preset => getLocalText.s('Preset'),
                ThemeFeedbackHapticMode.pattern => getLocalText.s('Pattern'),
              },
              option.name,
              (_) => _setCue(
                own.withHaptic(switch (option) {
                  ThemeFeedbackHapticMode.off =>
                    const ThemeFeedbackHaptic.off(),
                  ThemeFeedbackHapticMode.system =>
                    const ThemeFeedbackHaptic.system(),
                  ThemeFeedbackHapticMode.preset => ThemeFeedbackHaptic.preset(
                    value?.preset ?? ThemeFeedbackHapticPreset.selection,
                  ),
                  ThemeFeedbackHapticMode.pattern => studioDefaultPattern(),
                }),
              ),
            ),
        ],
      ),
      if (mode == ThemeFeedbackHapticMode.preset)
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final preset in ThemeFeedbackHapticPreset.values)
              _choice(
                'haptic-preset',
                preset,
                value!.preset!,
                studioHapticPresetLabel(preset),
                preset.name,
                (v) => _setCue(own.withHaptic(ThemeFeedbackHaptic.preset(v))),
              ),
          ],
        ),
      if (mode == ThemeFeedbackHapticMode.pattern)
        _pattern(context, own, value!.pulses),
      const SizedBox(height: 8),
      _axisAudition(sound: false),
    ]);
  }

  Widget _pattern(
    BuildContext context,
    ThemeFeedbackCue own,
    List<ThemeFeedbackPulse> pulses,
  ) {
    void set(List<ThemeFeedbackPulse> next) =>
        _setCue(own.withHaptic(ThemeFeedbackHaptic.pattern(next)));
    final total = studioPatternDuration(pulses);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(getLocalText.s(r'Total: %d / 180 ms', total)),
        SizedBox(
          key: const ValueKey('feedback-waveform'),
          height: 32,
          child: Row(
            children: [
              for (final pulse in pulses) ...[
                Expanded(
                  flex: pulse.durationMs,
                  child: Container(
                    height: 24,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      color: Theme.of(context).colorScheme.primary.withValues(
                        alpha: .3 + .7 * pulse.amplitudePermille / 1000,
                      ),
                    ),
                  ),
                ),
                if (pulse.gapAfterMs > 0) Spacer(flex: pulse.gapAfterMs),
              ],
              if (total < 180) Spacer(flex: 180 - total),
            ],
          ),
        ),
        for (final (index, pulse) in pulses.indexed) ...[
          StudioControlTitle(
            getLocalText.s(r'Pulse %d', index + 1),
            onReset: pulses.length == 1
                ? null
                : () => set(studioPatternRemove(pulses, index)),
          ),
          StudioSlider(
            onDragStart: _startDrag,
            onDragEnd: _endDrag,
            label: getLocalText.s('Pulse duration'),
            value: pulse.durationMs,
            min: 1,
            max: pulse.durationMs + 180 - total,
            display: (v) => getLocalText.s(r'%d ms', v),
            controlKey: 'feedback-pulse-duration-$index',
            onChanged: (v) =>
                set(studioPatternEdit(pulses, index, durationMs: v)),
          ),
          StudioSlider(
            onDragStart: _startDrag,
            onDragEnd: _endDrag,
            label: getLocalText.s('Pulse intensity'),
            value: pulse.amplitudePermille,
            min: 1,
            max: 1000,
            display: studioPercent,
            controlKey: 'feedback-pulse-intensity-$index',
            onChanged: (v) =>
                set(studioPatternEdit(pulses, index, amplitudePermille: v)),
          ),
          if (index < pulses.length - 1)
            StudioSlider(
              onDragStart: _startDrag,
              onDragEnd: _endDrag,
              label: getLocalText.s('Gap after pulse'),
              value: pulse.gapAfterMs,
              min: 1,
              max: pulse.gapAfterMs + 180 - total,
              display: (v) => getLocalText.s(r'%d ms', v),
              controlKey: 'feedback-pulse-gap-$index',
              onChanged: (v) =>
                  set(studioPatternEdit(pulses, index, gapAfterMs: v)),
            ),
        ],
        OutlinedButton.icon(
          key: const ValueKey('feedback-add-pulse'),
          onPressed:
              pulses.length >= ThemeFeedbackHaptic.maxPulses || total > 178
              ? null
              : () => set(studioPatternAdd(pulses)),
          icon: const Icon(Icons.add_rounded),
          label: Text(getLocalText.s('Add pulse')),
        ),
      ],
    );
  }

  Widget _receipt({required bool sound, required bool haptic}) {
    final result = _result;
    if (result == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sound && result.sound != StudioFeedbackChannel.notRequested)
              Text(
                '${getLocalText.s('Sound')}: ${studioFeedbackChannelLabel(result.sound)}',
              ),
            if (haptic && result.haptic != StudioFeedbackChannel.notRequested)
              Text(
                '${getLocalText.s('Vibration')}: ${studioFeedbackChannelLabel(result.haptic)}',
              ),
            if (haptic &&
                result.haptic == StudioFeedbackChannel.unsupported &&
                _visibleTarget != null &&
                studioFeedbackResolve(
                      _draft,
                      _visibleTarget!,
                    ).cue.haptic?.mode ==
                    ThemeFeedbackHapticMode.pattern)
              Text(
                getLocalText.s(
                  'This device cannot reproduce adjustable custom pulses. Choose a vibration preset instead.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _axisAudition({required bool sound}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton.tonalIcon(
        key: ValueKey(sound ? 'feedback-play-sound' : 'feedback-vibrate'),
        onPressed: () => _audition(sound: sound, haptic: !sound),
        icon: Icon(sound ? Icons.play_arrow_rounded : Icons.vibration_outlined),
        label: Text(
          sound ? getLocalText.s('Play sound') : getLocalText.s('Vibrate'),
        ),
      ),
      if (!_combinedReceipt) _receipt(sound: sound, haptic: !sound),
    ],
  );

  Widget _auditionPanel(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        getLocalText.s(
          'Nothing plays automatically. Testing respects local device controls.',
        ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      OutlinedButton.icon(
        key: const ValueKey('feedback-try-both'),
        onPressed: () => _audition(sound: true, haptic: true),
        icon: const Icon(Icons.touch_app_outlined),
        label: Text(getLocalText.s('Try both')),
      ),
      if (_combinedReceipt) _receipt(sound: true, haptic: true),
    ],
  );

  Widget _inspector(BuildContext context, StudioFeedbackTarget target) {
    final own = studioFeedbackCueAt(_draft, target);
    final effective = studioFeedbackResolve(_draft, target);
    final title = target.action != null
        ? studioFeedbackActionLabel(target.action!)
        : target.group != null
        ? studioFeedbackGroupLabel(target.group!)
        : getLocalText.s('Theme defaults');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        Text(
          own.isEmpty ? getLocalText.s('Inherited') : getLocalText.s('Edited'),
        ),
        if (target.action?.requiresUserInitiatedCompletion == true)
          Text(
            getLocalText.s(
              'Preview only in this version. Real connection completion cannot yet be attributed safely to one user action.',
            ),
          ),
        if (target.action case final action?)
          if (!action.requiresUserInitiatedCompletion &&
              studioFeedbackCoverage(action) ==
                  StudioFeedbackCoverage.previewOnly)
            Text(
              getLocalText.s(
                'Preview only. This action is not individually connected to feedback yet.',
              ),
            )
          else if (studioFeedbackCoverage(action) ==
              StudioFeedbackCoverage.categoryFallback)
            Text(
              getLocalText.s(
                'Controls in this category inherit this cue where feedback is supported.',
              ),
            ),
        const SizedBox(height: 10),
        _auditionPanel(context),
        if (effective.soundOrigin == StudioFeedbackOrigin.system ||
            effective.hapticOrigin == StudioFeedbackOrigin.system)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              getLocalText.s(
                'App defaults vary by control and device. An inherited cue uses a representative system sample when tested.',
              ),
            ),
          ),
        _sound(context, own, effective),
        _haptic(context, own, effective),
        TextButton(
          key: const ValueKey('feedback-reset-scope'),
          onPressed: own.isEmpty
              ? null
              : () => _setCue(const ThemeFeedbackCue()),
          child: Text(getLocalText.s('Reset to inherit')),
        ),
      ],
    );
  }

  Widget _actionList(BuildContext context, {required String listKey}) {
    final results = studioFeedbackSearch(_search.text, _group);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _searchField(),
        Expanded(
          child: KeyedSubtree(
            key: const PageStorageKey('feedback-action-scroll'),
            child: ListView.builder(
              key: ValueKey(listKey),
              controller: _actionScroll,
              primary: false,
              // The multiline expression below adds the actual safe inset.
              padding: const EdgeInsets.fromLTRB(
                // bottom-inset: handled — withSafeBottom below
                12,
                8,
                12,
                20,
              ).withSafeBottom(context),
              itemCount: 1 + (results.isEmpty ? 1 : results.length),
              itemBuilder: (context, index) {
                if (index == 0) return _overview(context, results.length);
                if (results.isEmpty) {
                  return Text(getLocalText.s('No matching actions'));
                }
                return _actionRow(context, results[index - 1]);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _detailList(BuildContext ctx, StudioFeedbackTarget target) =>
      KeyedSubtree(
        key: ValueKey((target.action, target.group)),
        child: ListView(
          key: const ValueKey('feedback-inspector'),
          primary: false,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 20).withSafeBottom(ctx),
          children: [_inspector(ctx, target)],
        ),
      );

  Widget _workbench(BuildContext context, bool wide) {
    // The tablet starts with the actual theme-default inspector and a
    // persistent action index, not an empty panel. This is purely a view
    // selection; nothing is edited or played on first build.
    _wide = wide;
    final target = _visibleTarget;
    if (!wide) {
      return target == null
          ? _actionList(context, listKey: 'feedback-inspector')
          : _detailList(context, target);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: _actionList(context, listKey: 'feedback-action-list'),
        ),
        const SizedBox(width: 8),
        Expanded(flex: 6, child: _detailList(context, target!)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // On small displays a large-text, two-row toolbar and Done button can
    // consume the entire viewport under the keyboard. Search needs neither
    // history actions nor the save-draft footer; restore both on dismissal.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return StudioQuiet(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: Scaffold(
          key: const ValueKey('studio-feedback-workbench'),
          appBar: ExpressiveTopBar(
            title: Text(getLocalText.s('Sound and vibration')),
            leading: ExpressiveIconButton(
              icon: const BackButtonIcon(),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: _busy ? null : _back,
            ),
            actions: [
              if (!keyboardOpen) ...[
                ExpressiveIconButton(
                  key: const ValueKey('feedback-undo'),
                  icon: const Icon(Icons.undo_rounded),
                  tooltip: getLocalText.s('Undo'),
                  onPressed: _busy || _undo.isEmpty
                      ? null
                      : () => _history(false),
                ),
                ExpressiveIconButton(
                  key: const ValueKey('feedback-redo'),
                  icon: const Icon(Icons.redo_rounded),
                  tooltip: getLocalText.s('Redo'),
                  onPressed: _busy || _redo.isEmpty
                      ? null
                      : () => _history(true),
                ),
              ],
            ],
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  children: [
                    if (_notice case final notice?)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Semantics(liveRegion: true, child: Text(notice)),
                      ),
                    Expanded(
                      child: IgnorePointer(
                        ignoring: _busy,
                        child: LayoutBuilder(
                          builder: (context, box) =>
                              _workbench(context, box.maxWidth >= 820),
                        ),
                      ),
                    ),
                    if (!keyboardOpen)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const ValueKey('feedback-done'),
                            onPressed: _busy ? null : _done,
                            child: Text(getLocalText.s('Done')),
                          ),
                        ),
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
}
