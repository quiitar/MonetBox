import 'dart:async';

import 'package:flutter/material.dart';

import '../services/l10n/locale_controller.dart';

/// Задача 583 — выход с главного экрана по двойному нажатию «назад».
///
/// Первое нажатие показывает «Press back again to exit» и на [window]
/// разрешает выход; второе в этом окне уходит системе, и приложение
/// закрывается, как раньше. После окна нажатие снова считается первым.
///
/// `PopScope.canPop` управляется состоянием: пока выход не разрешён, система
/// знает, что «назад» обрабатывает приложение, и предиктивный жест Android 13+
/// не показывает анимацию закрытия.
///
/// Боковое меню — не отдельный маршрут, а запись истории текущего: при
/// `canPop: false` «назад» его бы не закрыл. Поэтому, пока меню открыто,
/// `canPop` истинно, и «назад» закрывает меню без сообщения. Состояние меню
/// приходит через `onDrawerChanged` из [builder] (его отдают в
/// `Scaffold.onDrawerChanged`). Диалоги, листы, выпадающие списки и экраны
/// поверх — свои маршруты: «назад» до этого экрана не доходит.
class DoubleBackToExit extends StatefulWidget {
  const DoubleBackToExit({
    super.key,
    required this.builder,
    this.enabled = true,
    this.window = const Duration(seconds: 2),
  });

  final Widget Function(
    BuildContext context,
    ValueChanged<bool> onDrawerChanged,
  )
  builder;

  /// Окно второго нажатия; столько же держится сообщение.
  final Duration window;
  final bool enabled;

  @override
  State<DoubleBackToExit> createState() => _DoubleBackToExitState();
}

class _DoubleBackToExitState extends State<DoubleBackToExit> {
  bool _drawerOpen = false;
  bool _armed = false;
  Timer? _disarm;
  VoidCallback? _closeExitHint;

  void _dismissExitHint() {
    final close = _closeExitHint;
    _closeExitHint = null;
    if (close != null) {
      // The tab can change during build. Closing a ScaffoldMessenger
      // feature is a mutation, so defer until its current build is done.
      WidgetsBinding.instance.addPostFrameCallback((_) => close());
    }
  }

  @override
  void didUpdateWidget(DoubleBackToExit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _disarm?.cancel();
      _armed = false;
      _dismissExitHint();
    }
  }

  @override
  void dispose() {
    _disarm?.cancel();
    _dismissExitHint();
    super.dispose();
  }

  void _onDrawerChanged(bool open) {
    if (open == _drawerOpen || !mounted) return;
    setState(() => _drawerOpen = open);
  }

  void _onBack(bool didPop, Object? _) {
    // didPop — закрылось меню (запись истории маршрута): сообщения нет.
    if (!widget.enabled || didPop || _drawerOpen) return;
    _disarm?.cancel();
    setState(() => _armed = true);
    _dismissExitHint();
    _disarm = Timer(widget.window, () {
      if (mounted) {
        setState(() => _armed = false);
        _dismissExitHint();
      }
    });
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final message = getLocalText.s("Press back again to exit");
    late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> hint;
    BuildContext? shownContext;
    var closed = false;
    var closing = false;
    void closeIfShown() {
      // close() requires this feature to be the CURRENT snack bar. If
      // it is still queued, its own Builder will close it on arrival,
      // never dismiss an unrelated message that happens to be visible.
      if (!closed && !closing && shownContext?.mounted == true) {
        closing = true;
        hint.close();
      }
    }

    hint = messenger.showSnackBar(
      SnackBar(
        content: Builder(
          builder: (hintContext) {
            shownContext = hintContext;
            if (!identical(_closeExitHint, closeIfShown)) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => closeIfShown(),
              );
            }
            return Text(message);
          },
        ),
        duration: widget.window,
      ),
    );
    _closeExitHint = closeIfShown;
    unawaited(
      hint.closed.then((_) {
        closed = true;
        if (identical(_closeExitHint, closeIfShown)) _closeExitHint = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !widget.enabled || _drawerOpen || _armed,
      onPopInvokedWithResult: _onBack,
      child: widget.builder(context, _onDrawerChanged),
    );
  }
}
