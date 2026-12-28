import 'dart:io' show InternetAddress;

import 'package:flutter/material.dart';

import '../models/theme_personalization.dart';
import '../models/theme_feedback.dart';
import '../ui/theme/expressive_theme_extension.dart';
import '../ui/theme/theme_feedback_scope.dart';
import 'expressive/expressive_widgets.dart';

import '../services/haptic_service.dart';
import '../services/l10n/locale_controller.dart';

/// Общие блоки экранов: настройки, списки и инструменты выглядят одинаково.
///
/// Правила: заголовок [BlockTitle] нейтральный и стоит над блоком; блок из одной
/// строки название не повторяет; переключатель, флажок и отметка — справа;
/// значение видно справа от названия; пояснение занимает две строки, дальше
/// «more» раскрывает его на месте; сплошная кнопка [BlockMainButton] на
/// экране одна. Высота строк — наименьшая, а не точная: строка растёт с
/// размером шрифта телефона.

const double _kGutter = 16;
const double _kMinTouch = 48;

/// Цвет слова-состояния. Состояние всегда называется словом, цвет — добавка.
enum BlockTone { ok, warning, error }

Color blockToneColor(BuildContext context, BlockTone tone) {
  final cs = Theme.of(context).colorScheme;
  return switch (tone) {
    BlockTone.ok => cs.primary,
    BlockTone.warning => cs.tertiary,
    BlockTone.error => cs.error,
  };
}

/// Заголовок над блоком; [trailing] — кнопки раздела справа.
class BlockTitle extends StatelessWidget {
  const BlockTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final title = Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _kGutter + 4,
        trailing == null ? 20 : 6,
        _kGutter,
        8,
      ),
      child: trailing == null
          ? title
          : Row(
              children: [
                Expanded(child: title),
                trailing!,
              ],
            ),
    );
  }
}

/// Пояснение к разделу под заголовком.
class BlockNote extends StatelessWidget {
  const BlockNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(_kGutter + 4, 0, _kGutter + 4, 8),
    child: BlockHint(text),
  );
}

/// Expressive island: tonal rows separated by a small gap, not rules.
class Block extends StatelessWidget {
  const Block({
    super.key,
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: _kGutter),
    this.rowTint,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry margin;
  /// Optional semantic accent for an individual row. Neutral on custom
  /// transparent cards, or when the proposed blend cannot keep text readable.
  final Color? Function(BuildContext, Widget)? rowTint;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    Color surfaceFor(Widget row) => style.tintedCardSurface(
      cs,
      cs.surfaceContainerLow,
      rowTint?.call(context, row),
    );

    return Padding(
      padding: margin,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              SizedBox(
                height: style.spacing(3, component: ThemeComponentId.island),
              ),
            Material(
              animationDuration: Duration.zero,
              color: surfaceFor(child),
              borderRadius: style.radius(
                expressiveIslandRadius(i, children.length),
                component: ThemeComponentId.island,
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          ],
        ],
      ),
    );
  }
}

/// Пояснение в две строки. Не поместилось — в конце «more», нажатие
/// раскрывает текст на месте, повторное сворачивает. TalkBack читает текст
/// целиком в любом виде.
class BlockHint extends StatefulWidget {
  const BlockHint(this.text, {super.key, this.maxLines = 2});

  final String text;
  final int maxLines;

  @override
  State<BlockHint> createState() => _BlockHintState();
}

class _BlockHintState extends State<BlockHint> {
  bool _open = false;

  @override
  void didUpdateWidget(BlockHint old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _open = false;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = (Theme.of(context).textTheme.bodySmall ?? const TextStyle())
        .copyWith(fontSize: 14, height: 1.35, color: cs.onSurfaceVariant);
    final more = TextSpan(
      text: getLocalText.s("more"),
      style: TextStyle(color: cs.primary, fontWeight: FontWeight.w500),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final merged = DefaultTextStyle.of(context).style.merge(style);
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);

        bool fits(InlineSpan span) {
          final painter = TextPainter(
            text: TextSpan(style: merged, children: [span]),
            textDirection: direction,
            textScaler: scaler,
            maxLines: widget.maxLines,
          )..layout(maxWidth: box.maxWidth);
          final ok = !painter.didExceedMaxLines;
          painter.dispose();
          return ok;
        }

        if (fits(TextSpan(text: widget.text))) {
          return Text(widget.text, style: style);
        }
        final InlineSpan shown;
        if (_open) {
          shown = TextSpan(text: widget.text);
        } else {
          // Наибольшая часть текста, после которой ещё помещается «… more».
          final chars = widget.text.characters;
          InlineSpan cut(int n) => TextSpan(
            children: [
              TextSpan(text: '${chars.take(n).string.trimRight()}… '),
              more,
            ],
          );
          var low = 0;
          var high = chars.length;
          while (low < high) {
            final mid = (low + high + 1) ~/ 2;
            if (fits(cut(mid))) {
              low = mid;
            } else {
              high = mid - 1;
            }
          }
          shown = cut(low);
        }
        return Semantics(
          // Отдельный элемент для TalkBack: иначе текст сливается с названием
          // строки, а раскрыть его нельзя отдельно от самой строки.
          container: true,
          button: true,
          expanded: _open,
          label: widget.text,
          excludeSemantics: true,
          onTap: () => setState(() => _open = !_open),
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Text.rich(shown, style: style),
          ),
        );
      },
    );
  }
}

