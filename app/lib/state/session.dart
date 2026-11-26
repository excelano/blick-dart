// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

import 'settings.dart';

enum SessionState { signedOut, signingIn, signedIn }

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
  String? error;

  /// Takes the signed-in state from the stored tokens.
  Future<void> restore() async {
    if (await auth.isSignedIn) _update(SessionState.signedIn);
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
      await tokenStore.write(tokens);
      _update(SessionState.signedIn);
    } on OAuthException catch (e) {
      _update(
        SessionState.signedOut,
        e.code == 'cancelled' ? null : (e.description ?? e.code),
      );
    } on Object catch (e) {
      _update(SessionState.signedOut, '$e');
    } finally {
      _cancel = null;
    }
  }

  void cancelSignIn() => _cancel?.complete();

  Future<void> signOut() async {
    await auth.signOut();
    _update(SessionState.signedOut);
  }

  Future<void> applyRegistration(String clientId, String tenantId) async {
    cancelSignIn();
    settings
      ..customClientId = clientId.trim()
      ..customTenantId = tenantId.trim();
    await signOut();
    auth = AuthSession(settings.registration, tokenStore);
    notifyListeners();
  }

  Future<void> resetRegistration() => applyRegistration('', '');

  void signInRequired(String message) =>
      _update(SessionState.signedOut, message);

  void _update(SessionState next, [String? message]) {
    state = next;
    error = message;
    notifyListeners();
  }
}
