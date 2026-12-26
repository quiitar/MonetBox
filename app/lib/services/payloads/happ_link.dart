import 'request_redirects.dart';

class HappLinkException implements Exception {
  const HappLinkException({this.encrypted = false});
  final bool encrypted;
}

bool isHappLink(String text) => text.toLowerCase().startsWith('happ://');

String parseHappSubscriptionLink(String text) {
  final link = text.trim();
  if (link.toLowerCase().startsWith('happ://crypt')) {
    throw const HappLinkException(encrypted: true);
  }
  const prefix = 'happ://add/';
  if (!link.toLowerCase().startsWith(prefix)) throw const HappLinkException();
  var target = link.substring(prefix.length);
  try {
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(target)) {
      target = Uri.decodeComponent(target);
    }
    final uri = Uri.tryParse(target);
    if (uri == null ||
        !isSubscriptionHttpUri(uri) ||
        target.codeUnits.any((c) => c <= 32 || c == 127)) {
      throw const HappLinkException();
    }
    return target;
  } on ArgumentError {
    throw const HappLinkException();
  } on FormatException {
    throw const HappLinkException();
  }
}
