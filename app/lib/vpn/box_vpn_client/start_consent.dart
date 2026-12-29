import 'dart:async';

/// Wait for the one native start request, not repeated starts. Reading the
/// system VPN consent dialog is not service startup time. If consent was
/// observed, allow one normal response window after the dialog closes.
Future<bool> waitForVpnStartReply(
  Future<bool?> reply, {
  required Duration timeout,
  required Future<bool> Function() consentOpen,
  required void Function() onTimeout,
}) async {
  var consentWasOpen = false;
  while (true) {
    try {
      return await reply.timeout(timeout) ?? false;
    } on TimeoutException {
      final open = await consentOpen();
      if (open || consentWasOpen) {
        consentWasOpen = open;
        continue;
      }
      onTimeout();
      return false;
    }
  }
}
