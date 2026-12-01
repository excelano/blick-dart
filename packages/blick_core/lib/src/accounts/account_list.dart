// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import '../logic/key_value_store.dart';
import 'account.dart';

/// The signed-in accounts and the one being viewed, or [allAccountsView],
/// persisted in [_store].
class AccountList {
  AccountList(this._store)
    : _accounts = _read(_store),
      _viewedId = _store.getString(_viewedKey);

  static const accountsKey = 'blick.accounts';
  static const allAccountsView = '*';
  static const _viewedKey = 'blick.viewedAccount';

  final KeyValueStore _store;
  List<Account> _accounts;
  String? _viewedId;

  List<Account> get accounts => List.unmodifiable(_accounts);

  String? get viewedId => _viewedId;

  Future<void> add(Account account) async {
    _accounts = [..._accounts, account];
    await _writeAccounts();
    if (_viewedId == null) {
      await setViewed(account.id);
    } else if (_accounts.length == 2) {
      await setViewed(allAccountsView);
    }
  }

  Future<void> remove(String id) async {
    _accounts = [
      for (final account in _accounts)
        if (account.id != id) account,
    ];
    await _writeAccounts();
    if (_accounts.isEmpty) {
      _viewedId = null;
      await _store.remove(_viewedKey);
    } else if (_viewedId == id || _accounts.length == 1) {
      await setViewed(_accounts.first.id);
    }
  }

  Future<void> setViewed(String id) async {
    _viewedId = id;
    await _store.setString(_viewedKey, id);
  }

  Future<void> _writeAccounts() => _store.setString(
    accountsKey,
    jsonEncode([for (final account in _accounts) account.toJson()]),
  );

  static List<Account> _read(KeyValueStore store) {
    final text = store.getString(accountsKey);
    if (text == null) return [];
    try {
      return [
        for (final json in jsonDecode(text) as List<Object?>)
          Account.fromJson(json as Map<String, Object?>),
      ];
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }
}
