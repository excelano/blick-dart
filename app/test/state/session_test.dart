// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/browser.dart';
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

  test('signInRequired signs out with the session-expired problem', () async {
    await session.restore();
    session.signInRequired();
    expect(session.state, SessionState.signedOut);
    expect(session.error!.problem, SessionProblem.sessionExpired);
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
      openBrowser: (_) async => throw const BrowserUnavailable(),
    );
    await failing.signIn();
    expect(failing.state, SessionState.signedOut);
    expect(failing.error!.problem, SessionProblem.browserUnavailable);
  });

  test('a stale sign-in does not disturb the one that replaced it', () async {
    final racing = Session(
      settings: settings,
      tokenStore: MemoryTokenStore(),
      openBrowser: (_) async {},
    );
    final first = racing.signIn();
    await Future<void>.delayed(Duration.zero);
    await racing.applyRegistration('c', 't');
    final second = racing.signIn();
    await first;
    expect(racing.state, SessionState.signingIn);
    racing.cancelSignIn();
    await second;
    expect(racing.state, SessionState.signedOut);
    expect(racing.error, isNull);
  });

  test('unreadable storage leaves the app signed out and is cleared', () async {
    final broken = _BrokenStore(const FormatException('bad'));
    final restoring = Session(
      settings: settings,
      tokenStore: broken,
      openBrowser: (_) async {},
    );
    await restoring.restore();
    expect(restoring.state, SessionState.signedOut);
    expect(restoring.error!.problem, SessionProblem.storage);
    expect(broken.cleared, true);
  });

  test('a missing secret service leaves the app signed out', () async {
    final restoring = Session(
      settings: settings,
      tokenStore: _BrokenStore(StateError('no keyring')),
      openBrowser: (_) async {},
    );
    await restoring.restore();
    expect(restoring.state, SessionState.signedOut);
    expect(restoring.error!.problem, SessionProblem.storage);
  });
}

class _BrokenStore implements TokenStore {
  _BrokenStore(this.failure);

  final Object failure;
  bool cleared = false;

  @override
  Future<TokenSet?> read() async => throw failure;

  @override
  Future<void> write(TokenSet tokens) async {}

  @override
  Future<void> clear() async => cleared = true;
}
