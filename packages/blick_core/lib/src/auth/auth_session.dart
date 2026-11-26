// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:http/http.dart' as http;

import 'oauth.dart';
import 'registration.dart';
import 'token_store.dart';

/// Thrown when the user has to sign in again: no stored tokens, or Microsoft
/// no longer honours the refresh token.
final class SignInRequired implements Exception {
  const SignInRequired();

  @override
  String toString() => 'SignInRequired';
}

/// Hands out a valid access token for the stored account, refreshing it when
/// fewer than five minutes remain; concurrent callers share one refresh.
class AuthSession {
  AuthSession(
    this._registration,
    this._store, {
    http.Client? client,
    DateTime Function()? now,
  }) : _client = client,
       _now = now ?? DateTime.now;

  final Registration _registration;
  final TokenStore _store;
  final http.Client? _client;
  final DateTime Function() _now;
  Future<TokenSet>? _refreshing;

  Future<bool> get isSignedIn async => await _store.read() != null;

  Future<String> accessToken() async {
    final tokens = await _store.read() ?? (throw const SignInRequired());
    final renewAfter = tokens.expiresAt.subtract(const Duration(minutes: 5));
    if (_now().toUtc().isBefore(renewAfter)) return tokens.accessToken;
    _refreshing ??= _refresh(tokens).whenComplete(() => _refreshing = null);
    return (await _refreshing!).accessToken;
  }

  Future<void> signOut() => _store.clear();

  Future<TokenSet> _refresh(TokenSet tokens) async {
    try {
      final fresh = await requestTokens(_registration, _client, _now, {
        'grant_type': 'refresh_token',
        'refresh_token': tokens.refreshToken,
      }, previousRefreshToken: tokens.refreshToken);
      await _store.write(fresh);
      return fresh;
    } on OAuthException catch (e) {
      if (e.code != 'invalid_grant') rethrow;
      await _store.clear();
      throw const SignInRequired();
    }
  }
}
