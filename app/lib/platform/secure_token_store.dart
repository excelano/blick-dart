// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import 'package:blick_core/blick_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps one account's token set in the platform's secret store as one entry.
/// The JSON is stored base64url-encoded because the Linux plugin loses values
/// that contain a double quote.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore({
    required this.key,
    this.storage = const FlutterSecureStorage(),
  });

  static String keyFor(String accountId) => 'blick.tokens.$accountId';

  /// The entry the app used before it had accounts.
  static const legacyKey = 'blick.tokens';

  final String key;
  final FlutterSecureStorage storage;

  @override
  Future<TokenSet?> read() async {
    final stored = await storage.read(key: key);
    if (stored == null) return null;
    final json = jsonDecode(utf8.decode(base64Url.decode(stored)));
    return TokenSet.fromJson((json as Map).cast<String, Object?>());
  }

  @override
  Future<void> write(TokenSet tokens) => storage.write(
    key: key,
    value: base64Url.encode(utf8.encode(jsonEncode(tokens.toJson()))),
  );

  @override
  Future<void> clear() => storage.delete(key: key);
}
