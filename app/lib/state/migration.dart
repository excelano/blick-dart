// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

const _clientIdKey = 'blick.customClientId';
const _tenantIdKey = 'blick.customTenantId';
const _globalInboxKeys = {'showingAllEmails'};

/// Turns the single-account install into the first of the account list: its
/// tokens, custom registration and inbox data move under a new account id.
/// Tokens whose claims cannot be read are dropped and the user signs in
/// again; a keyring that cannot be read leaves them for the next launch.
/// Once the account list exists, only clears what an interrupted run left.
Future<void> migrateSingleAccount({
  required KeyValueStore store,
  required TokenStore legacyTokens,
  required TokenStore Function(String accountId) tokenStoreFor,
}) async {
  if (store.getString(AccountList.accountsKey) != null) {
    await _clearLegacy(store, legacyTokens).catchError((Object _) {});
    return;
  }
  final TokenSet? tokens;
  try {
    tokens = await legacyTokens.read();
  } on Object catch (e) {
    if (e is FormatException || e is TypeError) await legacyTokens.clear();
    return;
  }
  if (tokens == null) return;
  final claims = IdTokenClaims.parse(tokens.idToken);
  final inboxKeys = [
    for (final key in inboxStoreKeys)
      if (!_globalInboxKeys.contains(key) && store.getString(key) != null) key,
  ];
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
    for (final key in inboxKeys) {
      await namespaced.setString(key, store.getString(key)!);
    }
    await AccountList(store).add(account);
    for (final key in inboxKeys) {
      await store.remove(key);
    }
  }
  await _clearLegacy(store, legacyTokens);
}

Future<void> _clearLegacy(KeyValueStore store, TokenStore legacyTokens) async {
  await store.remove(_clientIdKey);
  await store.remove(_tenantIdKey);
  await legacyTokens.clear();
}
