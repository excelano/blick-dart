// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'pkce.dart';
import 'registration.dart';
import 'token_store.dart';

/// A sign-in or token request failure; [code] is Microsoft's error code or
/// one of `cancelled`, `timeout`, `state_mismatch`, `no_code`,
/// `no_refresh_token`, `malformed_response` and `transportNNN`.
final class OAuthException implements Exception {
  const OAuthException(this.code, [this.description]);

  final String code;
  final String? description;

  @override
  String toString() =>
      'OAuthException: $code${description == null ? '' : ' ($description)'}';
}

String _page(String message, String? returnLink) =>
    '<!doctype html><meta charset="utf-8">'
    '<meta name="viewport" content="width=device-width, initial-scale=1">'
    '<title>Blick</title><p>$message</p>'
    '${returnLink == null ? '' : '<p><a href="$returnLink">Return to Blick</a></p>'
              '<script>location.href = "$returnLink";</script>'}';

/// Signs in through the system browser: PKCE, and a redirect to a free port
/// on localhost that this function listens on at 127.0.0.1. [openBrowser]
/// shows the Microsoft page; completing [cancel] stops the wait. A
/// [loginHint] names the account to sign in and replaces the account picker.
Future<TokenSet> signInInteractive(
  Registration registration, {
  required Future<void> Function(Uri url) openBrowser,
  String? loginHint,
  http.Client? client,
  DateTime Function()? now,
  Duration timeout = const Duration(minutes: 5),
  Future<void>? cancel,
  String? returnLink,
  Future<void> Function()? beforeExchange,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  try {
    final redirectUri = 'http://localhost:${server.port}/';
    final verifier = generatePkceVerifier();
    final state = randomUrlSafe(24);
    final url = registration.authorizeUrl.replace(
      queryParameters: {
        'client_id': registration.clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': graphScopes.join(' '),
        'code_challenge': pkceChallenge(verifier),
        'code_challenge_method': 'S256',
        'state': state,
        if (loginHint != null)
          'login_hint': loginHint
        else
          'prompt': 'select_account',
      },
    );

    final callback = _awaitCallback(server, returnLink).timeout(
      timeout,
      onTimeout: () => throw const OAuthException('timeout'),
    )..ignore();
    await openBrowser(url);
    final params = await Future.any([
      callback,
      if (cancel != null)
        cancel.then<Map<String, String>>(
          (_) => throw const OAuthException('cancelled'),
        ),
    ]);

    if (params['state'] != state) {
      throw const OAuthException('state_mismatch');
    }
    if (params['error'] case final error?) {
      throw OAuthException(error, params['error_description']);
    }
    final code = params['code'] ?? (throw const OAuthException('no_code'));
    await beforeExchange?.call();
    return await requestTokens(registration, client, now, {
      'grant_type': 'authorization_code',
      'code': code,
      'code_verifier': verifier,
      'redirect_uri': redirectUri,
    });
  } finally {
    await server.close(force: true);
  }
}

/// Exchanges [grant] at the registration's token endpoint. A response with
/// no refresh token keeps [previousRefreshToken].
Future<TokenSet> requestTokens(
  Registration registration,
  http.Client? client,
  DateTime Function()? now,
  Map<String, String> grant, {
  String? previousRefreshToken,
}) async {
  final transport = client ?? http.Client();
  try {
    final response = await transport.post(
      registration.tokenUrl,
      body: {
        ...grant,
        'client_id': registration.clientId,
        'scope': graphScopes.join(' '),
      },
    );
    final body = _jsonObjectOrNull(response.body);
    if (response.statusCode != 200 || body == null) {
      throw OAuthException(
        body?['error'] as String? ?? 'transport${response.statusCode}',
        body?['error_description'] as String?,
      );
    }
    final accessToken = body['access_token'];
    final expiresIn = body['expires_in'];
    if (accessToken is! String || expiresIn is! num) {
      throw const OAuthException('malformed_response');
    }
    final refresh =
        body['refresh_token'] as String? ??
        previousRefreshToken ??
        (throw const OAuthException('no_refresh_token'));
    final issued = (now ?? DateTime.now)().toUtc();
    return TokenSet(
      accessToken: accessToken,
      refreshToken: refresh,
      expiresAt: issued.add(Duration(seconds: expiresIn.toInt())),
      idToken: body['id_token'] as String?,
    );
  } finally {
    if (client == null) transport.close();
  }
}

Map<String, Object?>? _jsonObjectOrNull(String body) {
  try {
    return jsonDecode(body) as Map<String, Object?>?;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

/// The query of the first request to reach [server] that carries a code or
/// an error; anything else, such as a favicon request, gets a 404.
Future<Map<String, String>> _awaitCallback(
  HttpServer server,
  String? returnLink,
) async {
  await for (final request in server) {
    final params = request.uri.queryParameters;
    if (!params.containsKey('code') && !params.containsKey('error')) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      continue;
    }
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.html
      ..write(
        _page(
          params.containsKey('error')
              ? 'Sign-in failed. Return to Blick for details.'
              : 'Signed in to Blick. You can close this tab.',
          returnLink,
        ),
      );
    await request.response.close();
    return params;
  }
  throw const OAuthException('no_callback');
}
