import 'dart:async';

import 'package:flutter/services.dart';

import '../vpn/platform_channels.dart';

/// The native queue owns the URL. This signal only wakes the active home.
class UiLaunchSignals {
  UiLaunchSignals._() {
    const MethodChannel(PlatformChannels.uiLaunch).setMethodCallHandler((
      call,
    ) async {
      if (call.method == 'pendingLink') _links.add(null);
    });
  }

  static final instance = UiLaunchSignals._();
  final _links = StreamController<void>.broadcast();
  Stream<void> get links => _links.stream;
}
