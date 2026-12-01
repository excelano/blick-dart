// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/browser.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/id_token.dart';

const _account = Account(
  id: 'acct',
  registration: Registration.published,
  tenantId: 'tid-1',
  objectId: 'oid-1',
  address: 'ann@contoso.com',
  name: 'Ann',
);

TokenSet _tokens({String? idToken}) => TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2030),
  idToken: idToken,
);

String _idToken({String oid = 'oid-1'}) =>
    fakeIdToken({'tid': 'tid-1', 'oid': oid});

Session _session({
  TokenStore? store,
  SignIn? signIn,
  Future<void> Function(Uri url)? openBrowser,
}) => Session(
  account: _account,
  tokenStore: store ?? MemoryTokenStore(),
  openBrowser: openBrowser ?? (_) async {},
  signIn:
      signIn ??
      (registration, {required openBrowser, loginHint, cancel}) async =>
          _tokens(),
);

void main() {
  test('restore takes the state from that account\'s tokens', () async {
    final signedIn = _session(store: MemoryTokenStore(_tokens()));
    expect(signedIn.state, SessionState.signedOut);
    await signedIn.restore();
    expect(signedIn.state, SessionState.signedIn);

    final signedOut = _session();
    await signedOut.restore();
    expect(signedOut.state, SessionState.signedOut);
    expect(signedOut.error, isNull);
  });

  test('sign-in sends the account address as the login hint', () async {
    String? hint;
    Registration? used;
    final session = _session(
      signIn: (registration, {required openBrowser, loginHint, cancel}) async {
        used = registration;
        hint = loginHint;
        return _tokens(idToken: _idToken());
      },
    );
    await session.signIn();
    expect(hint, 'ann@contoso.com');
    expect(used, same(_account.registration));
    expect(session.state, SessionState.signedIn);
  });

  test('a sign-in as someone else is rejected and stores nothing', () async {
    final store = MemoryTokenStore();
    final session = _session(
      store: store,
      signIn: (registration, {required openBrowser, loginHint, cancel}) async =>
          _tokens(idToken: _idToken(oid: 'oid-2')),
    );
    await session.signIn();
    expect(session.state, SessionState.signedOut);
    expect(session.error!.problem, SessionProblem.wrongAccount);
    expect(await store.read(), isNull);
  });

  test(
    'a sign-in without an ID token is rejected and stores nothing',
    () async {
      final store = MemoryTokenStore();
      final session = _session(store: store);
      await session.signIn();
      expect(session.state, SessionState.signedOut);
      expect(session.error!.problem, SessionProblem.noIdentity);
      expect(await store.read(), isNull);
    },
  );

  test('signInRequired signs out with the session-expired problem', () async {
    final session = _session(store: MemoryTokenStore(_tokens()));
    await session.restore();
    session.signInRequired();
    expect(session.state, SessionState.signedOut);
    expect(session.error!.problem, SessionProblem.sessionExpired);
  });

  test('cancelling a sign-in returns to signed out without an error', () async {
    final opened = Completer<void>();
    final session = _session(
      signIn: (registration, {required openBrowser, loginHint, cancel}) async {
        opened.complete();
        await cancel;
        throw const OAuthException('cancelled');
      },
    );
    final done = session.signIn();
    expect(session.state, SessionState.signingIn);
    await opened.future;
    session.cancelSignIn();
    await done;
    expect(session.state, SessionState.signedOut);
    expect(session.error, isNull);
  });

  test('a browser that cannot open reports the error', () async {
    final session = _session(
      signIn: (registration, {required openBrowser, loginHint, cancel}) async =>
          throw const BrowserUnavailable(),
    );
    await session.signIn();
    expect(session.state, SessionState.signedOut);
    expect(session.error!.problem, SessionProblem.browserUnavailable);
  });

  test('unreadable storage leaves the app signed out and is cleared', () async {
    final broken = _BrokenStore(const FormatException('bad'));
    final session = _session(store: broken);
    await session.restore();
    expect(session.state, SessionState.signedOut);
    expect(session.error!.problem, SessionProblem.storage);
    expect(broken.cleared, true);
  });

  test('a missing secret service leaves the app signed out', () async {
    final session = _session(store: _BrokenStore(StateError('no keyring')));
    await session.restore();
    expect(session.state, SessionState.signedOut);
    expect(session.error!.problem, SessionProblem.storage);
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
