// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/id_token.dart';

TokenSet _tokens({String? idToken, String refresh = 'r'}) => TokenSet(
  accessToken: 'a',
  refreshToken: refresh,
  expiresAt: DateTime.utc(2030),
  idToken: idToken,
);

TokenSet _tokensFor(String oid, {String tid = 'tid-1', String? domain}) =>
    _tokens(
      idToken: fakeIdToken({
        'tid': tid,
        'oid': oid,
        'preferred_username': '$oid@${domain ?? 'contoso.com'}',
        'name': oid,
      }),
    );

class _ThrowingTokenStore implements TokenStore {
  @override
  Future<TokenSet?> read() async => throw const FormatException('unreadable');

  @override
  Future<void> write(TokenSet tokens) async {}

  @override
  Future<void> clear() async {}
}

class _FailingStore implements KeyValueStore {
  _FailingStore(this._inner);

  final KeyValueStore _inner;
  bool failAccountsWrite = false;

  @override
  String? getString(String key) => _inner.getString(key);

  @override
  Future<void> setString(String key, String value) async {
    if (failAccountsWrite && key == AccountList.accountsKey) {
      throw StateError('disk full');
    }
    await _inner.setString(key, value);
  }

  @override
  Future<void> remove(String key) => _inner.remove(key);
}

