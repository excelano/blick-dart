// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../platform/browser.dart';

enum SessionState { signedOut, signingIn, signedIn }

enum SessionProblem {
  timedOut,
  accessDenied,
  sessionExpired,
  redirectNotRegistered,
  applicationNotFound,
  network,
  browserUnavailable,
  storage,
  wrongAccount,
  alreadyAdded,
  noIdentity,
  other,
}

typedef SignIn = Future<TokenSet> Function(
  Registration registration, {
  required Future<void> Function(Uri url) openBrowser,
  String? loginHint,
  Future<void>? cancel,
});

class SessionError {
  SessionError(this.problem, [this.detail]);

  final SessionProblem problem;

  /// The raw message behind an unclassified problem.
  final String? detail;
}

GraphApi graphFor(Session session) => GraphApi(
  GraphHttp(session.auth.accessToken),
  clientId: session.account.registration.clientId,
  token: session.auth.accessToken,
);

class Session extends ChangeNotifier {
  Session({
    required this.account,
    required this.tokenStore,
    required this.openBrowser,
    SignIn signIn = signInInteractive,
  }) : _interactiveSignIn = signIn,
       auth = AuthSession(account.registration, tokenStore);

  final Account account;
  final TokenStore tokenStore;
  final Future<void> Function(Uri url) openBrowser;
  final SignIn _interactiveSignIn;
  Completer<void>? _cancel;

  final AuthSession auth;
  SessionState state = SessionState.signedOut;
  SessionError? error;

  /// Takes the signed-in state from the stored tokens; storage that cannot
  /// be read leaves the account signed out, and an unreadable entry is cleared.
  Future<void> restore() async {
    try {
      if (await auth.isSignedIn) _update(SessionState.signedIn);
    } on Object catch (e) {
      if (e is FormatException || e is TypeError) await _clearQuietly();
      _update(SessionState.signedOut, SessionError(SessionProblem.storage));
    }
  }

  Future<void> signIn() async {
    if (state == SessionState.signingIn) return;
    final cancel = _cancel = Completer<void>();
    _update(SessionState.signingIn);
    try {
      final tokens = await _interactiveSignIn(
        account.registration,
        openBrowser: openBrowser,
        loginHint: account.address,
        cancel: cancel.future,
      );
      if (!identical(_cancel, cancel)) return;
      final claims = IdTokenClaims.parse(tokens.idToken);
      if (claims == null || !account.isIdentity(claims)) {
        _update(
          SessionState.signedOut,
          SessionError(
            claims == null
                ? SessionProblem.noIdentity
                : SessionProblem.wrongAccount,
          ),
        );
        return;
      }
      await tokenStore.write(tokens);
      if (!identical(_cancel, cancel)) return;
      _update(SessionState.signedIn);
    } on Object catch (e) {
      if (!identical(_cancel, cancel)) return;
      _update(SessionState.signedOut, sessionErrorFor(e));
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  void cancelSignIn() {
    _cancel?.complete();
  }

  void signInRequired() => _update(
    SessionState.signedOut,
    SessionError(SessionProblem.sessionExpired),
  );

  Future<void> _clearQuietly() async {
    try {
      await tokenStore.clear();
    } on Object {
      return;
    }
  }

  void _update(SessionState next, [SessionError? problem]) {
    state = next;
    error = problem;
    notifyListeners();
  }
}

SessionError? sessionErrorFor(Object e) {
  if (e is OAuthException) {
    final description = e.description ?? '';
    if (e.code == 'cancelled') return null;
    if (description.contains('AADSTS50011')) {
      return SessionError(SessionProblem.redirectNotRegistered);
    }
    if (description.contains('AADSTS700016')) {
      return SessionError(SessionProblem.applicationNotFound);
    }
    return switch (e.code) {
      'timeout' => SessionError(SessionProblem.timedOut),
      'access_denied' ||
      'consent_required' ||
      'interaction_required' => SessionError(SessionProblem.accessDenied),
      'invalid_grant' => SessionError(SessionProblem.sessionExpired),
      _ => SessionError(SessionProblem.other, e.description ?? e.code),
    };
  }
  return switch (e) {
    BrowserUnavailable() => SessionError(SessionProblem.browserUnavailable),
    SocketException() ||
    http.ClientException() => SessionError(SessionProblem.network),
    _ => SessionError(SessionProblem.other, '$e'),
  };
}
