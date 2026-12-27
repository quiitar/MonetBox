import 'package:flutter/material.dart';

import 'expressive_theme_extension.dart';

/// The provider/editor supplies a cached MemoryImage made only from the
/// already verified, canonical local theme PNG. A structural descriptor alone
/// is not trusted media. Never attach a network image or decode JSON here.
class ThemeBackgroundSurface extends StatelessWidget {
  const ThemeBackgroundSurface({super.key, required this.child, this.image});

  final Widget child;
  final ImageProvider<Object>? image;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final opacity = ExpressiveThemeExtension.of(
      context,
    ).safeBackdropOpacity(theme.colorScheme);
    final asset = image;
    final insets = MediaQuery.maybeViewPaddingOf(context) ?? EdgeInsets.zero;
    // Intentionally reject file/network providers. Only the independent
    // bounded local media validation path may produce the memory image.
    final active = asset is MemoryImage && opacity > 0;
    // Keep the exact same ancestry for Navigator/preview content when a
    // profile is applied, changed or cleared. Only the paint sibling and
    // inherited scaffold background change; controllers are not remounted.
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            // Reach edge to edge within the app, never behind status or
            // navigation indicators that need the opaque theme surface.
            left: insets.left,
            top: insets.top,
            right: insets.right,
            bottom: insets.bottom,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: active
                      ? Image(
                          image: asset,
                          fit: BoxFit.cover,
                          opacity: AlwaysStoppedAnimation<double>(opacity),
                          excludeFromSemantics: true,
                          filterQuality: FilterQuality.low,
                          errorBuilder: (context, error, stack) =>
                              const SizedBox.shrink(),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Theme(
            // An image decoder failure still leaves the opaque base above;
            // transparent scaffolds only exist inside this verified wrapper.
            data: active
                ? theme.copyWith(scaffoldBackgroundColor: Colors.transparent)
                : theme,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Convenient compatibility spelling for the shared studio specimen.
typedef ThemeBackdrop = ThemeBackgroundSurface;
