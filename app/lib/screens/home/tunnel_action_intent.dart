import '../../controllers/home_controller.dart';
import '../../models/home_state.dart';

/// Lifetime-scoped intent for a modal or an asynchronous UI preparation.
/// Any observed transition invalidates it permanently, even if the native
/// state returns to the original status before Flutter renders another frame.
class TunnelActionIntent {
  TunnelActionIntent(this._controller, HomeState displayed)
    : _status = displayed.tunnel,
      _lastSince = displayed.connectedSince {
    final current = _controller.state;
    _invalid =
        current.tunnel != _status || current.connectedSince != _lastSince;
    _controller.addListener(_observe);
  }

  final HomeController _controller;
  final TunnelStatus _status;
  DateTime? _lastSince;
  bool _invalid = false;

  void _observe() {
    final current = _controller.state;
    if (current.tunnel != _status) _invalid = true;
    // Native uptime may correct the time of the same connected session;
    // only a tunnel transition invalidates its epoch.
    _lastSince = current.connectedSince;
  }

  bool get isCurrent {
    final current = _controller.state;
    return !_invalid &&
        current.tunnel == _status &&
        current.connectedSince == _lastSince &&
        !current.busy;
  }

  bool get canReconnect => isCurrent && _status.isUp;
  bool get canConnect =>
      isCurrent &&
      switch (_status) {
        TunnelStatus.disconnected ||
        TunnelStatus.revoked ||
        TunnelStatus.error => true,
        _ => false,
      };

  void dispose() => _controller.removeListener(_observe);
}
