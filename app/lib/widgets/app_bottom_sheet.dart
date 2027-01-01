import 'package:flutter/material.dart';

import '../models/theme_personalization.dart';
import '../models/theme_feedback.dart';
import '../ui/theme/theme_feedback_scope.dart';
import '../models/theme_appearance.dart';
import '../ui/motion/expressive_motion.dart';
import '../ui/theme/expressive_theme_extension.dart';

/// Flutter's native modal defaults (the pinned SDK). Ordinary routes still
/// use these when customized, rather than inheriting the Expressive wrapper's
/// longer composition. With no preference we leave the native default null.
const _nativeSheetEnter = Duration(milliseconds: 250);
const _nativeSheetExit = Duration(milliseconds: 200);

AnimationStyle? _sheetMotion(BuildContext context, AnimationStyle? baseline) {
  const group = ThemeMotionGroup.sheets;
  if (ExpressiveMotion.reduce(context, group: group)) {
    return AnimationStyle.noAnimation;
  }
  final customization = ExpressiveThemeExtension.of(context).motion(group);
  if (customization == null &&
      ExpressiveMotion.modeOf(context) == ThemeMotion.normal) {
    return baseline;
  }
  return AnimationStyle(
    duration: ExpressiveMotion.duration(
      context,
      baseline?.duration ?? _nativeSheetEnter,
      group: group,
    ),
    reverseDuration: ExpressiveMotion.duration(
      context,
      baseline?.reverseDuration ?? _nativeSheetExit,
      group: group,
    ),
    curve: ExpressiveMotion.spatialCurveFor(
      context,
      group,
      baseline: baseline?.curve ?? Easing.legacyDecelerate,
    ),
    reverseCurve: baseline?.reverseCurve ?? Easing.legacyDecelerate,
  );
}

/// Apply only sparse V2 sheet overrides. Existing content owns its internal
/// layout; this adds one outer inset, independent of keyboard and system bars.
Widget _sheetGeometry(BuildContext context, Widget child) {
  final override = ExpressiveThemeExtension.of(
    context,
  ).component(ThemeComponentId.sheet);
  final padding = override?.paddingDp?.toDouble() ?? 0;
  final gap = override?.gapDp?.toDouble() ?? 0;
  if (padding == 0 && gap == 0) return child;
  return LayoutBuilder(
    builder: (context, bounds) {
      // Space for at least one 48dp target remains even in a tiny window.
      // At narrow widths and large text, avoid squeezing internal controls
      // just to retain decorative insets. Never alter the user's text scaler.
      final compact =
          bounds.maxWidth < 360 &&
          MediaQuery.textScalerOf(context).scale(16) > 22;
      final maxHorizontal = ((bounds.maxWidth - 48) / 2)
          .clamp(0.0, compact ? 16.0 : 24.0)
          .toDouble();
      final maxVertical = ((bounds.maxHeight - 48) / 2)
          .clamp(0.0, 16.0)
          .toDouble();
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: padding.clamp(0.0, maxHorizontal).toDouble(),
          vertical: gap.clamp(0.0, maxVertical).toDouble(),
        ),
        child: child,
      );
    },
  );
}

/// §429 — единственная точка показа модальных шторок.
///
/// Android рисует edge-to-edge: системная панель навигации (жесты или три
/// кнопки) ложится ПОВЕРХ нижнего края окна. `showModalBottomSheet` сам этот
/// отступ не добавляет (`useSafeArea` закрывает только верх и бока), и всё, что
/// шторка кладёт последним — кнопка «Save», строка действий — уезжает под
/// панель. Раньше каждая шторка решала это по-своему (SafeArea / viewInsets /
/// ничего), и половина решала неверно.
///
/// Здесь оборачиваем контент шторки единообразно:
///  1. `Padding(bottom: viewInsets.bottom)` — поднять над клавиатурой;
///  2. `SafeArea(top: false)` — отступ под системную панель навигации.
///
/// Порядок важен: при открытой клавиатуре `MediaQuery.padding.bottom` уже
/// равен нулю (панель скрыта клавиатурой), поэтому двойного зазора нет.
/// `SafeArea` потребляет padding, так что внутренний `MediaQuery.paddingOf`
/// в контенте видит ноль — дублировать отступ внутри шторки не нужно.
///
/// Контент с `DraggableScrollableSheet` тоже совместим: обёртки лишь уменьшают
/// доступную высоту на величину отступов.
///
/// Прямой вызов `showModalBottomSheet` вне этого файла запрещён —
/// `test/contract/bottom_sheet_helper_test.dart`.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  Color? backgroundColor,
  Color? barrierColor,
  AnimationStyle? sheetAnimationStyle,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,

  /// Cap the visible sheet independently of keyboard padding. Dynamic so an
  /// already open route also follows window resizing.
  double? maxVisibleHeightFactor,

  /// Поднимать контент над клавиатурой. Выключать только если контент сам
  /// управляет высотой относительно клавиатуры.
  bool keyboardInset = true,

  /// Отступ под системную панель навигации.
  bool safeBottom = true,
}) {
  assert(
    maxVisibleHeightFactor == null ||
        (maxVisibleHeightFactor > 0 && maxVisibleHeightFactor <= 1),
  );
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor,
    sheetAnimationStyle: _sheetMotion(context, sheetAnimationStyle),
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    builder: (ctx) {
      // This only supplies a role to actual accepted shared controls inside
      // the modal. Opening, dismissing or rendering a route is never itself
      // a feedback action; explicit owners continue to win.
      Widget child = _sheetGeometry(
        ctx,
        ThemeFeedbackRoleScope(
          group: ThemeFeedbackGroup.overlays,
          child: builder(ctx),
        ),
      );
      if (safeBottom) child = SafeArea(top: false, child: child);
      final keyboardBottom = keyboardInset
          ? MediaQuery.viewInsetsOf(ctx).bottom
          : 0.0;
      if (keyboardInset) {
        // Контент видит viewInsets.bottom == 0: подъём над клавиатурой уже
        // сделан здесь, а старые «свои» Padding(viewInsets) внутри шторок
        // иначе давали бы двойной зазор.
        child = Padding(
          padding: EdgeInsets.only(bottom: keyboardBottom),
          child: MediaQuery.removeViewInsets(
            context: ctx,
            removeBottom: true,
            child: child,
          ),
        );
      }
      if (maxVisibleHeightFactor != null) {
        final hasDragHandle =
            showDragHandle ??
            (enableDrag &&
                (Theme.of(ctx).bottomSheetTheme.showDragHandle ?? false));
        // Flutter puts its drag handle outside this builder (48dp).
        final cap =
            MediaQuery.sizeOf(ctx).height * maxVisibleHeightFactor +
            keyboardBottom -
            (hasDragHandle ? kMinInteractiveDimension : 0);
        child = ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: cap.clamp(0, double.infinity).toDouble(),
          ),
          child: child,
        );
      }
      return child;
    },
  );
}
