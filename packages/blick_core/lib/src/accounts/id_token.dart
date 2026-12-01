// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

/// The identity claims of an ID token. The token came straight from the
/// token endpoint over TLS, so its signature is not checked.
final class IdTokenClaims {
  const IdTokenClaims({
    required this.tenantId,
    required this.objectId,
    required this.address,
    required this.name,
  });

  final String tenantId;
  final String objectId;
  final String address;
  final String name;

  /// The claims of [idToken], or null when it is absent, malformed or lacks
  /// `tid` or `oid`.
  static IdTokenClaims? parse(String? idToken) {
    final parts = idToken?.split('.');
    if (parts == null || parts.length != 3) return null;
    final Object? payload;
    try {
      payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
    } on FormatException {
      return null;
    }
    if (payload is! Map<String, Object?>) return null;
    final tenantId = payload['tid'], objectId = payload['oid'];
    if (tenantId is! String || objectId is! String) return null;
    return IdTokenClaims(
      tenantId: tenantId,
      objectId: objectId,
      address: _firstString(payload, ['preferred_username', 'email', 'upn']),
      name: _firstString(payload, ['name']),
    );
  }

  static String _firstString(Map<String, Object?> payload, List<String> keys) {
    for (final key in keys) {
      final value = payload[key];
      if (value is String) return value;
    }
    return '';
  }
}
