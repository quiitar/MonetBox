import 'package:flutter/material.dart';

import '../models/home_design.dart';
import '../ui/theme/client_design.dart';

/// Opt-in two-column navigation group. Only real navigation destinations use
/// it; form fields, switches and custom actions retain their original rows.
class MosaicNavigationGrid extends StatelessWidget {
  const MosaicNavigationGrid({
    super.key,
    required this.children,
    required this.fallback,
  });

  final List<Widget> children;
  final Widget fallback;

  static bool canUse(BuildContext context, double width) =>
      ClientDesign.of(context) == HomeDesign.mosaic &&
      width >= 360 &&
      MediaQuery.textScalerOf(context).scale(16) <= 21;

  static bool inTile(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MosaicTileScope>() != null;

  @override
  Widget build(BuildContext context) {
    if (ClientDesign.of(context) != HomeDesign.mosaic) return fallback;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!canUse(context, constraints.maxWidth) || children.length < 2) {
          return fallback;
        }
        final cs = Theme.of(context).colorScheme;
        Widget card(Widget child, {required bool tile}) => Material(
          color: cs.surfaceContainerLow,
          animationDuration: Duration.zero,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: tile
              ? ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 112),
                  child: _MosaicTileScope(child: child),
                )
              : child,
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < children.length; index += 2) ...[
                if (index > 0) const SizedBox(height: 8),
                if (index + 1 == children.length)
                  card(children[index], tile: false)
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: card(children[index], tile: true)),
                      const SizedBox(width: 8),
                      Expanded(child: card(children[index + 1], tile: true)),
                    ],
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MosaicTileScope extends InheritedWidget {
  const _MosaicTileScope({required super.child});
  @override
  bool updateShouldNotify(covariant _MosaicTileScope oldWidget) => false;
}
