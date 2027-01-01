import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

RenderSliverMultiBoxAdaptor? _listSliver(RenderObject? object) {
  if (object is RenderSliverMultiBoxAdaptor) return object;
  RenderSliverMultiBoxAdaptor? result;
  object?.visitChildren((child) {
    result ??= _listSliver(child);
  });
  return result;
}

/// Resolve an explicit deep link without eagerly building the whole list.
/// Estimate each jump from mounted row geometry, bracket overshoots, and
/// finally reveal the actual requested row. [isCurrent] owns target identity
/// and screen lifetime; a user's scroll gesture cancels the navigation.
Future<bool> focusLazyListItem({
  required ScrollController controller,
  required GlobalKey listKey,
  required GlobalKey itemKey,
  required int index,
  required bool Function() isCurrent,
  double alignment = .3,
}) async {
  double? lower;
  double? upper;
  for (var attempt = 0; attempt < 16; attempt++) {
    if (!isCurrent()) return false;
    if (controller.hasClients && controller.position.hasContentDimensions) {
      final position = controller.position;
      if (position.isScrollingNotifier.value ||
          position.userScrollDirection != ScrollDirection.idle) {
        return false;
      }
      final sliver = _listSliver(listKey.currentContext?.findRenderObject());
      final first = sliver?.firstChild;
      final last = sliver?.lastChild;
      if (sliver != null &&
          first != null &&
          last != null &&
          first.hasSize &&
          last.hasSize) {
        final firstIndex = sliver.indexOf(first);
        final lastIndex = sliver.indexOf(last);
        if (index >= firstIndex && index <= lastIndex) {
          final target = itemKey.currentContext;
          if (target != null &&
              target.mounted &&
              target.findRenderObject()?.attached == true) {
            await Scrollable.ensureVisible(
              target,
              alignment: alignment,
              duration: Duration.zero,
            );
            return isCurrent();
          }
        } else {
          final viewport = RenderAbstractViewport.maybeOf(first);
          if (viewport == null) return false;
          final firstOffset = viewport.getOffsetToReveal(first, 0).offset;
          final lastOffset = viewport.getOffsetToReveal(last, 0).offset;
          final average =
              (lastOffset - firstOffset + last.size.height) /
              (lastIndex - firstIndex + 1);
          if (!average.isFinite || average <= 0) return false;
          final current = position.pixels;
          final forward = index > lastIndex;
          if (forward) {
            lower = math.max(lower ?? current, current);
            if (upper != null && lower >= upper) upper = null;
          } else {
            upper = math.min(upper ?? current, current);
            if (lower != null && upper <= lower) lower = null;
          }
          final estimate =
              firstOffset +
              (index - firstIndex) * average -
              position.viewportDimension * alignment;
          final next =
              (lower != null && upper != null
                      ? (lower + upper) / 2
                      : forward
                      ? math.max(estimate, current + average)
                      : math.min(estimate, current - average))
                  .clamp(position.minScrollExtent, position.maxScrollExtent)
                  .toDouble();
          if ((next - current).abs() < .5) return false;
          position.jumpTo(next);
        }
      }
    }
    await WidgetsBinding.instance.endOfFrame;
  }
  return false;
}
