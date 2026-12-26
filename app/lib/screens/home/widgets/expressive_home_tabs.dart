import 'package:flutter/material.dart';

import '../../../services/ai_chat/chat_controller.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../widgets/double_back_to_exit.dart';
import 'unread_chat_badge.dart';

/// The sole top-level navigator. [IndexedStack] retains the import form and
/// scroll positions without exposing inactive routes to focus or tickers.
class ExpressiveHomeTabs extends StatefulWidget {
  const ExpressiveHomeTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.pages,
    this.chat,
  }) : assert(pages.length == 3),
       assert(selectedIndex >= 0 && selectedIndex < 3);

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final List<Widget> pages;
  final AiChatController? chat;

  @override
  State<ExpressiveHomeTabs> createState() => _ExpressiveHomeTabsState();
}

class _ExpressiveHomeTabsState extends State<ExpressiveHomeTabs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _transition = AnimationController(
    vsync: this,
    value: 1,
  );
  double _direction = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExpressiveMotion.reduce(context)) _transition.value = 1;
  }

  @override
  void didUpdateWidget(ExpressiveHomeTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    if (ExpressiveMotion.reduce(context)) {
      _transition.value = 1;
      return;
    }
    _direction = widget.selectedIndex > oldWidget.selectedIndex ? 1 : -1;
    _transition
      ..duration = ExpressiveMotion.spatial
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.selectedIndex;
    final rtl = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return DoubleBackToExit(
      enabled: index == 0,
      builder: (context, _) => PopScope<Object?>(
        canPop: index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && index != 0) widget.onSelect(0);
        },
        child: Scaffold(
          body: AnimatedBuilder(
            animation: _transition,
            child: IndexedStack(
              sizing: StackFit.expand,
              index: index,
              children: [
                for (var i = 0; i < 3; i++)
                  ExcludeFocus(
                    excluding: i != index,
                    child: TickerMode(
                      enabled: i == index,
                      child: widget.pages[i],
                    ),
                  ),
              ],
            ),
            builder: (context, child) {
              final progress = ExpressiveMotion.effectsCurve.transform(
                _transition.value,
              );
              final spatial = ExpressiveMotion.spatialCurve.transform(
                _transition.value,
              );
              return Opacity(
                opacity: .38 + .62 * progress,
                child: Transform.translate(
                  offset: Offset(rtl * _direction * (1 - spatial) * 18, 0),
                  child: child,
                ),
              );
            },
          ),
          bottomNavigationBar: _ExpressiveBottomDock(
            index: index,
            onSelect: widget.onSelect,
            chat: widget.chat,
          ),
        ),
      ),
    );
  }
}

class _ExpressiveBottomDock extends StatelessWidget {
  const _ExpressiveBottomDock({
    required this.index,
    required this.onSelect,
    this.chat,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final AiChatController? chat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tabs = [
      (getLocalText.s('Home'), Icons.home_outlined, Icons.home_rounded),
      (getLocalText.s('Servers'), Icons.dns_outlined, Icons.dns_rounded),
      (
        getLocalText.s('Settings'),
        Icons.settings_outlined,
        Icons.settings_rounded,
      ),
    ];
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.spatial,
    );
    return Material(
      color: cs.surface,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Material(
          color: cs.surfaceContainer,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Stack(
              children: [
                Positioned.fill(
                  top: 2,
                  child: LayoutBuilder(
                    builder: (context, limits) {
                      final width = limits.maxWidth / tabs.length;
                      final iconPillWidth = width < 68 ? width : 68.0;
                      return Stack(
                        children: [
                          AnimatedPositionedDirectional(
                            duration: duration,
                            curve: ExpressiveMotion.spatialCurve,
                            top: 0,
                            start: width * index + (width - iconPillWidth) / 2,
                            width: iconPillWidth,
                            height: 34,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: cs.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: tabs[i].$1,
                          selected: i == index,
                          child: InkWell(
                            key: ValueKey('home-tab-$i'),
                            borderRadius: BorderRadius.circular(28),
                            onTap: () => onSelect(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 4,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    height: 30,
                                    child: Center(
                                      child: _destinationIcon(
                                        i,
                                        tabs[i].$2,
                                        tabs[i].$3,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ExcludeSemantics(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        tabs[i].$1,
                                        maxLines: 1,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: i == index
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: i == index
                                                  ? cs.onSurface
                                                  : cs.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _destinationIcon(int destination, IconData inactive, IconData active) {
    final selected = index == destination;
    final icon = _TabIcon(
      selected: selected,
      icon: selected ? active : inactive,
    );
    return destination == 2 ? UnreadChatBadge(chat: chat, child: icon) : icon;
  }
}

class _TabIcon extends StatefulWidget {
  const _TabIcon({required this.selected, required this.icon});

  final bool selected;
  final IconData icon;

  @override
  State<_TabIcon> createState() => _TabIconState();
}

class _TabIconState extends State<_TabIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  @override
  void didUpdateWidget(_TabIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected &&
        !oldWidget.selected &&
        !ExpressiveMotion.reduce(context)) {
      _pulse.value = .88;
      ExpressiveMotion.move(_pulse, 1, reduceMotion: false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExpressiveMotion.reduce(context)) _pulse.value = 1;
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ScaleTransition(
      scale: _pulse,
      child: Icon(
        widget.icon,
        color: widget.selected ? cs.onSecondaryContainer : cs.onSurfaceVariant,
        size: 23,
      ),
    );
  }
}
