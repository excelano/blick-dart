// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:ui';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';

import '../ui/summary/summary_test_support.dart';
import 'id_token.dart';

const northwind = 'northwind.example';
const tailspin = 'tailspin.example';

/// An account at [domain] whose id is the domain.
Account testAccount(
  String domain, {
  Registration registration = Registration.published,
}) => Account(
  id: domain,
  registration: registration,
  tenantId: 'tenant-$domain',
  objectId: 'object-$domain',
  address: 'alex.morgan@$domain',
  name: 'Alex Morgan',
);

final _tokens = TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2099),
);

/// Loaded [Accounts] over [list], signed in except for the [signedOut] ids,
/// viewing the first account unless [viewAll]; [signIn] stands in for the
/// browser, which otherwise waits until cancelled.
Future<Accounts> loadAccounts(
  List<Account> list, {
  Set<String> signedOut = const {},
  SignIn? signIn,
  bool viewAll = false,
}) async {
  final store = MemoryKeyValueStore();
  final accountList = AccountList(store);
  final tokens = <String, TokenStore>{};
  for (final account in list) {
    await accountList.add(account);
    tokens[account.id] = MemoryTokenStore(
      signedOut.contains(account.id) ? null : _tokens,
    );
  }
  if (list.isNotEmpty && !viewAll) await accountList.setViewed(list.first.id);
  final accounts = Accounts(
    store: store,
    tokenStoreFor: (id) => tokens.putIfAbsent(id, MemoryTokenStore.new),
    openBrowser: (_) async {},
    signIn: signIn ?? _waitForCancel,
  );
  await accounts.load();
  return accounts;
}

/// A browser that never finishes signing in, until the user cancels.
Future<TokenSet> _waitForCancel(
  Registration registration, {
  required Future<void> Function(Uri url) openBrowser,
  String? loginHint,
  Future<void>? cancel,
}) async {
  await (cancel ?? Completer<void>().future);
  throw const OAuthException('cancelled');
}

/// A started controller over [accounts], each account reading the demo
/// workday of its own domain unless [graph] says otherwise.
AppController startController(
  Accounts accounts, {
  required DateTime now,
  GraphApi Function(Session session)? graph,
}) => AppController(
  accounts: accounts,
  settings: Settings(MemoryKeyValueStore()),
  l10n: lookupAppLocalizations(const Locale('en')),
  notifier: QuietNotifier(),
  store: accounts.store,
  now: () => now,
  makeGraph:
      graph ??
      (session) => DemoGraphApi(
        now: () => now,
        domain: session.account.id,
        second: session.account.id == tailspin,
      ),
)..start();

/// What signing in as [account] returns.
TokenSet tokensFor(Account account) => TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2099),
  idToken: fakeIdToken({
    'tid': account.tenantId,
    'oid': account.objectId,
    'preferred_username': account.address,
    'name': account.name,
  }),
);

/// An unstarted controller for an [AppHost]: no accounts, or for [demo] one
/// account reading the demo workday.
Future<AppController> buildHostedController({
  required bool demo,
  DateTime Function()? now,
}) async {
  final accounts = await loadAccounts(demo ? [testAccount(northwind)] : []);
  return AppController(
    accounts: accounts,
    settings: Settings(MemoryKeyValueStore()),
    l10n: lookupAppLocalizations(const Locale('en')),
    notifier: QuietNotifier(),
    store: accounts.store,
    demo: demo,
    now: now,
    makeGraph: (session) => DemoGraphApi(now: now, domain: session.account.id),
  );
}
