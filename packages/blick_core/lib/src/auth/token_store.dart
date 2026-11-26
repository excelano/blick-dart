// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

final class TokenSet {
  const TokenSet({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.idToken,
  });

  factory TokenSet.fromJson(Map<String, Object?> json) => TokenSet(
    accessToken: json['accessToken']! as String,
    refreshToken: json['refreshToken']! as String,
    expiresAt: DateTime.parse(json['expiresAt']! as String),
    idToken: json['idToken'] as String?,
  );

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String? idToken;

  Map<String, Object?> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'idToken': ?idToken,
  };
}

abstract interface class TokenStore {
  Future<TokenSet?> read();
  Future<void> write(TokenSet tokens);
  Future<void> clear();
}

final class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this._tokens]);

  TokenSet? _tokens;

  @override
  Future<TokenSet?> read() async => _tokens;

  @override
  Future<void> write(TokenSet tokens) async => _tokens = tokens;

  @override
  Future<void> clear() async => _tokens = null;
}
