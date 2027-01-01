import 'dart:io';

import 'package:http/http.dart' as http;

typedef ConfirmSubscriptionRedirect = Future<bool> Function(Uri origin);

class SubscriptionRedirectBlocked implements Exception {
  const SubscriptionRedirectBlocked(this.origin);
  final String origin;

  @override
  String toString() =>
      'Subscription redirected to $origin. Refresh manually to approve it.';
}

class SubscriptionRedirectRejected implements Exception {
  const SubscriptionRedirectRejected();

  @override
  String toString() => 'Invalid or unsafe subscription redirect';
}

bool isSubscriptionHttpUri(Uri uri) =>
    (uri.scheme == 'https' || uri.scheme == 'http') &&
    uri.hasAuthority &&
    uri.host.isNotEmpty;

Future<http.Response> getSubscriptionWithRedirects(
  http.Client client,
  Uri original,
  Map<String, String> headers, {
  required Duration timeout,
  required Set<String> trustedOrigins,
  ConfirmSubscriptionRedirect? confirmRedirect,
  void Function()? assertCurrent,
  void Function()? onRedirect,
}) async {
  if (!isSubscriptionHttpUri(original)) {
    throw const HttpException('Invalid subscription URL');
  }
  var target = original.replace(userInfo: '');
  for (var hop = 0; hop <= 5; hop++) {
    assertCurrent?.call();
    final request = http.Request('GET', target)..followRedirects = false;
    request.headers.addAll(headers);
    if (target.origin != original.origin) {
      request.headers.remove('Authorization');
    }
    // Validators identify only the original URI, even on a same-origin
    // redirect. Do not send a server's opaque ETag to a different resource.
    if (hop > 0) {
      request.headers.remove('if-none-match');
      request.headers.remove('if-modified-since');
    }
    final response = await client.send(request).timeout(timeout);
    if (!const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
      return http.Response.fromStream(response).timeout(timeout);
    }

    final location = response.headers['location'];
    await response.stream.listen(null).cancel();
    final reference = location == null ? null : Uri.tryParse(location);
    if (hop == 5 || reference == null || location!.isEmpty) {
      throw const SubscriptionRedirectRejected();
    }
    final next = target.resolveUri(reference);
    if (!isSubscriptionHttpUri(next) ||
        next.userInfo.isNotEmpty ||
        (target.scheme == 'https' && next.scheme != 'https') ||
        (next.scheme != 'https' && next.origin != original.origin)) {
      throw const SubscriptionRedirectRejected();
    }
    if (next.origin != original.origin &&
        !trustedOrigins.contains(next.origin)) {
      if (confirmRedirect == null ||
          !await confirmRedirect(Uri.parse(next.origin))) {
        throw SubscriptionRedirectBlocked(next.origin);
      }
      trustedOrigins.add(next.origin);
    }
    onRedirect?.call();
    target = next;
  }
  throw const SubscriptionRedirectRejected();
}
