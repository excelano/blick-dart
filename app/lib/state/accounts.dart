// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

import 'session.dart';

/// The signed-in accounts, a [Session] each, and the one being viewed or all
/// of them.
class Accounts extends ChangeNotifier {
  Accounts({
    required this.store,
    required this.tokenStoreFor,
    required this.openBrowser,
    this.signIn = signInInteractive,
  }) : _list = AccountList(store);

  final KeyValueStore store;
  final TokenStore Function(String accountId) tokenStoreFor;
  final Future<void> Function(Uri url) openBrowser;
  final SignIn signIn;

  AccountList _list;
  List<Session> _sessions = [];
  Completer<void>? _cancelAdd;
  bool _adding = false;
  SessionError? _addError;

  List<Session> get sessions => List.unmodifiable(_sessions);

  /// Whether the window shows every account at once; only with two or more.
  bool get viewingAll =>
      _sessions.length > 1 && _list.viewedId == AccountList.allAccountsView;

  /// The viewed account, or the first when the stored choice matches none;
  /// null while [viewingAll].
  Session? get viewed {
    if (viewingAll) return null;
    for (final session in _sessions) {
      if (session.account.id == _list.viewedId) return session;
    }
    return _sessions.firstOrNull;
  }

  bool get adding => _adding;

  SessionError? get addError => _addError;

  Future<void> load() async {
    _list = AccountList(store);
    for (final session in _sessions) {
      session.dispose();
    }
    _sessions = [for (final account in _list.accounts) _sessionFor(account)];
    await Future.wait(_sessions.map((session) => session.restore()));
    notifyListeners();
  }

  Future<void> view(String id) async {
    await _list.setViewed(id);
    notifyListeners();
  }

  Future<void> viewAll() => view(AccountList.allAccountsView);

  Future<void> add({String clientId = '', String tenantId = ''}) async {
    if (_adding) return;
    final cancel = _cancelAdd = Completer<void>();
    _adding = true;
    _addError = null;
    notifyListeners();
    try {
      final registration = Registration.custom(
        clientId: clientId,
        tenant: tenantId,
      );
      final tokens = await signIn(
        registration,
        openBrowser: openBrowser,
        cancel: cancel.future,
      );
      _addError = await _admit(tokens, registration);
    } on Object catch (e) {
      _addError = sessionErrorFor(e);
    } finally {
      _cancelAdd = null;
      _adding = false;
      notifyListeners();
    }
  }

  void cancelAdd() => _cancelAdd?.complete();

  void clearAddError() {
    _addError = null;
    notifyListeners();
  }

  /// Clears the account's tokens and stored data and drops its session; the
  /// caller ends whatever else runs for it.
  Future<void> remove(String id) async {
    final session = _sessions.where((s) => s.account.id == id).firstOrNull;
    await (session?.auth.signOut() ?? tokenStoreFor(id).clear());
    await NamespacedStore(store, id).clear();
    await _list.remove(id);
    final index = _sessions.indexWhere((s) => s.account.id == id);
    if (index >= 0) _sessions.removeAt(index).dispose();
    if (_sessions.isEmpty) _addError = null;
    notifyListeners();
  }

  String? labelFor(String id) {
    final all = _list.accounts;
    if (all.length < 2) return null;
    for (final account in all) {
      if (account.id == id) return accountShortName(account, all);
    }
    return null;
  }

  Future<SessionError?> _admit(
    TokenSet tokens,
    Registration registration,
  ) async {
    final claims = IdTokenClaims.parse(tokens.idToken);
    if (claims == null) return SessionError(SessionProblem.noIdentity);
    final duplicate = _list.accounts.any((a) => a.isIdentity(claims));
    if (duplicate) return SessionError(SessionProblem.alreadyAdded);
    final account = Account(
      id: Account.newId(),
      registration: registration,
      tenantId: claims.tenantId,
      objectId: claims.objectId,
      address: claims.address,
      name: claims.name,
    );
    final tokenStore = tokenStoreFor(account.id);
    await tokenStore.write(tokens);
    try {
      await _list.add(account);
    } on Object {
      await tokenStore.clear();
      _list = AccountList(store);
      rethrow;
    }
    final session = _sessionFor(account);
    _sessions = [..._sessions, session];
    await session.restore();
    if (_list.viewedId != AccountList.allAccountsView) {
      await _list.setViewed(account.id);
    }
    return null;
  }

  Session _sessionFor(Account account) => Session(
    account: account,
    tokenStore: tokenStoreFor(account.id),
    openBrowser: openBrowser,
    signIn: signIn,
  );
}
