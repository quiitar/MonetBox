import 'dart:async';

/// Native consent lifecycle for the currently pending start. [closed] is
/// sticky until the next start request, so even consent granted just before
/// the first timeout is distinguishable from a service-only start.
enum VpnConsentState { none, open, closed }

/// Wait for the one native start request, not repeated starts. Reading the
/// system VPN consent dialog is not service startup time. Allow one normal
/// response window after the dialog closes, even if it closed before the
/// first status poll. A service-only start retains its original timeout.
Future<bool> waitForVpnStartReply(
  Future<bool?> reply, {
  required Duration timeout,
  required Future<VpnConsentState> Function() consentState,
  required void Function() onTimeout,
}) async {
  var consentWasOpen = false;
  var graceGranted = false;
  while (true) {
    try {
      return await reply.timeout(timeout) ?? false;
    } on TimeoutException {
      final state = await consentState();
      if (state == VpnConsentState.open) {
        consentWasOpen = true;
        graceGranted = false;
        continue;
      }
      if (!graceGranted &&
          (state == VpnConsentState.closed || consentWasOpen)) {
        graceGranted = true;
        continue;
      }
      onTimeout();
      return false;
    }
  }
}
