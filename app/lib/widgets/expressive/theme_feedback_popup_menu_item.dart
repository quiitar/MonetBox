import 'package:flutter/material.dart';

import '../../models/theme_feedback.dart';
import '../../ui/theme/theme_feedback_scope.dart';

/// Native Material popup menu entry, with a typed accepted action. The
/// framework's own height, styles, disabled state, focus/keyboard navigation,
/// semantic role and Navigator result remain authoritative. Flutter's
/// PopupMenuItem currently exposes no enableFeedback argument, so keep its
/// built child and semantics and only replace the known standard InkWell.
class ThemeFeedbackPopupMenuItem<T> extends PopupMenuItem<T> {
  const ThemeFeedbackPopupMenuItem({
    super.key,
    super.value,
    super.onTap,
    super.enabled,
    super.height,
    super.padding,
    super.textStyle,
    super.labelTextStyle,
    super.mouseCursor,
    required super.child,
    required this.feedbackAction,
    this.feedbackStock,
    this.onFeedback,
  });

  final ThemeFeedbackAction feedbackAction;
  final ThemeFeedbackCue? feedbackStock;

  /// Optional existing manual stock owner, e.g. a node activation haptic
  /// emitted only after the menu's accepted selection.
  final ValueChanged<ThemeFeedbackBinding>? onFeedback;

  @override
  PopupMenuItemState<T, ThemeFeedbackPopupMenuItem<T>> createState() =>
      _ThemeFeedbackPopupMenuItemState<T>();
}

class _ThemeFeedbackPopupMenuItemState<T>
    extends PopupMenuItemState<T, ThemeFeedbackPopupMenuItem<T>> {
  bool _intercept = false;

  @override
  Widget build(BuildContext context) {
    final scope = ThemeFeedbackScope.maybeOf(context, listen: true);
    final original = super.build(context);
    _intercept = false;
    if (scope == null ||
        original is! MergeSemantics ||
        original.child is! Semantics) {
      return original;
    }
    final semantics = original.child! as Semantics;
    final ink = semantics.child;
    if (ink is! InkWell ||
        ink.onDoubleTap != null ||
        ink.onLongPress != null ||
        ink.onTapDown != null ||
        ink.onTapUp != null ||
        ink.onTapCancel != null ||
        ink.focusNode != null) {
      // A future framework may change its internal composition. In that case
      // retain the actual stock item, do not infer a different gesture or
      // emit arbitrary extra feedback. Update the integration with the SDK.
      return original;
    }
    _intercept = true;
    return MergeSemantics(
      child: buildSemantics(
        child: InkWell(
          onTap: ink.onTap,
          canRequestFocus: ink.canRequestFocus,
          mouseCursor: ink.mouseCursor,
          enableFeedback: false,
          child: ink.child,
        ),
      ),
    );
  }

  @override
  void handleTap() {
    final binding = _intercept
        ? ThemeFeedbackScope.recordAccepted(
            context,
            widget.feedbackAction,
            stock: widget.feedbackStock ?? ThemeFeedbackStockCues.materialTap,
            legacyMaterialTap: true,
          )
        : const ThemeFeedbackBinding(owned: false);
    widget.onFeedback?.call(binding);
    super.handleTap();
  }
}