void main() {
  late MemoryKeyValueStore store;
  late Map<String, TokenStore> tokenStores;
  late List<TokenSet> signIns;
  late Accounts accounts;

  Accounts build() => Accounts(
    store: store,
    tokenStoreFor: (id) => tokenStores.putIfAbsent(id, MemoryTokenStore.new),
    openBrowser: (_) async {},
    signIn: (registration, {required openBrowser, loginHint, cancel}) async {
      if (signIns.isEmpty) {
        throw OAuthException('cancelled', 'cancelled');
      }
      return signIns.removeAt(0);
    },
  );

  setUp(() {
    store = MemoryKeyValueStore();
    tokenStores = {};
    signIns = [];
    accounts = build();
  });

  test('adding a second account views all accounts', () async {
    signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
    await accounts.add();
    final firstId = accounts.viewed!.account.id;
    expect(accounts.viewingAll, isFalse);
    await accounts.add(clientId: 'client', tenantId: 'tenant');

    expect(accounts.sessions, hasLength(2));
    expect(accounts.viewingAll, isTrue);
    expect(accounts.viewed, isNull);
    expect(accounts.sessions.first.account.id, firstId);
    expect(accounts.sessions.last.account.registration.clientId, 'client');
    expect(accounts.sessions.last.state, SessionState.signedIn);
    expect(accounts.adding, isFalse);
    expect(accounts.addError, isNull);
    expect(AccountList(store).viewedId, AccountList.allAccountsView);
  });

  test('adding a third account while viewing one views the new one', () async {
    signIns = [
      _tokensFor('a'),
      _tokensFor('b', domain: 'fabrikam.com'),
      _tokensFor('c', domain: 'tailspin.com'),
    ];
    await accounts.add();
    await accounts.add();
    await accounts.view(accounts.sessions.first.account.id);
    await accounts.add();

    expect(accounts.viewed!.account.id, accounts.sessions.last.account.id);
  });

  test('viewAll and view switch between all accounts and one', () async {
    signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
    await accounts.add();
    await accounts.add();
    final second = accounts.sessions.last;
    var notified = 0;
    accounts.addListener(() => notified++);

    await accounts.view(second.account.id);
    expect(accounts.viewingAll, isFalse);
    expect(accounts.viewed, same(second));

    await accounts.viewAll();
    expect(accounts.viewingAll, isTrue);
    expect(accounts.viewed, isNull);
    expect(notified, 2);
  });

  test('removing down to one account views it', () async {
    signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
    await accounts.add();
    await accounts.add();
    final second = accounts.sessions.last;

    await accounts.remove(accounts.sessions.first.account.id);

    expect(accounts.viewingAll, isFalse);
    expect(accounts.viewed, same(second));
  });

  test(
    'adding an identity already present is refused and writes nothing',
    () async {
      final original = _tokensFor('a');
      signIns = [original, _tokensFor('a')];
      await accounts.add();
      final firstId = accounts.viewed!.account.id;
      await accounts.add(clientId: 'other');

      expect(accounts.addError!.problem, SessionProblem.alreadyAdded);
      expect(accounts.sessions, hasLength(1));
      expect(tokenStores, hasLength(1));
      expect(await tokenStores[firstId]!.read(), original);
      expect(AccountList(store).accounts, hasLength(1));
    },
  );

  test('a sign-in without an ID token is refused with noIdentity', () async {
    signIns = [_tokens()];
    await accounts.add();

    expect(accounts.addError!.problem, SessionProblem.noIdentity);
    expect(accounts.sessions, isEmpty);
    expect(tokenStores, isEmpty);
  });

  test('a cancelled sign-in sets no error', () async {
    await accounts.add();

    expect(accounts.addError, isNull);
    expect(accounts.adding, isFalse);
    expect(accounts.sessions, isEmpty);
  });

  test('a later add clears the previous add error', () async {
    signIns = [_tokens()];
    await accounts.add();
    expect(accounts.addError, isNotNull);
    await accounts.add();

    expect(accounts.addError, isNull);
  });

  test('a failed list write leaves no orphaned tokens', () async {
    final failing = _FailingStore(MemoryKeyValueStore());
    final accounts = Accounts(
      store: failing,
      tokenStoreFor: (id) => tokenStores.putIfAbsent(id, MemoryTokenStore.new),
      openBrowser: (_) async {},
      signIn: (registration, {required openBrowser, loginHint, cancel}) async =>
          _tokensFor('a'),
    );
    failing.failAccountsWrite = true;
    await accounts.add();

    expect(accounts.addError!.problem, SessionProblem.other);
    expect(accounts.sessions, isEmpty);
    expect(await tokenStores.values.single.read(), isNull);
  });

  test('a failed sign-in is classified', () async {
    accounts = Accounts(
      store: store,
      tokenStoreFor: (id) => tokenStores.putIfAbsent(id, MemoryTokenStore.new),
      openBrowser: (_) async {},
      signIn: (registration, {required openBrowser, loginHint, cancel}) async =>
          throw OAuthException('access_denied', 'no'),
    );
    await accounts.add();
    expect(accounts.addError!.problem, SessionProblem.accessDenied);
  });

  test('cancelAdd ends the sign-in without an error', () async {
    final accounts = Accounts(
      store: store,
      tokenStoreFor: (id) => MemoryTokenStore(),
      openBrowser: (_) async {},
      signIn: (registration, {required openBrowser, loginHint, cancel}) async {
        await cancel;
        throw OAuthException('cancelled', 'cancelled');
      },
    );
    final adding = accounts.add();
    expect(accounts.adding, isTrue);
    accounts.cancelAdd();
    await adding;
    expect(accounts.adding, isFalse);
    expect(accounts.addError, isNull);
  });

  test('load restores each stored account and views the stored one', () async {
    signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
    await accounts.add();
    await accounts.add();
    final firstId = accounts.sessions.first.account.id;
    await accounts.view(firstId);

    final reloaded = build();
    await reloaded.load();
    expect(reloaded.sessions, hasLength(2));
    expect(
      reloaded.sessions.every((s) => s.state == SessionState.signedIn),
      isTrue,
    );
    expect(reloaded.viewed!.account.id, firstId);
  });

  test(
    'one unreadable keyring entry leaves the other accounts signed in',
    () async {
      signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
      await accounts.add();
      await accounts.add();
      final badId = accounts.sessions.first.account.id;

      final reloaded = Accounts(
        store: store,
        tokenStoreFor: (id) =>
            id == badId ? _ThrowingTokenStore() : tokenStores[id]!,
        openBrowser: (_) async {},
      );
      await reloaded.load();

      expect(reloaded.sessions.first.state, SessionState.signedOut);
      expect(reloaded.sessions.first.error!.problem, SessionProblem.storage);
      expect(reloaded.sessions.last.state, SessionState.signedIn);
    },
  );

  test(
    'removing an account clears its tokens and its stored data only',
    () async {
      signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
      await accounts.add();
      await accounts.add();
      final first = accounts.sessions.first.account.id;
      final second = accounts.sessions.last.account.id;
      await NamespacedStore(store, first).setString('starredSenders', 'x');
      await NamespacedStore(store, second).setString('starredSenders', 'y');

      await accounts.remove(first);

      expect(accounts.sessions.map((s) => s.account.id), [second]);
      expect(await tokenStores[first]!.read(), isNull);
      expect(await tokenStores[second]!.read(), isNotNull);
      expect(NamespacedStore(store, first).getString('starredSenders'), isNull);
      expect(NamespacedStore(store, second).getString('starredSenders'), 'y');
      expect(AccountList(store).accounts.map((a) => a.id), [second]);
      expect(accounts.viewed!.account.id, second);
    },
  );

  test('a token refresh that finishes after the account is removed stores '
      'nothing', () async {
    signIns = [_tokensFor('a')];
    await accounts.add();
    final session = accounts.sessions.single;
    final store = tokenStores[session.account.id]!;
    await store.write(
      TokenSet(
        accessToken: 'old',
        refreshToken: 'r',
        expiresAt: DateTime.utc(2020),
      ),
    );
    final asked = Completer<void>();
    final answer = Completer<http.Response>();
    final refreshing = http.runWithClient(
      session.auth.accessToken,
      () => MockClient((_) {
        asked.complete();
        return answer.future;
      }),
    );
    final failed = expectLater(refreshing, throwsA(isA<SignInRequired>()));
    await asked.future;

    await accounts.remove(session.account.id);
    answer.complete(
      http.Response(
        '{"access_token":"new","refresh_token":"r2","expires_in":3600}',
        200,
      ),
    );

    await failed;
    expect(await store.read(), isNull);
  });

  test('labels appear only with two or more accounts', () async {
    signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
    await accounts.add();
    final first = accounts.viewed!.account.id;
    expect(accounts.labelFor(first), isNull);
    await accounts.add();
    expect(accounts.labelFor(first), 'contoso');
    expect(accounts.labelFor(accounts.sessions.last.account.id), 'fabrikam');
  });
  test('a viewed id that matches no account views the first one', () async {
    signIns = [_tokensFor('a'), _tokensFor('b', domain: 'fabrikam.com')];
    await accounts.add();
    await accounts.add();
    final firstId = accounts.sessions.first.account.id;
    await store.setString('blick.viewedAccount', 'gone');

    final reloaded = build();
    await reloaded.load();
    expect(reloaded.viewed!.account.id, firstId);
  });

  test('clearAddError clears the add error and notifies', () async {
    signIns = [_tokens()];
    await accounts.add();
    var notified = 0;
    accounts.addListener(() => notified++);

    accounts.clearAddError();

    expect(accounts.addError, isNull);
    expect(notified, 1);
  });

  test('removing the last account clears the add error', () async {
    signIns = [_tokensFor('a'), _tokensFor('a')];
    await accounts.add();
    await accounts.add();
    expect(accounts.addError, isNotNull);

    await accounts.remove(accounts.sessions.single.account.id);

    expect(accounts.addError, isNull);
  });
}
