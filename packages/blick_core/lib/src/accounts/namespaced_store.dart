// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../logic/key_value_store.dart';

/// Every key an `Inbox` and the logic under it write to their store.
const List<String> inboxStoreKeys = [
  'starredSenders',
  'preferredPresence',
  'preferredPresenceExpiry',
  'focusPresence',
  'automaticPresenceExpiry',
  'showingAllEmails',
  'emailReminders',
  'newMessageTracker',
  'solarClock',
];

/// One account's slice of a shared store: key `k` lives at
/// `blick.account.<accountId>.k`.
class NamespacedStore implements KeyValueStore {
  NamespacedStore(this._inner, String accountId)
    : _prefix = 'blick.account.$accountId.';

  final KeyValueStore _inner;
  final String _prefix;

  @override
  String? getString(String key) => _inner.getString('$_prefix$key');

  @override
  Future<void> setString(String key, String value) =>
      _inner.setString('$_prefix$key', value);

  @override
  Future<void> remove(String key) => _inner.remove('$_prefix$key');

  Future<void> clear() async {
    for (final key in inboxStoreKeys) {
      await remove(key);
    }
  }
}
