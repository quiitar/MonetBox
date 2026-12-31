import 'package:flutter/material.dart';

import '../../models/home_design.dart';
import '../../ui/theme/client_design.dart';

/// The existing MonetBox monochrome 36dp icon treatment, shared across
/// Settings, Updates and Routes, without replacing the icon vocabulary.
class ExpressiveGlyphPlate extends StatelessWidget {
  const ExpressiveGlyphPlate(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final design = ClientDesign.of(context);
    final radius = switch (design) {
      HomeDesign.editorial => BorderRadius.circular(7),
      HomeDesign.instrument => BorderRadius.circular(10),
      HomeDesign.mosaic => const BorderRadiusDirectional.only(
        topStart: Radius.circular(15),
        topEnd: Radius.circular(8),
        bottomStart: Radius.circular(8),
        bottomEnd: Radius.circular(15),
      ),
      _ => BorderRadius.circular(14),
    };
    return ExcludeSemantics(
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: radius,
          border: design == HomeDesign.instrument
              ? Border.all(color: cs.outlineVariant)
              : null,
        ),
        child: Icon(icon, size: 21, color: cs.onSurfaceVariant),
      ),
    );
  }
}
