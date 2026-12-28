import 'package:flutter/material.dart';

import '../../models/theme_feedback.dart';
import '../../ui/theme/theme_feedback_scope.dart';
import 'theme_studio_feedback_binding.dart';
import '../../services/l10n/locale_controller.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../widgets/expressive/expressive_widgets.dart';

/// Consistent responsive inspector choices. Labels wrap instead of shrinking
/// and each individual control keeps a Material touch target.
class StudioChoices<T> extends StatelessWidget {
  const StudioChoices({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.caption,
    required this.onChanged,
    required this.keyPrefix,
    this.onReset,
  });

  final String label;
  final List<T> options;
  final T selected;
  final String Function(T) caption;
  final ValueChanged<T> onChanged;
  final String keyPrefix;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioControlTitle(label, onReset: onReset),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 3,
          children: [
            for (final item in options)
              StudioChoicePill(
                key: ValueKey(
                  'studio-$keyPrefix-${item is Enum ? item.name : item}',
                ),
                selected: item == selected,
                label: Text(caption(item)),
                onTap: item == selected ? null : () => onChanged(item),
              ),
          ],
        ),
      ],
    ),
  );
}

class StudioControlTitle extends StatelessWidget {
  const StudioControlTitle(this.title, {super.key, this.onReset});
  final String title;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
      if (onReset != null)
        Semantics(
          button: true,
          child: IconButton(
            tooltip: getLocalText.s('Reset'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.restart_alt_rounded),
            style: studioMaterialTapStyle(context),
            onPressed: studioAccepted(
              context,
              ThemeFeedbackAction.studioEditField,
              onReset!,
            ),
          ),
        ),
    ],
  );
}

/// Treat a drag on any embedded appearance slider as one undoable edit.
class StudioSliderHistory extends InheritedWidget {
  const StudioSliderHistory({
    super.key,
    required this.onStart,
    required this.onEnd,
    required super.child,
  });

  final ValueChanged<String> onStart;
  final void Function(String key, bool changed) onEnd;

  static StudioSliderHistory? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StudioSliderHistory>();

  @override
  bool updateShouldNotify(StudioSliderHistory oldWidget) =>
      onStart != oldWidget.onStart || onEnd != oldWidget.onEnd;
}

class StudioSlider extends StatefulWidget {
  const StudioSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
    required this.controlKey,
    this.onReset,
    this.inherited = false,
    this.onDragStart,
    this.onDragEnd,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final String Function(int) display;
  final ValueChanged<int> onChanged;
  final String controlKey;
  final VoidCallback? onReset;
  final bool inherited;
  final ValueChanged<int>? onDragStart;
  final ValueChanged<int>? onDragEnd;

  @override
  State<StudioSlider> createState() => _StudioSliderState();
}

class _StudioSliderState extends State<StudioSlider> {
  int? _dragStart;
  String get label => widget.label;
  int get value => widget.value;
  int get min => widget.min;
  int get max => widget.max;
  String Function(int) get display => widget.display;
  ValueChanged<int> get onChanged => widget.onChanged;
  String get controlKey => widget.controlKey;
  VoidCallback? get onReset => widget.onReset;
  bool get inherited => widget.inherited;
  ValueChanged<int>? get onDragStart => widget.onDragStart;
  ValueChanged<int>? get onDragEnd => widget.onDragEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final history = StudioSliderHistory.maybeOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioControlTitle(label, onReset: onReset),
          Row(
            children: [
              IconButton(
                key: ValueKey('studio-$controlKey-decrease'),
                tooltip: getLocalText.s('Decrease'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                style: studioMaterialTapStyle(context),
                onPressed: value <= min
                    ? null
                    : studioAccepted(
                        context,
                        ThemeFeedbackAction.studioEditField,
                        () => onChanged(value - 1),
                      ),
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Text(
                  inherited
                      ? '${getLocalText.s('Default')} · ${display(value)}'
                      : display(value),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('studio-$controlKey-increase'),
                tooltip: getLocalText.s('Increase'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                style: studioMaterialTapStyle(context),
                onPressed: value >= max
                    ? null
                    : studioAccepted(
                        context,
                        ThemeFeedbackAction.studioEditField,
                        () => onChanged(value + 1),
                      ),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          Semantics(
            label: label,
            child: Slider(
              key: ValueKey('studio-$controlKey'),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max > min ? max - min : null,
              value: value.clamp(min, max).toDouble(),
              label: display(value),
              semanticFormatterCallback: (v) => display(v.round()),
              onChangeStart: (v) {
                _dragStart = value;
                if (onDragStart == null) history?.onStart(controlKey);
                onDragStart?.call(v.round());
              },
              onChangeEnd: (v) {
                final changed = _dragStart != null && _dragStart != v.round();
                if (changed) {
                  ThemeFeedbackScope.recordAccepted(
                    context,
                    ThemeFeedbackAction.studioEditField,
                    stock: ThemeFeedbackStockCues.silent,
                  );
                }
                _dragStart = null;
                if (onDragEnd == null) history?.onEnd(controlKey, changed);
                onDragEnd?.call(v.round());
              },
              onChanged: max > min ? (v) => onChanged(v.round()) : null,
            ),
          ),
          Text(
            '${display(min)} – ${display(max)}',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class StudioInspectorGroup extends StatelessWidget {
  const StudioInspectorGroup({
    super.key,
    required this.controlKey,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.headerKey,
    this.headerFocus,
    this.expansionEpoch = 0,
  });

  final String controlKey;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;
  final Key? headerKey;
  final FocusNode? headerFocus;
  final int expansionEpoch;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: cs.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(24),
        animationDuration: Duration.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              key: headerKey,
              expanded: expanded,
              child: ExpressivePressable(
                key: ValueKey('studio-group-$controlKey'),
                focusNode: headerFocus,
                padding: const EdgeInsets.all(14),
                borderRadius: BorderRadius.circular(24),
                onTap: onToggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Icon(icon, color: cs.primary, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(title, style: text.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: text.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: expanded ? .5 : 0,
                        duration: ExpressiveMotion.duration(
                          context,
                          ExpressiveMotion.effects,
                        ),
                        child: const Icon(Icons.expand_more_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ExpressiveExpansion(
              key: ValueKey(expansionEpoch),
              expanded: expanded,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String studioDp(int value) => '$value dp';
String studioPercent(int permille) {
  final p = (permille / 10).toStringAsFixed(permille % 10 == 0 ? 0 : 1);
  return '$p%';
}