/// Строка блока: название, пояснение, что-то справа.
///
/// [subtitle] — обычное пояснение ([BlockHint]); [details] — своя вторая
/// строка (состояние цветом, несколько частей).
class BlockRow extends StatelessWidget {
  const BlockRow({
    super.key,
    required this.title,
    this.subtitle,
    this.details,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.titleColor,
    this.hintLines = 2,
    this.semanticTitle,
    this.aliasId,
    this.feedbackAction,
    this.feedbackManagedByOwner = false,
    this.allowCustomFeedback = true,
  }) : assert(subtitle == null || details == null);

  final String title;
  final String? semanticTitle;
  final ThemeLabelId? aliasId;
  final String? subtitle;
  final Widget? details;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final Color? titleColor;
  final ThemeFeedbackAction? feedbackAction;
  final bool feedbackManagedByOwner;
  final bool allowCustomFeedback;

  /// Сколько строк [subtitle] видно до «more».
  final int hintLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = ExpressiveThemeExtension.of(context);
    final second =
        details ??
        (subtitle == null || subtitle!.isEmpty
            ? null
            : BlockHint(subtitle!, maxLines: hintLines));
    final titleStyle = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: style.weight(FontWeight.w500),
      height: 1.25,
      letterSpacing: 0,
      color: titleColor,
    );
    final labelId = aliasId;
    Widget titleText(String display) => Text(
      display,
      semanticsLabel: semanticTitle ?? (display != title ? title : null),
      style: titleStyle,
    );
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: style.rowMinHeight(56, component: ThemeComponentId.island),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: style.padding(
            14,
            max: 24,
            component: ThemeComponentId.island,
          ),
          vertical: style.verticalPadding(
            9,
            max: 24,
            component: ThemeComponentId.island,
          ),
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              IconTheme.merge(
                data: IconThemeData(
                  size: 22,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                child: leading!,
              ),
              SizedBox(width: style.spacing(12, max: 16)),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (labelId == null)
                    titleText(title)
                  else
                    LayoutBuilder(
                      builder: (context, limits) => titleText(
                        style.labelForWidth(
                          context,
                          labelId,
                          title,
                          titleStyle,
                          limits.maxWidth,
                        ),
                      ),
                    ),
                  if (second != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        child: second,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              IconTheme.merge(
                data: IconThemeData(
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                child: trailing!,
              ),
            ],
          ],
        ),
      ),
    );
    final body = enabled ? row : Opacity(opacity: 0.5, child: row);
    if (onTap == null && onLongPress == null) return body;
    return ExpressivePressable(
      onTap: enabled ? onTap : null,
      onLongPress: enabled ? onLongPress : null,
      feedbackAction: feedbackAction,
      feedbackManagedByOwner: feedbackManagedByOwner,
      allowCustomFeedback: allowCustomFeedback,
      borderRadius: BorderRadius.zero,
      child: body,
    );
  }
}

/// Строка с переключателем. Нажатие на строку переключает так же.
class BlockSwitchRow extends StatelessWidget {
  const BlockSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.hintLines = 2,
    this.feedbackAction,
    this.allowCustomFeedback = true,
  });

  final String title;
  final String? subtitle;
  final bool value;

  /// `null` — переключить нельзя; причину называет [subtitle].
  final ValueChanged<bool>? onChanged;

  /// Сколько строк [subtitle] видно до «more».
  final int hintLines;
  final ThemeFeedbackAction? feedbackAction;
  final bool allowCustomFeedback;

  void _change(BuildContext context, bool next, {required bool fromRow}) {
    if (onChanged == null || next == value) return;
    final binding = allowCustomFeedback
        ? ThemeFeedbackScope.recordAccepted(
            context,
            feedbackAction ??
                ThemeFeedbackRoleScope.actionOf(
                  context,
                  fallback: ThemeFeedbackAction.commonSwitch,
                ),
            stock: fromRow
                ? ThemeFeedbackStockCues.selectionWithClick
                : ThemeFeedbackStockCues.selection,
            legacyMaterialTap: fromRow,
          )
        : const ThemeFeedbackBinding(owned: false);
    if (!binding.owned) HapticService.I.onSelection();
    onChanged!(next);
  }

  @override
  Widget build(BuildContext context) => BlockRow(
    title: title,
    subtitle: subtitle,
    hintLines: hintLines,
    allowCustomFeedback: allowCustomFeedback,
    feedbackManagedByOwner: allowCustomFeedback,
    onTap: onChanged == null
        ? null
        : () => _change(context, !value, fromRow: true),
    trailing: Semantics(
      label: title,
      child: Switch(
        value: value,
        onChanged: onChanged == null
            ? null
            : (next) => _change(context, next, fromRow: false),
      ),
    ),
  );
}

