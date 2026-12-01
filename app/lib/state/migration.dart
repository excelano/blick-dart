// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

const _accountsKey = 'blick.accounts';
const _clientIdKey = 'blick.customClientId';
const _tenantIdKey = 'blick.customTenantId';
const _globalInboxKeys = {'showingAllEmails'};

/// Turns the single-account install into the first of the account list: its
/// tokens, custom registration and inbox data move under a new account id.
/// Tokens whose claims cannot be read are dropped and the user signs in
/// again. Does nothing once the account list exists.
Future<void> migrateSingleAccount({
  required KeyValueStore store,
  required TokenStore legacyTokens,
  required TokenStore Function(String accountId) tokenStoreFor,
}) async {
  if (store.getString(_accountsKey) != null) return;
  final tokens = await legacyTokens.read();
  if (tokens == null) return;
  final claims = IdTokenClaims.parse(tokens.idToken);
  if (claims != null) {
    final account = Account(
      id: Account.newId(),
      registration: Registration.custom(
        clientId: store.getString(_clientIdKey) ?? '',
        tenant: store.getString(_tenantIdKey) ?? '',
      ),
      tenantId: claims.tenantId,
      objectId: claims.objectId,
      address: claims.address,
      name: claims.name,
    );
    await tokenStoreFor(account.id).write(tokens);
    final namespaced = NamespacedStore(store, account.id);
    for (final key in inboxStoreKeys.where(
      (k) => !_globalInboxKeys.contains(k),
    )) {
      final value = store.getString(key);
      if (value == null) continue;
      await namespaced.setString(key, value);
      await store.remove(key);
    }
    await AccountList(store).add(account);
  }
  await legacyTokens.clear();
  await store.remove(_clientIdKey);
  await store.remove(_tenantIdKey);
}
