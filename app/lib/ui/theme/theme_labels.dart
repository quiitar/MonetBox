import 'package:flutter/material.dart';

import '../../models/theme_personalization.dart';
import 'expressive_theme_extension.dart';

/// Cosmetic alias beside a visible canonical action. The canonical action
/// remains owned by the real control and is the only announced action.
class ThemeAliasCaption extends StatelessWidget {
  const ThemeAliasCaption({
    super.key,
    required this.canonical,
    required this.id,
    this.style,
  });

  final String canonical;
  final ThemeLabelId id;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    assert(id.requiresVisibleCanonical);
    if (!id.requiresVisibleCanonical) return const SizedBox.shrink();
    final alias = ExpressiveThemeExtension.of(
      context,
    ).labelOverride(context, id);
    if (alias == null || alias == canonical) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!ExpressiveThemeExtension.labelFits(
          context,
          alias,
          style,
          constraints.maxWidth,
          maxLines: 2,
        )) {
          return const SizedBox.shrink();
        }
        return ExcludeSemantics(
          child: Text(alias, style: style, textAlign: TextAlign.center),
        );
      },
    );
  }
}

/// The same label rendering is available to actual ordinary Source actions
/// and the safe, fake-data Studio specimen. No raw string can replace the
/// canonical verb, status, consent text or semantic callback.
class ThemeActionLabel extends StatelessWidget {
  const ThemeActionLabel({
    super.key,
    required this.canonical,
    required this.id,
    this.style,
  });

  final String canonical;
  final ThemeLabelId id;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(canonical, style: style, textAlign: TextAlign.center),
      ThemeAliasCaption(canonical: canonical, id: id, style: style),
    ],
  );
}
