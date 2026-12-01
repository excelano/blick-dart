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
}
