import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/theme_studio/strict_theme_json.dart'
    show ThemeFormatException;
import '../../services/theme_studio/theme_text.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../../widgets/safe_bottom.dart';
import 'theme_studio_colors.dart';
import 'theme_feedback_workbench.dart';
import 'theme_feedback_review_screen.dart';
import 'theme_studio_controls.dart';
import 'theme_studio_personalization.dart';
import 'theme_studio_preview.dart';
import 'theme_studio_services.dart';
import 'theme_studio_feedback_binding.dart';
import 'theme_studio_quiet.dart';
import '../../ui/theme/theme_feedback_scope.dart';
import 'theme_studio_documents.dart';

enum _Section { color, shapes, type, motion, feedback }

/// Prompt owns the text controller for the complete dialog route lifetime.
Future<String?> showStudioNameDialog(
  BuildContext context,
  ThemeProfile profile, {
  String? initial,
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(profile: profile, initial: initial),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.profile, this.initial});
  final ThemeProfile profile;
  final String? initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _field = TextEditingController(
    text: widget.initial ?? widget.profile.name,
  );

  bool get _valid {
    try {
      validateThemeName(_field.text.trim());
      return true;
    } on ThemeFormatException {
      return false;
    }
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(getLocalText.s('Theme name')),
    content: TextField(
      key: const ValueKey('studio-name-input'),
      controller: _field,
      autofocus: true,
      decoration: InputDecoration(
        labelText: getLocalText.s('Name'),
        helperText: getLocalText.s(
          r'%1$d / %2$d characters',
          _field.text.runes.length,
          64,
        ),
        helperMaxLines: 2,
        errorMaxLines: 3,
        errorText: !_valid
            ? getLocalText.s(
                'Use short plain text without links or control characters.',
              )
            : null,
      ),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) {
        if (_valid) Navigator.pop(context, _field.text.trim());
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(getLocalText.s('Cancel')),
      ),
      FilledButton(
        key: const ValueKey('studio-name-confirm'),
        onPressed: _valid
            ? () => Navigator.pop(context, _field.text.trim())
            : null,
        child: Text(getLocalText.s('Save')),
      ),
    ],
  );
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(getLocalText.s('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

String studioMutationMessage(StudioMutationStatus status) => switch (status) {
  StudioMutationStatus.done => getLocalText.s(
    'Theme applied to this workspace.',
  ),
  StudioMutationStatus.unchanged => getLocalText.s('Theme is already applied.'),
  StudioMutationStatus.workspaceChanged => getLocalText.s(
    'Workspace changed. Reopen Theme Studio.',
  ),
  StudioMutationStatus.completedWorkspaceChanged => getLocalText.s(
    'The theme change was saved in the previous workspace.',
  ),
  StudioMutationStatus.uncertain => getLocalText.s(
    'Could not confirm the theme change. Reopen Theme Studio to check it.',
  ),
  StudioMutationStatus.failed => getLocalText.s(
    'Could not apply the theme. Try again.',
  ),
  StudioMutationStatus.clearedNotArchived => getLocalText.s(
    'Default restored, but the theme could not be removed.',
  ),
};

/// Named draft only. The editor chrome uses the stable current application
/// theme; only its specimen receives the newly resolved theme. Save creates
/// an immutable revision and does not make it the current workspace theme.
class ThemeStudioEditorScreen extends StatefulWidget {
  const ThemeStudioEditorScreen({
    super.key,
    required this.services,
    required this.initial,
    required this.session,
    this.ref,
  });

  final ThemeStudioServices services;
  final ThemeProfile initial;
  final StudioSession session;
  final StudioProfileRef? ref;

  @override
  State<ThemeStudioEditorScreen> createState() =>
      _ThemeStudioEditorScreenState();
}

class _ThemeStudioEditorScreenState extends State<ThemeStudioEditorScreen> {
  late ThemeProfile _draft = widget.initial;
  late ThemeProfile? _saved = widget.ref == null ? null : widget.initial;
  late StudioProfileRef? _ref = widget.ref;
  late StudioSession _session = widget.session;
  final _history = <ThemeProfile>[];
  final _redoHistory = <ThemeProfile>[];
  _Section? _section = _Section.color;
  StudioVariant _variant = StudioVariant.light;
  ThemeComponentId _component = ThemeComponentId.hero;
  ThemeMotionGroup _motion = ThemeMotionGroup.hero;
  ThemeLabelLocale _labelLocale =
      switch (LocaleController.I.effective.languageCode) {
        'ru' => ThemeLabelLocale.ru,
        'zh' => ThemeLabelLocale.zh,
        _ => ThemeLabelLocale.en,
      };
  bool _advancedColors = false;
  bool _compare = false;
  bool _busy = false;
  bool _workspaceChanged = false;
  bool _leaveDialog = false;
  String? _message;
  bool _failure = false;
  int _page = 0;
  final _groupKeys = {for (final group in _Section.values) group: GlobalKey()};

  ThemeStudioServices get _service => widget.services;
  bool get _dirty => _saved == null || _draft != _saved;
  bool get _applied => _ref != null && _session.appliedRef == _ref;
  bool get _valid => _service.canSaveProfile(_draft);
  ThemeProfile get _displayProfile => _compare ? widget.initial : _draft;

  void _change(ThemeProfile value) {
    if (_busy || value == _draft) return;
    setState(() {
      _history.add(_draft);
      if (_history.length > 32) _history.removeAt(0);
      _redoHistory.clear();
      _draft = value;
      _compare = false;
      _message = null;
    });
  }

  void _undo() {
    if (_busy || _history.isEmpty) return;
    setState(() {
      _redoHistory.add(_draft);
      _draft = _history.removeLast();
      _compare = false;
      _message = null;
    });
  }

  void _redo() {
    if (_busy || _redoHistory.isEmpty) return;
    setState(() {
      _history.add(_draft);
      _draft = _redoHistory.removeLast();
      _compare = false;
      _message = null;
    });
  }

  void _report(String message, {bool failure = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _failure = failure;
    });
  }

  Future<void> _operation(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await task();
    } on StudioDocumentException catch (error) {
      _report(studioDocumentMessage(error), failure: true);
    } catch (_) {
      // Never include serialized labels, file paths or a provider exception.
      _report(
        getLocalText.s('Something went wrong. Please try again.'),
        failure: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename() async {
    final name = await showStudioNameDialog(context, _draft);
    if (name != null && mounted) _change(_draft.copyWith(name: name));
  }

  Future<void> _save({bool asNew = false}) async {
    if (_busy || !_valid) return;
    var snapshot = _draft;
    if (asNew) {
      final name = await showStudioNameDialog(context, snapshot);
      if (name == null || !mounted) return;
      snapshot = snapshot.copyWith(name: name);
    }
    await _operation(() async {
      final ref = await _service.saveProfile(
        snapshot,
        expected: asNew ? null : _ref,
      );
      if (!mounted) return;
      setState(() {
        _ref = ref;
        _saved = snapshot;
        _draft = snapshot;
        _history.clear();
        _redoHistory.clear();
        _compare = false;
      });
      _report(getLocalText.s('Theme saved. Apply it when ready.'));
    });
  }

  Future<void> _apply() async {
    final ref = _ref;
    if (ref == null || _dirty || _workspaceChanged || !_valid) return;
    await _operation(() async {
      final result = await _service.applyProfile(ref, _session);
      if (!mounted) return;
      if (result.session case final session?) _session = session;
      if (result.session == null ||
          result.status == StudioMutationStatus.workspaceChanged) {
        setState(() => _workspaceChanged = true);
      }
      _report(studioMutationMessage(result.status), failure: !result.completed);
    });
  }

  Future<void> _resetAll() async {
    if (_busy) return;
    if (!await _confirm(
          context,
          getLocalText.s('Reset theme'),
          _draft.feedback.isEmpty
              ? getLocalText.s(
                  'Reset this draft to the standard appearance? The applied theme and VPN settings are unchanged.',
                )
              : getLocalText.s(
                  'Reset this draft’s appearance, feedback and imported sounds? The applied theme and VPN settings are unchanged.',
                ),
          getLocalText.s('Reset'),
        ) ||
        !mounted) {
      return;
    }
    final standard = _service.createDraft(
      fromCurrent: false,
      name: _draft.name,
    );
    // Resetting an already-v2 draft must not silently downgrade its format.
    _change(
      _draft.copyWith(
        appearance: standard.appearance,
        light: standard.light,
        dark: standard.dark,
        clearAmoled: true,
        personalization: ThemePersonalization.empty,
        feedback: ThemeFeedback.empty,
      ),
    );
  }

  Future<void> _export() async {
    final portable = _service.portable;
    final saved = _saved;
    if (portable == null || saved == null || _dirty) return;
    await _operation(() async {
      final receipt = await exportStudioProfile(context, portable, saved);
      if (receipt != null) _report(studioExportMessage(receipt));
    });
  }

  Future<void> _leave() async {
    if (_busy || _leaveDialog) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    _leaveDialog = true;
    final discard = await _confirm(
      context,
      getLocalText.s('Discard draft?'),
      getLocalText.s(
        'Unsaved changes will be lost. The applied theme stays unchanged.',
      ),
      getLocalText.s('Discard'),
    );
    _leaveDialog = false;
    if (discard && mounted) Navigator.of(context).pop();
  }

  void _inspect(String target) {
    final component = ThemeComponentId.values
        .where((c) => c.name == target)
        .firstOrNull;
    setState(() {
      _section = switch (target) {
        'typography' => _Section.type,
        'appearance' => _Section.color,
        _ => component == null ? _Section.color : _Section.shapes,
      };
      if (component != null) _component = component;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _groupKeys[_section]?.currentContext;
      if (mounted && ctx != null) {
        unawaited(Scrollable.ensureVisible(ctx));
      }
    });
  }

  Future<void> _openPreview({int? page, ThemeMotionGroup? motionStage}) async {
    if (_busy) return;
    final target = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _FullscreenPreview(
          services: _service,
          draft: _draft,
          before: widget.initial,
          initialVariant: _variant,
          initialPage: page ?? _page,
          initialCompare: _compare,
          motionStage: motionStage,
          onChanged: (variant, page, compare) {
            if (mounted) {
              setState(() {
                _variant = variant;
                _page = page;
                _compare = compare;
              });
            }
          },
        ),
      ),
    );
    if (mounted && target != null) _inspect(target);
  }

  void _tryMotion(ThemeMotionGroup group) => unawaited(
    _openPreview(
      motionStage: group,
      page: switch (group) {
        ThemeMotionGroup.hero ||
        ThemeMotionGroup.press ||
        ThemeMotionGroup.nav => 0,
        ThemeMotionGroup.sheets ||
        ThemeMotionGroup.reorder ||
        ThemeMotionGroup.refresh => 1,
        ThemeMotionGroup.expand => 2,
      },
    ),
  );

  void _variantChanged(StudioVariant next) {
    if (!_busy) setState(() => _variant = next);
  }

  void _updateVariant(ThemeVariant variant) =>
      _change(setStudioVariant(_draft, _variant, variant));

  Future<void> _sourceChanged(ThemeColorSource source) async {
    if (_busy) return;
    final current = _variant.of(_draft);
    if (current.source == source) return;
    if (source == ThemeColorSource.device && current.roles.isNotEmpty) {
      if (!await _confirm(
            context,
            getLocalText.s('Use device colors?'),
            getLocalText.s(
              'Custom role colors for this variant will be cleared. Undo can restore them.',
            ),
            getLocalText.s('Apply'),
          ) ||
          !mounted) {
        return;
      }
    }
    _updateVariant(
      current.copyWith(
        source: source,
        roles: source == ThemeColorSource.device ? const {} : current.roles,
      ),
    );
  }

  Future<void> _seed() async {
    final current = _variant.of(_draft);
    final color = await showStudioSeedDialog(context, current.seed);
    if (color != null && mounted) _updateVariant(current.copyWith(seed: color));
  }

  Future<void> _role(List<String> roles) async {
    final result = await showStudioRoleDialog(
      context,
      profile: _draft,
      variant: _variant,
      roles: roles,
      services: _service,
    );
    if (result != null && mounted) _change(result);
  }

  Future<void> _background() async {
    final portable = _service.portable;
    if (portable == null || _variant == StudioVariant.amoled) return;
    final mode = _variant;
    ThemeBackground? background;
    await _operation(() async {
      background = await portable.pickBackground();
    });
    if (!mounted || background == null) return;
    final current = mode.of(_draft);
    _change(
      setStudioVariant(_draft, mode, current.copyWith(background: background)),
    );
  }

  void _changeAppearance(ThemeAppearance value) =>
      _change(_draft.copyWith(appearance: value));

  Widget _roleRow(
    BuildContext context,
    List<String> roles,
    String title,
    ColorScheme scheme,
  ) {
    final overrides = _variant.of(_draft).roles;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: ExpressivePressable(
        key: ValueKey('studio-role-open-${roles.first}'),
        feedbackAction: ThemeFeedbackAction.studioEditField,
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        padding: const EdgeInsets.all(10),
        onTap: () => unawaited(_role(roles)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              for (final role in roles.take(2)) ...[
                SizedBox.square(
                  dimension: 23,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: overrides.containsKey(role)
                          ? studioRgb(overrides[role]!)
                          : studioSchemeColor(scheme, role),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 3),
              ],
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const Icon(Icons.edit_outlined, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colors(BuildContext context) {
    final preview = _service.preview(_draft, _variant);
    final variant = _variant.of(_draft);
    final inherited = _variant == StudioVariant.amoled && _draft.amoled == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          getLocalText.s('Palette variant'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        StudioVariantPicker(variant: _variant, onChanged: _variantChanged),
        const SizedBox(height: 10),
        if (inherited) ...[
          Text(
            getLocalText.s(
              'AMOLED uses the dark palette and a true black surface.',
            ),
          ),
          TextButton(
            key: const ValueKey('studio-add-amoled'),
            onPressed: () =>
                _change(_draft.copyWith(amoled: newAmoledVariant(_draft))),
            child: Text(getLocalText.s('Customize AMOLED separately')),
          ),
        ] else ...[
          if (_variant == StudioVariant.amoled)
            TextButton(
              key: const ValueKey('studio-clear-amoled'),
              onPressed: () => _change(_draft.copyWith(clearAmoled: true)),
              child: Text(getLocalText.s('Inherit dark palette')),
            ),
          StudioChoices(
            label: getLocalText.s('Color source'),
            options: ThemeColorSource.values,
            selected: variant.source,
            caption: (v) => v == ThemeColorSource.seed
                ? getLocalText.s('Seed color')
                : getLocalText.s('Device colors'),
            keyPrefix: 'source',
            onChanged: (v) => unawaited(_sourceChanged(v)),
          ),
          ExpressivePressable(
            key: const ValueKey('studio-edit-seed'),
            feedbackAction: ThemeFeedbackAction.studioEditField,
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(18),
            padding: const EdgeInsets.all(10),
            onTap: _seed,
            child: Row(
              children: [
                StudioColorSample(color: studioRgb(variant.seed)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        variant.source == ThemeColorSource.seed
                            ? getLocalText.s('Seed color')
                            : getLocalText.s('Fallback color'),
                      ),
                      Text(ThemeColorRoles.encode(variant.seed)),
                    ],
                  ),
                ),
                const Icon(Icons.edit_outlined, size: 20),
              ],
            ),
          ),
          if (preview.deviceFallback)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                getLocalText.s(
                  'Device colors are unavailable. Showing the fallback color.',
                ),
              ),
            ),
          if (variant.source == ThemeColorSource.seed) ...[
            TextButton.icon(
              key: const ValueKey('studio-advanced-colors'),
              onPressed: () =>
                  setState(() => _advancedColors = !_advancedColors),
              icon: Icon(
                _advancedColors ? Icons.expand_less : Icons.expand_more,
              ),
              label: Text(getLocalText.s('Semantic colors')),
            ),
            ExpressiveExpansion(
              expanded: _advancedColors,
              child: Column(
                children: [
                  for (final (background, foreground) in ThemeColorRoles.pairs)
                    _roleRow(
                      context,
                      [background, foreground],
                      studioRoleName(background),
                      preview.theme.colorScheme,
                    ),
                  _roleRow(
                    context,
                    [
                      ...ThemeColorRoles.surfaces,
                      ...ThemeColorRoles.surfaceText,
                    ],
                    getLocalText.s('Surface colors'),
                    preview.theme.colorScheme,
                  ),
                  if (variant.roles.isNotEmpty)
                    TextButton(
                      onPressed: () =>
                          _updateVariant(variant.copyWith(roles: const {})),
                      child: Text(getLocalText.s('Reset colors')),
                    ),
                ],
              ),
            ),
          ],
          if (_variant == StudioVariant.amoled)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                getLocalText.s('Wallpaper is disabled in true black mode.'),
              ),
            )
          else if (_service.portable != null) ...[
            const SizedBox(height: 12),
            Text(
              getLocalText.s('Wallpaper'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (variant.background case final bg?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('${bg.width} × ${bg.height}'),
              ),
            OutlinedButton.icon(
              key: const ValueKey('studio-background-pick'),
              onPressed: _background,
              icon: const Icon(Icons.image_outlined),
              label: Text(getLocalText.s('Choose local image')),
            ),
            if (variant.background != null)
              TextButton(
                key: const ValueKey('studio-background-remove'),
                onPressed: () =>
                    _updateVariant(variant.copyWith(clearBackground: true)),
                child: Text(getLocalText.s('Remove wallpaper')),
              ),
          ],
        ],
        StudioSlider(
          label: getLocalText.s('Card opacity'),
          value: _draft.appearance.cardOpacityPermille,
          min: 900,
          max: 1000,
          display: studioPercent,
          controlKey: 'card-opacity',
          onChanged: (v) => _changeAppearance(
            _draft.appearance.copyWith(cardOpacityPermille: v),
          ),
          onReset: () => _changeAppearance(
            _draft.appearance.copyWith(cardOpacityPermille: 1000),
          ),
        ),
        if (preview.cardOpacityLimited)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              getLocalText.s(
                'Cards stay opaque with these colors so text remains readable. Increase opacity or adjust the palette.',
              ),
              key: const ValueKey('studio-card-opacity-warning'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (preview.wallpaperSuppressed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              getLocalText.s(
                'Wallpaper is hidden to keep text readable. Lower its opacity or adjust the palette.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        StudioSlider(
          label: getLocalText.s('Wallpaper opacity'),
          value: _draft.appearance.backdropOpacityPermille,
          min: 0,
          max: 180,
          display: studioPercent,
          controlKey: 'backdrop-opacity',
          onChanged: (v) => _changeAppearance(
            _draft.appearance.copyWith(backdropOpacityPermille: v),
          ),
          onReset: () => _changeAppearance(
            _draft.appearance.copyWith(backdropOpacityPermille: 0),
          ),
        ),
      ],
    );
  }

  Widget _shapes(BuildContext context) {
    final appearance = _draft.appearance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioChoices(
          label: getLocalText.s('Shape'),
          options: ThemeShapeFamily.values,
          selected: appearance.shapeFamily,
          caption: studioShapeLabel,
          keyPrefix: 'shape',
          onChanged: (v) =>
              _changeAppearance(appearance.copyWith(shapeFamily: v)),
        ),
        StudioSlider(
          label: getLocalText.s('Corner radius'),
          value: appearance.cornerRadiusDp,
          min: 16,
          max: 32,
          display: studioDp,
          controlKey: 'corner-radius',
          onChanged: (v) =>
              _changeAppearance(_draft.appearance.copyWith(cornerRadiusDp: v)),
        ),
        StudioChoices(
          label: getLocalText.s('Density'),
          options: ThemeDensity.values,
          selected: appearance.density,
          caption: (v) => switch (v) {
            ThemeDensity.compact => getLocalText.s('Compact'),
            ThemeDensity.comfortable => getLocalText.s('Comfortable'),
            ThemeDensity.spacious => getLocalText.s('Spacious'),
          },
          keyPrefix: 'density',
          onChanged: (v) => _changeAppearance(appearance.copyWith(density: v)),
        ),
        StudioSlider(
          label: getLocalText.s('Spacing'),
          value: appearance.spacingDp,
          min: 8,
          max: 24,
          display: studioDp,
          controlKey: 'spacing',
          onChanged: (v) =>
              _changeAppearance(_draft.appearance.copyWith(spacingDp: v)),
        ),
        StudioChoices(
          label: getLocalText.s('Navigation bar'),
          options: ThemeDock.values,
          selected: appearance.dock,
          caption: (v) => v == ThemeDock.mattePill
              ? getLocalText.s('Matte pill')
              : getLocalText.s('Compact indicator'),
          keyPrefix: 'dock',
          onChanged: (v) => _changeAppearance(appearance.copyWith(dock: v)),
        ),
        StudioChoices(
          label: getLocalText.s('Connection button'),
          options: ThemeHero.values,
          selected: appearance.hero,
          caption: studioHeroLabel,
          keyPrefix: 'hero',
          onChanged: (v) => _changeAppearance(appearance.copyWith(hero: v)),
        ),
        StudioComponentControls(
          profile: _draft,
          selected: _component,
          onSelect: (v) => setState(() => _component = v),
          onChanged: _change,
        ),
      ],
    );
  }

  Widget _type(BuildContext context) {
    final appearance = _draft.appearance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioChoices(
          label: getLocalText.s('Font'),
          options: ThemeFont.values,
          selected: appearance.font,
          caption: (v) => v == ThemeFont.system
              ? getLocalText.s('System')
              : getLocalText.s('Onest'),
          keyPrefix: 'font',
          onChanged: (v) => _changeAppearance(appearance.copyWith(font: v)),
        ),
        StudioChoices(
          label: getLocalText.s('Text emphasis'),
          options: ThemeEmphasis.values,
          selected: appearance.emphasis,
          caption: (v) => v == ThemeEmphasis.normal
              ? getLocalText.s('Normal')
              : getLocalText.s('Strong'),
          keyPrefix: 'emphasis',
          onChanged: (v) => _changeAppearance(appearance.copyWith(emphasis: v)),
        ),
        StudioLabelControls(
          profile: _draft,
          locale: _labelLocale,
          onLocaleChanged: (v) => setState(() => _labelLocale = v),
          onChanged: _change,
        ),
      ],
    );
  }

  Future<void> _openFeedback() async {
    final actions = _service.feedback;
    if (_busy || actions == null) return;
    final result = await Navigator.of(context).push<ThemeFeedback>(
      MaterialPageRoute(
        builder: (_) => ThemeFeedbackWorkbench(
          initial: _draft.feedback,
          actions: actions,
          onEditByPreview: (draft) =>
              Navigator.of(context).push<ThemeFeedbackAction>(
                MaterialPageRoute(
                  builder: (_) => _FeedbackTapPreview(
                    profile: _draft.copyWith(feedback: draft),
                    preview: _service.preview(
                      _draft.copyWith(feedback: draft),
                      _variant,
                    ),
                    initialPage: _page,
                  ),
                ),
              ),
        ),
      ),
    );
    if (result != null && mounted) _change(_draft.copyWith(feedback: result));
  }

  Future<void> _reviewFeedback() async {
    final actions = _service.feedback;
    if (_busy || actions == null || !_applied || _dirty) return;
    final session = await Navigator.of(context).push<StudioSession>(
      MaterialPageRoute(
        builder: (_) =>
            ThemeFeedbackReviewScreen(actions: actions, session: _session),
      ),
    );
    if (!mounted) return;
    if (session != null) setState(() => _session = session);
  }

  Widget _feedbackControls(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        getLocalText.s(
          'Customize the sound and vibration of individual controls. Draft edits never play automatically.',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        getLocalText.s(
          r'Edited scopes: %d',
          _draft.feedback.actions.length + _draft.feedback.groups.length,
        ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      FilledButton.tonalIcon(
        key: const ValueKey('studio-open-feedback'),
        style: studioMaterialTapStyle(context),
        onPressed: _service.feedback == null
            ? null
            : studioAccepted(
                context,
                ThemeFeedbackAction.studioSelectComponent,
                _openFeedback,
              ),
        icon: const Icon(Icons.tune_rounded),
        label: Text(getLocalText.s('Customize feedback')),
      ),
      if (_service.feedback != null &&
          _applied &&
          !_dirty &&
          !_draft.feedback.isEmpty)
        OutlinedButton.icon(
          key: const ValueKey('studio-review-feedback'),
          onPressed: _reviewFeedback,
          icon: const Icon(Icons.security_rounded),
          label: Text(getLocalText.s('Review local feedback')),
        ),
    ],
  );

  Widget _inspector(
    BuildContext context, {
    required bool compact,
    bool inlineFooter = false,
  }) => ListView(
    key: const ValueKey('studio-inspector'),
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16).withSafeBottom(context),
    children: [
      ExpressivePressable(
        key: const ValueKey('studio-name'),
        feedbackAction: ThemeFeedbackAction.studioEditField,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.all(16),
        onTap: _busy ? null : _rename,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _draft.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _dirty
                        ? getLocalText.s('Unsaved draft')
                        : _applied
                        ? getLocalText.s('Applied')
                        : getLocalText.s('Saved, not applied'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.edit_outlined),
          ],
        ),
      ),
      if (compact) ...[
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          key: const ValueKey('studio-preview'),
          style: studioMaterialTapStyle(context),
          onPressed: _busy
              ? null
              : studioAccepted(
                  context,
                  ThemeFeedbackAction.studioPreview,
                  () => unawaited(_openPreview()),
                ),
          icon: const Icon(Icons.preview_outlined),
          label: Text(getLocalText.s('Preview')),
        ),
      ],
      const SizedBox(height: 14),
      for (final section in _Section.values)
        KeyedSubtree(
          key: _groupKeys[section],
          child: StudioInspectorGroup(
            controlKey: section.name,
            title: switch (section) {
              _Section.color => getLocalText.s('Color and wallpaper'),
              _Section.shapes => getLocalText.s('Shapes and layout'),
              _Section.type => getLocalText.s('Typography and labels'),
              _Section.motion => getLocalText.s('Motion'),
              _Section.feedback => getLocalText.s('Feedback'),
            },
            subtitle: switch (section) {
              _Section.color => getLocalText.s(
                'Palettes, surfaces and backgrounds',
              ),
              _Section.shapes => getLocalText.s(
                'Corners, spacing and navigation',
              ),
              _Section.type => getLocalText.s(
                'Font, emphasis and custom labels',
              ),
              _Section.motion => getLocalText.s('Feedback and transitions'),
              _Section.feedback => getLocalText.s(
                'Sound, vibration and action cues',
              ),
            },
            icon: switch (section) {
              _Section.color => Icons.palette_outlined,
              _Section.shapes => Icons.dashboard_customize_outlined,
              _Section.type => Icons.text_fields_rounded,
              _Section.motion => Icons.motion_photos_on_outlined,
              _Section.feedback => Icons.vibration_outlined,
            },
            expanded: section == _section,
            onToggle: () =>
                setState(() => _section = _section == section ? null : section),
            child: switch (section) {
              _Section.color => _colors(context),
              _Section.shapes => _shapes(context),
              _Section.type => _type(context),
              _Section.motion => StudioMotionControls(
                profile: _draft,
                selected: _motion,
                onSelect: (v) => setState(() => _motion = v),
                onChanged: _change,
                onTry: _tryMotion,
              ),
              _Section.feedback => _feedbackControls(context),
            },
          ),
        ),
      if (inlineFooter) _footer(context),
    ],
  );

  Widget _footer(BuildContext context) {
    final valid = _valid;
    final color = Theme.of(context).colorScheme;
    final save = FilledButton.tonal(
      key: const ValueKey('studio-save'),
      style: studioMaterialTapStyle(context),
      onPressed: !_busy && _dirty && valid
          ? studioAccepted(
              context,
              ThemeFeedbackAction.studioSave,
              () => unawaited(_save()),
            )
          : null,
      child: Text(getLocalText.s('Save'), textAlign: TextAlign.center),
    );
    final apply = FilledButton(
      key: const ValueKey('studio-apply'),
      style: studioMaterialTapStyle(context),
      onPressed: !_busy && !_workspaceChanged && !_dirty && !_applied && valid
          ? studioAccepted(
              context,
              ThemeFeedbackAction.studioApply,
              () => unawaited(_apply()),
            )
          : null,
      child: Text(getLocalText.s('Apply'), textAlign: TextAlign.center),
    );
    return Material(
      color: color.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!valid || _message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    !valid
                        ? getLocalText.s(
                            'Resolve the color or wallpaper warnings before saving.',
                          )
                        : _message!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: !valid || _failure
                          ? color.error
                          : color.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            if (_service.feedback != null &&
                _applied &&
                !_dirty &&
                !_draft.feedback.isEmpty)
              TextButton.icon(
                key: const ValueKey('studio-feedback-after-apply'),
                onPressed: _busy ? null : _reviewFeedback,
                icon: const Icon(Icons.security_rounded),
                label: Text(getLocalText.s('Review local feedback')),
              ),
            LayoutBuilder(
              builder: (context, box) {
                final stack =
                    box.maxWidth < 260 ||
                    (box.maxWidth < 360 &&
                        MediaQuery.textScalerOf(context).scale(16) > 21);
                return stack
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [save, const SizedBox(height: 4), apply],
                      )
                    : Row(
                        children: [
                          Expanded(child: save),
                          const SizedBox(width: 8),
                          Expanded(child: apply),
                        ],
                      );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Resolve preview even on compact screens so validation and draft changes
    // can be evaluated without touching the applied theme.
    final profile = _displayProfile;
    final preview = _service.preview(profile, _variant);
    return ThemeFeedbackRoleScope(
      group: ThemeFeedbackGroup.studio,
      child: PopScope<Object?>(
        canPop: !_dirty && !_busy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: Scaffold(
          key: const ValueKey('studio-editor'),
          appBar: ExpressiveTopBar(
            title: Text(getLocalText.s('Edit theme')),
            leading: ExpressiveIconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const BackButtonIcon(),
              onPressed: _busy ? null : _leave,
            ),
            actions: [
              ExpressiveIconButton(
                key: const ValueKey('studio-undo'),
                feedbackAction: ThemeFeedbackAction.studioUndo,
                tooltip: getLocalText.s('Undo'),
                icon: const Icon(Icons.undo_rounded),
                onPressed: _busy || _history.isEmpty ? null : _undo,
              ),
              ExpressiveIconButton(
                key: const ValueKey('studio-redo'),
                feedbackAction: ThemeFeedbackAction.studioRedo,
                tooltip: getLocalText.s('Redo'),
                icon: const Icon(Icons.redo_rounded),
                onPressed: _busy || _redoHistory.isEmpty ? null : _redo,
              ),
              ExpressiveIconButton(
                key: const ValueKey('studio-editor-menu'),
                tooltip: getLocalText.s('More options'),
                icon: const Icon(Icons.more_vert),
                feedbackAction: ThemeFeedbackAction.commonMenu,
                onPressed: _busy
                    ? null
                    : () async {
                        final value = await studioActionMenu<String>(context, [
                          StudioMenuEntry(
                            value: 'copy',
                            enabled: _valid,
                            label: getLocalText.s('Save as new'),
                            action: ThemeFeedbackAction.studioSave,
                          ),
                          StudioMenuEntry(
                            value: 'reset',
                            label: getLocalText.s('Reset theme'),
                            action: ThemeFeedbackAction.studioReset,
                          ),
                          if (_service.portable != null)
                            StudioMenuEntry(
                              value: 'export',
                              enabled: !_dirty && _saved != null,
                              label: getLocalText.s('Export'),
                              action: ThemeFeedbackAction.studioExport,
                            ),
                        ]);
                        if (!mounted || value == null) return;
                        switch (value) {
                          case 'copy':
                            unawaited(_save(asNew: true));
                          case 'reset':
                            unawaited(_resetAll());
                          case 'export':
                            unawaited(_export());
                        }
                      },
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 800;
                final inlineFooter = box.maxHeight < 390;
                final inspector = IgnorePointer(
                  ignoring: _busy,
                  child: _inspector(
                    context,
                    compact: !wide,
                    inlineFooter: inlineFooter,
                  ),
                );
                return Column(
                  children: [
                    Expanded(
                      child: wide
                          ? Row(
                              children: [
                                Expanded(flex: 5, child: inspector),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 5,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      8,
                                      16,
                                      12,
                                    ),
                                    child: _PreviewPanel(
                                      profile: profile,
                                      preview: preview,
                                      variant: _variant,
                                      page: _page,
                                      compare: _compare,
                                      onVariantChanged: _variantChanged,
                                      onPageChanged: (v) =>
                                          setState(() => _page = v),
                                      onCompare: (v) =>
                                          setState(() => _compare = v),
                                      onInspect: _inspect,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : inspector,
                    ),
                    if (!inlineFooter) _footer(context),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewPanel extends StatelessWidget {
  const _PreviewPanel({
    required this.profile,
    required this.preview,
    required this.variant,
    required this.page,
    required this.compare,
    required this.onVariantChanged,
    required this.onPageChanged,
    required this.onCompare,
    required this.onInspect,
    this.motionStage,
  });
  final ThemeProfile profile;
  final StudioPreview preview;
  final StudioVariant variant;
  final int page;
  final bool compare;
  final ValueChanged<StudioVariant> onVariantChanged;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<bool> onCompare;
  final ValueChanged<String> onInspect;
  final ThemeMotionGroup? motionStage;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        child: Text(
          getLocalText.s('Demo data. No VPN connection.'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: StudioVariantPicker(
          variant: variant,
          onChanged: onVariantChanged,
          trailing: StudioChoicePill(
            key: const ValueKey('studio-compare'),
            selected: compare,
            feedbackAction: ThemeFeedbackAction.studioCompare,
            onTap: () => onCompare(!compare),
            label: Text(
              compare ? getLocalText.s('After') : getLocalText.s('Before'),
            ),
          ),
        ),
      ),
      if (!preview.valid || preview.deviceFallback)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            !preview.valid
                ? getLocalText.s('Preview uses safe fallback colors.')
                : getLocalText.s(
                    'Device colors are unavailable. The seed color is used.',
                  ),
          ),
        ),
      if (preview.cardOpacityLimited)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            getLocalText.s(
              'Cards stay opaque in this palette to keep text readable.',
            ),
            key: const ValueKey('studio-preview-card-opacity-warning'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (preview.wallpaperSuppressed)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            getLocalText.s(
              'Wallpaper is hidden in this palette to keep text readable.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      const SizedBox(height: 6),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: StudioSpecimen(
            profile: profile,
            preview: preview,
            page: page,
            onPageChanged: onPageChanged,
            onInspect: onInspect,
            motionStage: motionStage,
          ),
        ),
      ),
    ],
  );
}

class _FullscreenPreview extends StatefulWidget {
  const _FullscreenPreview({
    required this.services,
    required this.draft,
    required this.before,
    required this.initialVariant,
    required this.initialPage,
    required this.initialCompare,
    required this.onChanged,
    this.motionStage,
  });

  final ThemeStudioServices services;
  final ThemeProfile draft;
  final ThemeProfile before;
  final StudioVariant initialVariant;
  final int initialPage;
  final bool initialCompare;
  final ThemeMotionGroup? motionStage;
  final void Function(StudioVariant variant, int page, bool compare) onChanged;

  @override
  State<_FullscreenPreview> createState() => _FullscreenPreviewState();
}

class _FullscreenPreviewState extends State<_FullscreenPreview> {
  late StudioVariant _variant = widget.initialVariant;
  late int _page = widget.initialPage;
  late bool _compare = widget.initialCompare;

  void _change({StudioVariant? variant, int? page, bool? compare}) {
    setState(() {
      _variant = variant ?? _variant;
      _page = page ?? _page;
      _compare = compare ?? _compare;
    });
    widget.onChanged(_variant, _page, _compare);
  }

  @override
  Widget build(BuildContext context) {
    final profile = _compare ? widget.before : widget.draft;
    return StudioQuiet(
      child: Scaffold(
        appBar: ExpressiveTopBar(title: Text(getLocalText.s('Theme preview'))),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: _PreviewPanel(
              profile: profile,
              preview: widget.services.preview(profile, _variant),
              variant: _variant,
              page: _page,
              compare: _compare,
              onVariantChanged: (v) => _change(variant: v),
              onPageChanged: (v) => _change(page: v),
              onCompare: (v) => _change(compare: v),
              onInspect: (target) => Navigator.pop(context, target),
              motionStage: widget.motionStage,
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedbackTapPreview extends StatefulWidget {
  const _FeedbackTapPreview({
    required this.profile,
    required this.preview,
    required this.initialPage,
  });
  final ThemeProfile profile;
  final StudioPreview preview;
  final int initialPage;

  @override
  State<_FeedbackTapPreview> createState() => _FeedbackTapPreviewState();
}

class _FeedbackTapPreviewState extends State<_FeedbackTapPreview> {
  late int _page = widget.initialPage;
  @override
  Widget build(BuildContext context) => StudioQuiet(
    child: Scaffold(
      appBar: ExpressiveTopBar(title: Text(getLocalText.s('Edit by preview'))),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                getLocalText.s(
                  'Tap a demo control to edit its feedback. This never performs a real action.',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final (index, label) in [
                    (0, getLocalText.s('Home')),
                    (1, getLocalText.s('Servers')),
                    (2, getLocalText.s('Settings')),
                  ])
                    StudioChoicePill(
                      key: ValueKey('feedback-preview-page-$index'),
                      selected: _page == index,
                      label: Text(label),
                      onTap: _page == index
                          ? null
                          : () => setState(() => _page = index),
                    ),
                ],
              ),
            ),
            Expanded(
              child: StudioSpecimen(
                profile: widget.profile,
                preview: widget.preview,
                page: _page,
                onPageChanged: (page) => setState(() => _page = page),
                onFeedbackInspect: (action) => Navigator.pop(context, action),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
