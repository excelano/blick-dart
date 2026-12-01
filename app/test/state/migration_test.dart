// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/state/migration.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/id_token.dart';

TokenSet _tokens({String? idToken}) => TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2030),
  idToken: idToken,
);

final _signedInTokens = _tokens(
  idToken: fakeIdToken({
    'tid': 'tid-1',
    'oid': 'oid-1',
    'preferred_username': 'ann@contoso.com',
    'name': 'Ann',
  }),
);

class _FailingStore extends MemoryKeyValueStore {
  bool failAccountsWrite = true;

  @override
  Future<void> setString(String key, String value) async {
    if (failAccountsWrite && key == AccountList.accountsKey) {
      throw StateError('killed');
    }
    await super.setString(key, value);
  }
}

class _CorruptTokenStore implements TokenStore {
  bool cleared = false;

  @override
  Future<TokenSet?> read() async => throw const FormatException('corrupt');

  @override
  Future<void> write(TokenSet tokens) async {}

  @override
  Future<void> clear() async => cleared = true;
}

void main() {
  late MemoryKeyValueStore store;
  late MemoryTokenStore legacy;
  late Map<String, MemoryTokenStore> perAccount;

  setUp(() {
    store = MemoryKeyValueStore();
    legacy = MemoryTokenStore(_signedInTokens);
    perAccount = {};
  });

  Future<void> migrate() => migrateSingleAccount(
    store: store,
    legacyTokens: legacy,
    tokenStoreFor: (id) => perAccount.putIfAbsent(id, MemoryTokenStore.new),
  );

  test(
    'the single account and its custom registration become the first account',
    () async {
      await store.setString('blick.customClientId', 'client');
      await store.setString('blick.customTenantId', 'tenant');
      await migrate();

      final list = AccountList(store);
      final account = list.accounts.single;
      expect(account.registration.clientId, 'client');
      expect(account.registration.tenant, 'tenant');
      expect(account.tenantId, 'tid-1');
      expect(account.objectId, 'oid-1');
      expect(account.address, 'ann@contoso.com');
      expect(list.viewedId, account.id);
      expect(await perAccount[account.id]!.read(), _signedInTokens);
      expect(await legacy.read(), isNull);
      expect(store.getString('blick.customClientId'), isNull);
      expect(store.getString('blick.customTenantId'), isNull);
    },
  );

  test('blank custom fields give the published registration', () async {
    await migrate();
    expect(AccountList(store).accounts.single.registration.isPublished, isTrue);
  });

  test('inbox data moves under the new account', () async {
    await store.setString('starredSenders', '["a@b.c"]');
    await store.setString('showingAllEmails', 'true');
    await migrate();

    final id = AccountList(store).accounts.single.id;
    final namespaced = NamespacedStore(store, id);
    expect(namespaced.getString('starredSenders'), '["a@b.c"]');
    expect(store.getString('starredSenders'), isNull);
    expect(namespaced.getString('showingAllEmails'), isNull);
    expect(store.getString('showingAllEmails'), 'true');
  });

  test('legacy tokens without claims are cleared', () async {
    legacy = MemoryTokenStore(_tokens());
    await store.setString('blick.customClientId', 'client');
    await migrate();

    expect(AccountList(store).accounts, isEmpty);
    expect(await legacy.read(), isNull);
    expect(perAccount, isEmpty);
  });

  test('migration runs once', () async {
    await migrate();
    legacy = MemoryTokenStore(_signedInTokens);
    await migrate();

    expect(AccountList(store).accounts, hasLength(1));
    expect(await legacy.read(), _signedInTokens);
  });

  test('without legacy tokens there is nothing to migrate', () async {
    legacy = MemoryTokenStore();
    await migrate();
    expect(AccountList(store).accounts, isEmpty);
  });

  test('an interrupted migration reruns and keeps the inbox data', () async {
    final failing = _FailingStore();
    store = failing;
    await store.setString('starredSenders', '["a@b.c"]');
    await expectLater(migrate(), throwsStateError);

    failing.failAccountsWrite = false;
    await migrate();

    final id = AccountList(store).accounts.single.id;
    expect(NamespacedStore(store, id).getString('starredSenders'), '["a@b.c"]');
    expect(store.getString('starredSenders'), isNull);
    expect(await legacy.read(), isNull);
  });

  test('a corrupt legacy token entry is cleared and does not block', () async {
    final corrupt = _CorruptTokenStore();
    await migrateSingleAccount(
      store: store,
      legacyTokens: corrupt,
      tokenStoreFor: (id) => MemoryTokenStore(),
    );

    expect(corrupt.cleared, isTrue);
    expect(AccountList(store).accounts, isEmpty);
  });
}
