// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import 'package:blick_core/blick_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the token set in the platform's secret store as one entry. The JSON
/// is stored base64url-encoded: on Linux, a value containing a double quote
/// was lost on write (flutter_secure_storage_linux 3.0.3, measured
/// 2026-11-22 in Unitempo).
class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._storage = const FlutterSecureStorage()]);

  static const key = 'blick.tokens';

  final FlutterSecureStorage _storage;

  @override
  Future<TokenSet?> read() async {
    final stored = await _storage.read(key: key);
    if (stored == null) return null;
    final json = jsonDecode(utf8.decode(base64Url.decode(stored)));
    return TokenSet.fromJson((json as Map).cast<String, Object?>());
  }

  @override
  Future<void> write(TokenSet tokens) => _storage.write(
    key: key,
    value: base64Url.encode(utf8.encode(jsonEncode(tokens.toJson()))),
  );

  @override
  Future<void> clear() => _storage.delete(key: key);
}
