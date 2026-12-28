import 'package:flutter/material.dart';

/// The existing MonetBox monochrome 36dp icon treatment, shared across
/// Settings, Updates and Routes, without replacing the icon vocabulary.
class ExpressiveGlyphPlate extends StatelessWidget {
  const ExpressiveGlyphPlate(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, size: 21, color: cs.onSurfaceVariant),
      ),
    );
  }
}