/// Строка с выбранным значением справа; нажатие открывает выбор или поле.
/// Значение, которому справа тесно, целиком уходит под название: число или имя
/// не рвётся и не обрезается.
class BlockValueRow extends StatelessWidget {
  const BlockValueRow({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    this.onTap,
    this.enabled = true,
    this.feedbackAction,
    this.feedbackManagedByOwner = false,
  });

  final String title;
  final String value;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool enabled;
  final ThemeFeedbackAction? feedbackAction;
  final bool feedbackManagedByOwner;

  Widget _line(BuildContext context, double width) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final style = ExpressiveThemeExtension.of(context);
    final titleStyle = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: style.weight(FontWeight.w500),
      height: 1.25,
      letterSpacing: 0,
    );
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(color: muted);
    double widthOf(String text, TextStyle? style) {
      final p = TextPainter(
        text: TextSpan(text: text, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w.ceilToDouble();
    }

    final space = width - 8 - (onTap == null ? 0 : 20);
    // Длинное название уступает значению до двух пятых строки.
    final left = space - widthOf(title, titleStyle);
    final aside =
        widthOf(value, valueStyle) <= (left > space * .4 ? left : space * .4);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: titleStyle),
              if (!aside)
                InternetAddress.tryParse(value) == null
                    ? Text(value, style: valueStyle)
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(value, style: valueStyle),
                      ),
            ],
          ),
        ),
        if (aside) ...[
          const SizedBox(width: 8),
          Text(value, softWrap: false, style: valueStyle),
        ],
        if (onTap != null) Icon(Icons.chevron_right, size: 20, color: muted),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = ExpressiveThemeExtension.of(context);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: style.rowMinHeight(56, component: ThemeComponentId.island)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: style.padding(14, max: 24, component: ThemeComponentId.island),
          vertical: style.verticalPadding(9, max: 24, component: ThemeComponentId.island),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) => _line(context, box.maxWidth),
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 20),
                child: BlockHint(subtitle!),
              ),
          ],
        ),
      ),
    );
    final body = enabled ? row : Opacity(opacity: 0.5, child: row);
    return onTap == null
        ? body
        : ExpressivePressable(
            onTap: enabled ? onTap : null,
            feedbackAction: feedbackAction,
            feedbackManagedByOwner: feedbackManagedByOwner,
            borderRadius: BorderRadius.zero,
            child: body,
          );
  }
}

/// Один вариант из списка; выбранный отмечен справа.
class BlockPickRow extends StatelessWidget {
  const BlockPickRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
    this.feedbackAction,
    this.feedbackManagedByOwner = false,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final ThemeFeedbackAction? feedbackAction;
  final bool feedbackManagedByOwner;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: selected,
    child: BlockRow(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      feedbackAction: feedbackAction,
      feedbackManagedByOwner: feedbackManagedByOwner,
      trailing: SizedBox(
        width: 24,
        child: selected
            ? Icon(
                Icons.check_circle_outline,
                color: Theme.of(context).colorScheme.primary,
              )
            : null,
      ),
    ),
  );
}

/// Строка-переход: значок вида, название, что внутри, стрелка.
class BlockLinkRow extends StatelessWidget {
  const BlockLinkRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return BlockRow(
      title: title,
      // All of a navigation row opens its destination. Descriptive text is
      // not a separate expand/collapse control.
      details: subtitle == null ? null : Text(subtitle!),
      onTap: onTap,
      leading: icon == null ? null : Icon(icon, size: 22, color: muted),
      trailing: Icon(Icons.chevron_right, size: 20, color: muted),
    );
  }
}

/// Главная кнопка экрана — одна на экран.
class BlockMainButton extends StatelessWidget {
  const BlockMainButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.feedbackManagedByOwner = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool feedbackManagedByOwner;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(_kGutter, 12, _kGutter, 0),
    child: FilledButton(
      style: FilledButton.styleFrom(
        enableFeedback: feedbackManagedByOwner &&
                ThemeFeedbackScope.maybeOf(context, listen: true) != null
            ? false
            : null,
        minimumSize: const Size.fromHeight(_kMinTouch + 2),
      ),
      onPressed: onPressed,
      child: Text(label, textAlign: TextAlign.center),
    ),
  );
}

/// Кнопка «добавить» под списком.
class BlockAddButton extends StatelessWidget {
  const BlockAddButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(_kGutter, 10, _kGutter, 0),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(_kMinTouch + 2),
          backgroundColor: cs.surfaceContainerHighest,
          foregroundColor: cs.onSurface,
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.add, size: 20),
        label: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
