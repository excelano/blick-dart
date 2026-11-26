// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../platform/browser.dart';
import 'settings.dart';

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
  other,
}

class SessionError {
  SessionError(this.problem, [this.detail]);

  final SessionProblem problem;

  /// The raw message behind an unclassified problem.
  final String? detail;
}

class Session extends ChangeNotifier {
  Session({
    required this.settings,
    required this.tokenStore,
    required this.openBrowser,
  }) {
    auth = AuthSession(settings.registration, tokenStore);
  }

  final Settings settings;
  final TokenStore tokenStore;
  final Future<void> Function(Uri url) openBrowser;
  Completer<void>? _cancel;

  late AuthSession auth;
  SessionState state = SessionState.signedOut;
  SessionError? error;

  /// Takes the signed-in state from the stored tokens; storage that cannot
  /// be read leaves the app signed out, and an unreadable entry is cleared.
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
      final tokens = await signInInteractive(
        settings.registration,
        openBrowser: openBrowser,
        cancel: cancel.future,
      );
      if (!identical(_cancel, cancel)) return;
      await tokenStore.write(tokens);
      if (!identical(_cancel, cancel)) return;
      _update(SessionState.signedIn);
    } on Object catch (e) {
      if (!identical(_cancel, cancel)) return;
      _update(SessionState.signedOut, _problemFor(e));
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  void cancelSignIn() {
    _cancel?.complete();
  }

  Future<void> signOut() async {
    await auth.signOut();
    _update(SessionState.signedOut);
  }

  Future<void> applyRegistration(String clientId, String tenantId) async {
    cancelSignIn();
    _cancel = null;
    settings
      ..customClientId = clientId.trim()
      ..customTenantId = tenantId.trim();
    await signOut();
    auth = AuthSession(settings.registration, tokenStore);
    notifyListeners();
  }

  Future<void> resetRegistration() => applyRegistration('', '');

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

  SessionError? _problemFor(Object e) {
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

  void _update(SessionState next, [SessionError? problem]) {
    state = next;
    error = problem;
    notifyListeners();
  }
}
