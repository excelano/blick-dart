// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:flutter_test/flutter_test.dart';

final _tokens = TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2030),
);

void main() {
  late Settings settings;
  late MemoryTokenStore tokens;
  late Session session;

  setUp(() {
    settings = Settings(MemoryKeyValueStore());
    tokens = MemoryTokenStore(_tokens);
    session = Session(
      settings: settings,
      tokenStore: tokens,
      openBrowser: (_) async {},
    );
  });

  test('restore takes the state from the stored tokens', () async {
    expect(session.state, SessionState.signedOut);
    await session.restore();
    expect(session.state, SessionState.signedIn);
  });

  test('applyRegistration saves, signs out and rebuilds', () async {
    await session.restore();
    final before = session.auth;
    await session.applyRegistration(' my-client ', 'my-tenant');
    expect(settings.customClientId, 'my-client');
    expect(settings.customTenantId, 'my-tenant');
    expect(session.state, SessionState.signedOut);
    expect(await tokens.read(), isNull);
    expect(session.auth, isNot(same(before)));
  });

  test('resetRegistration returns to the published registration', () async {
    await session.applyRegistration('x', 'y');
    await session.resetRegistration();
    expect(settings.registration.isPublished, true);
  });

  test('signInRequired signs out with the message', () async {
    await session.restore();
    session.signInRequired('Sign in again.');
    expect(session.state, SessionState.signedOut);
    expect(session.error, 'Sign in again.');
  });

  test('cancelling a sign-in returns to signed out without an error', () async {
    final opened = Completer<void>();
    final cancelling = Session(
      settings: settings,
      tokenStore: MemoryTokenStore(),
      openBrowser: (_) async => opened.complete(),
    );
    final done = cancelling.signIn();
    expect(cancelling.state, SessionState.signingIn);
    await opened.future;
    cancelling.cancelSignIn();
    await done;
    expect(cancelling.state, SessionState.signedOut);
    expect(cancelling.error, isNull);
  });

  test('a browser that cannot open reports the error', () async {
    final failing = Session(
      settings: settings,
      tokenStore: MemoryTokenStore(),
      openBrowser: (_) async => throw StateError('no browser'),
    );
    await failing.signIn();
    expect(failing.state, SessionState.signedOut);
    expect(failing.error, contains('no browser'));
  });
}
