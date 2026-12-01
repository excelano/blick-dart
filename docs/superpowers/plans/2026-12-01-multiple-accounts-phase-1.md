# Multiple Accounts, Phase 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Blick Desktop holds several Microsoft 365 accounts at once, each with its own Entra registration, shows one account at a time through an account filter, and notifies, counts and sets presence across all of them.

**Architecture:** One `Session` and one `Inbox` per account, as today, multiplied. Pure-Dart pieces (the account model, ID-token claims, the account list, per-account key namespacing, the per-account notifier wrapper, the cross-account morning brief) go in `packages/blick_core/lib/src/accounts/` and are tested with `dart test`. The app gains an `Accounts` holder in `app/lib/state/`, and `AppController` runs an inbox per signed-in account while `controller.inbox` stays the viewed account's inbox, so the summary screens keep working unchanged.

**Tech Stack:** Dart 3 / Flutter stable, `material_ui`, `flutter_secure_storage`, `shared_preferences`, `gen_l10n`, `dart test`, `flutter test`.

**Spec:** `docs/superpowers/specs/2026-12-01-multiple-accounts-design.md` (Phase 1 sections; Phase 2 is a later plan).

## Global Constraints

- Every account requests `graphScopes` as they are; no new Graph permission and no new network destination.
- Tokens live only in the Secret Service, one entry per account, key `blick.tokens.<accountId>`.
- The published registration stays `0ce3820d-db53-4b2e-9621-6c4ccc086d5a` / `organizations`; a blank client or tenant field means the published value (`Registration.custom`).
- An account's identity is the ID token's `tid` + `oid`, never the registration's tenant.
- Material widgets from `material_ui` only; every user-facing string through `app/lib/l10n/app_en.arb`.
- Tests before code. New Dart files carry the two-line `Author: David M. Anderson` / `Built with AI assistance (Claude, Anthropic)` header.
- Commit subjects follow Conventional Commits (`~/repos/fleet/dotgithub/CONTRIBUTING.md`); internal steps are `refactor`/`test`, the user-visible ones `feat`. No trailers. Work on a branch `multiple-accounts`, not `main`.
- After every task: `dart analyze packages/blick_core && (cd app && flutter analyze)` clean, `dart format packages app/lib app/test` applied.

## Review Focus

- Two accounts on the same mail domain (two accounts at one client): their short names collide; each falls back to its full address. Test in Task 1.
- One account's keyring entry is missing or unreadable at start: that account needs sign-in, the others open normally. Test in Task 8.
- Removing the viewed account moves the view to the first remaining account; removing the last one returns to the first-run sign-in screen. Test in Task 9.
- "Add account" signs into an identity already in the list: refused with `alreadyAdded`, nothing written, the existing account's tokens untouched. Test in Task 8.
- A notification clicked after its account was removed: Blick comes forward and opens nothing, without throwing. Test in Task 10.

---

### Task 1: Account model and ID-token claims

**Files:**
- Create: `packages/blick_core/lib/src/accounts/id_token.dart`, `packages/blick_core/lib/src/accounts/account.dart`
- Modify: `packages/blick_core/lib/blick_core.dart` (export both)
- Test: `packages/blick_core/test/accounts/account_test.dart`

**Interfaces:**
- Produces:
  - `final class IdTokenClaims { final String tenantId; final String objectId; final String address; final String name; static IdTokenClaims? parse(String? idToken); }`. `address` is `preferred_username`, falling back to `email`, then `upn`; `name` is `name` or `''`. Null when the token is null, not three dot-separated parts, not base64url JSON, or lacks `tid` or `oid`. No signature check: the token came straight from the token endpoint over TLS.
  - `final class Account { const Account({required String id, required Registration registration, required String tenantId, required String objectId, required String address, required String name}); bool isIdentity(IdTokenClaims claims); Map<String, Object?> toJson(); factory Account.fromJson(Map<String, Object?> json); static String newId(); }`. `newId` is `randomUrlSafe(12)` from `pkce.dart`. JSON stores `clientId` and `tenant` of the registration.
  - `String accountShortName(Account account, Iterable<Account> all)`: the address domain without its last label, lowercased (`david@contoso.com` → `contoso`, `d@client.co.uk` → `client.co`); the full address when another account in `all` has the same short name.

- [ ] **Step 1: Write the failing tests**

```dart
test('parse reads tid, oid, preferred_username and name', () {
  final claims = IdTokenClaims.parse(fakeIdToken({
    'tid': 't1', 'oid': 'o1', 'preferred_username': 'david@contoso.com', 'name': 'David',
  }))!;
  expect([claims.tenantId, claims.objectId, claims.address, claims.name],
      ['t1', 'o1', 'david@contoso.com', 'David']);
});
test('parse falls back to email for the address', ...);   // no preferred_username
test('parse returns null without tid or oid', ...);
test('parse returns null for null, two-part and non-JSON tokens', ...);
test('isIdentity compares tid and oid, not address', ...);
test('Account round-trips through JSON with a custom registration', ...);
test('short name drops the last domain label', () {
  expect(accountShortName(a('david@contoso.com'), [a('david@contoso.com')]), 'contoso');
  expect(accountShortName(a('d@client.co.uk'), [a('d@client.co.uk')]), 'client.co');
});
test('colliding short names fall back to the full address', () {
  final one = a('david@contoso.com'), two = a('dma@contoso.com');
  expect(accountShortName(one, [one, two]), 'david@contoso.com');
});
```

`fakeIdToken(Map claims)` goes in `packages/blick_core/test/accounts/support.dart`: `'h.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.s'`. Task 8's app tests import an equivalent helper.

- [ ] **Step 2: Run** `cd packages/blick_core && dart test test/accounts/account_test.dart`: expect compile failure (types undefined).
- [ ] **Step 3: Implement** `IdTokenClaims`, `Account`, `accountShortName` as specified. `parse` pads the base64url payload before decoding.
- [ ] **Step 4: Run** the same command: expect all pass.
- [ ] **Step 5: Commit** `refactor(core): an account model read from the ID token`.

### Task 2: Account list and per-account storage

**Files:**
- Create: `packages/blick_core/lib/src/accounts/account_list.dart`, `packages/blick_core/lib/src/accounts/namespaced_store.dart`
- Modify: `packages/blick_core/lib/blick_core.dart`
- Test: `packages/blick_core/test/accounts/account_list_test.dart`, `packages/blick_core/test/accounts/namespaced_store_test.dart`

**Interfaces:**
- Consumes: `Account` (Task 1), `KeyValueStore`.
- Produces:
  - `class AccountList { AccountList(KeyValueStore store); List<Account> get accounts; String? get viewedId; Future<void> add(Account a); Future<void> remove(String id); Future<void> setViewed(String id); }`. Persists `blick.accounts` (JSON list) and `blick.viewedAccount`. `add` sets the viewed account when there was none. `remove` of the viewed account moves the view to the first remaining, or clears it. An unreadable `blick.accounts` reads as an empty list.
  - `class NamespacedStore implements KeyValueStore { NamespacedStore(KeyValueStore inner, String accountId); Future<void> clear(); }`: key `k` maps to `blick.account.<accountId>.<k>`; `clear` removes every key in `inboxStoreKeys`.
  - `const List<String> inboxStoreKeys`: every key an `Inbox` writes to its store: `starredSenders`, `preferredPresence`, `preferredPresenceExpiry`, `focusPresence`, `automaticPresenceExpiry`, `showingAllEmails`, `emailReminders`, `newMessageTracker`, `solarClock`. Make the existing private key constants reference or match this list.

- [ ] **Step 1: Write the failing tests**

```dart
test('add persists and the first account becomes the viewed one', ...);
test('a fresh AccountList over the same store reads the accounts back', ...);
test('removing the viewed account views the first remaining', ...);
test('removing the last account clears the view', ...);
test('an unreadable list reads as empty', ...);   // store 'blick.accounts' = 'not json'
test('keys are namespaced by account and clear removes only that account', () async {
  final inner = MemoryKeyValueStore();
  final a = NamespacedStore(inner, 'A'), b = NamespacedStore(inner, 'B');
  await a.setString('starredSenders', 'x');
  await b.setString('starredSenders', 'y');
  expect(inner.getString('blick.account.A.starredSenders'), 'x');
  await a.clear();
  expect(a.getString('starredSenders'), isNull);
  expect(b.getString('starredSenders'), 'y');
});
test('inboxStoreKeys covers every key a demo inbox writes', ...);
```

The last test runs an `Inbox` over `DemoGraphApi` with a `RecordingKeyValueStore` (records every key set): refresh, star a sender, set presence, set an email reminder, toggle show all, then `expect(recorded, everyElement(isIn(inboxStoreKeys)))`. It guards removal and migration against a key added later.

- [ ] **Step 2: Run** `dart test test/accounts/`: expect failures.
- [ ] **Step 3: Implement** both classes and the key list.
- [ ] **Step 4: Run** `dart test`: expect the whole core suite to pass.
- [ ] **Step 5: Commit** `refactor(core): an account list and per-account storage`.

### Task 3: Sign-in with a login hint

**Files:**
- Modify: `packages/blick_core/lib/src/auth/oauth.dart` (`signInInteractive`)
- Test: `packages/blick_core/test/auth/auth_test.dart`

**Interfaces:**
- Produces: `signInInteractive(Registration registration, {required openBrowser, String? loginHint, ...existing})`. With `loginHint`, the authorize URL carries `login_hint=<hint>` and no `prompt`; without it, `prompt=select_account` as today.

- [ ] **Step 1: Write the failing tests:** `'a login hint replaces the account picker'` (captured URL has `login_hint` = `david@contoso.com` and no `prompt` key) and `'without a hint the picker is requested'` (`prompt` = `select_account`). Use the existing test's pattern of capturing the URL in `openBrowser` and completing `cancel`.
- [ ] **Step 2: Run** `dart test test/auth/auth_test.dart`: expect the first to fail.
- [ ] **Step 3: Implement** the parameter.
- [ ] **Step 4: Run** again: expect pass.
- [ ] **Step 5: Commit** `refactor(core): sign-in takes a login hint`.

### Task 4: A notifier per account

**Files:**
- Modify: `packages/blick_core/lib/src/inbox/notifier.dart`, `packages/blick_core/lib/src/inbox/mail_actions.dart`, `app/lib/platform/desktop_notifier.dart`, every test `Notifier` fake (`packages/blick_core/test/inbox/support.dart`, `app/test/state/app_controller_test.dart`, others found by `grep -rn "implements Notifier"`)
- Create: `packages/blick_core/lib/src/accounts/account_notifier.dart`
- Test: `packages/blick_core/test/accounts/account_notifier_test.dart`

**Interfaces:**
- Produces:
  - `Notifier.scheduleEmailReminder` renamed `schedule(LocalNotification n)` ("schedules or replaces by id") and `cancelEmailReminder` renamed `cancel(String id)`. Behavior unchanged; they were already generic.
  - `class AccountNotifier implements Notifier { AccountNotifier(Notifier inner, {required String accountId, required String? Function() label}); }`. Every notification it passes on has id `<id>@<accountId>`, payload plus `account: <accountId>`, and, when `label()` is non-null, title `<label>: <title>`. `cancel(id)` maps the id the same way. `scheduleMeetingReminders` cancels the meeting ids it scheduled last time, then schedules each through `inner.schedule`; `clearMeetingReminders` cancels those. `cancelAll` cancels every id it has scheduled, never the other accounts'. `rearm`, `scheduleDailyBrief` and `cancelDailyBrief` forward unchanged.

- [ ] **Step 1: Write the failing tests** against a recording inner notifier:

```dart
test('ids, payload and title carry the account', ...);           // label 'contoso' → title 'contoso: Standup'
test('no label leaves the title alone', ...);
test('meeting reminders replace only this account\'s', ...);       // two AccountNotifiers on one inner; A reschedules, B's reminder survives
test('cancelAll cancels only this account\'s notifications', ...);
test('cancel maps the inbox id to the scheduled id', ...);
```

- [ ] **Step 2: Run** `dart test test/accounts/account_notifier_test.dart`: expect failures.
- [ ] **Step 3: Implement** the rename across core, app and fakes, then `AccountNotifier`.
- [ ] **Step 4: Run** `cd packages/blick_core && dart test` and `cd app && flutter test`: expect pass.
- [ ] **Step 5: Commit** `refactor(core): notifications scoped to an account`.

### Task 5: The morning brief across accounts

**Files:**
- Create: `packages/blick_core/lib/src/accounts/daily_brief_schedule.dart`
- Modify: `packages/blick_core/lib/src/logic/daily_brief.dart`, `packages/blick_core/lib/src/inbox/notifications.dart` (remove `rescheduleDailyBrief`), `packages/blick_core/lib/src/inbox/inbox.dart` (drop its two calls; add `meetingsBetween`)
- Test: `packages/blick_core/test/accounts/daily_brief_schedule_test.dart`; move the brief cases out of `test/inbox/inbox_test.dart`; extend the `DailyBrief` tests in `test/logic/`

**Interfaces:**
- Consumes: `Inbox`, `Notifier`, `InboxPreferences`.
- Produces:
  - `DailyBriefMeeting({required String subject, required DateTime start, String? label})`. `compose` titles the first meeting `First up: <subject> (<label>) at <time>` when it has a label.
  - `Future<List<Meeting>?> Inbox.meetingsBetween(DateTime start, DateTime end)`: `eventsInRange`, null on failure, rethrowing `SignInRequired` as the inbox's other reads do.
  - `Future<void> scheduleDailyBrief({required Notifier notifier, required InboxPreferences preferences, required List<({Inbox inbox, String? label})> sources, required DateTime now})`: cancels the pending brief; when the brief is on, computes `fire` with `DailyBrief.nextFireDate`, gathers every source's meetings from `fire` to day end (a source whose read fails or throws contributes nothing) and sums `summary.totalUnreadEmails` and `summary.chats.length` over sources with a summary, then schedules one `LocalNotification` with id `blick.brief.next`, group `blick.brief`. No sources with a summary means no brief.

- [ ] **Step 1: Write the failing tests:** `'one brief sums unread across accounts'`, `'the first meeting across accounts leads, tagged with its account'`, `'an account whose calendar read fails is left out'`, `'brief off cancels and schedules nothing'`, and in the `DailyBrief` tests `'a labelled first meeting names its account'`.
- [ ] **Step 2: Run** `dart test`: expect failures.
- [ ] **Step 3: Implement**, then delete `rescheduleDailyBrief` and its calls from `Inbox.refresh` and `applyPreferences`.
- [ ] **Step 4: Run** `dart test`: expect pass.
- [ ] **Step 5: Commit** `refactor(core): one morning brief across accounts`.

### Task 6: Status-message result and a second demo account

**Files:**
- Modify: `packages/blick_core/lib/src/inbox/presence_actions.dart`, `packages/blick_core/lib/src/demo/demo_graph_api.dart`
- Test: `packages/blick_core/test/inbox/inbox_test.dart`, `packages/blick_core/test/inbox/demo_graph_api_test.dart`

**Interfaces:**
- Produces:
  - `Future<bool> Inbox.setCustomStatusMessage(String message)`: false on failure, as `setPresence` and `setOutOfOffice` already return.
  - `DemoGraphApi({DateTime Function()? now, String domain = 'northwind.example', bool second = false})`. `second: true` gives a smaller, different workday (two meetings, three unread emails, one chat, with subjects and senders of its own) so the two demo accounts are distinguishable. The builder writes the content.

- [ ] **Step 1: Write the failing tests:** `'a failed status message returns false'`, and `'the second demo account has its own domain and workday'`.
- [ ] **Step 2–4:** Run (fail), implement, run (pass).
- [ ] **Step 5: Commit** `refactor(core): a status-message result and a second demo account`.

### Task 7: A session per account

**Files:**
- Modify: `app/lib/state/session.dart`, `app/lib/platform/secure_token_store.dart`
- Test: `app/test/state/session_test.dart`, `app/test/platform/secure_token_store_test.dart`

**Interfaces:**
- Consumes: `Account`, `IdTokenClaims` (Task 1), `signInInteractive(loginHint:)` (Task 3).
- Produces:
  - `SecureTokenStore({required String key, FlutterSecureStorage storage})`, plus `static String keyFor(String accountId) => 'blick.tokens.$accountId'` and `static const legacyKey = 'blick.tokens'`.
  - `class Session extends ChangeNotifier { Session({required Account account, required TokenStore tokenStore, required openBrowser}); final Account account; late final AuthSession auth; SessionState state; SessionError? error; Future<void> restore(); Future<void> signIn(); void cancelSignIn(); void signInRequired(); }`. `auth` is built from `account.registration`. `signIn` passes `loginHint: account.address`. Tokens whose claims are not `account.isIdentity` are not written, and the session stays signed out with `SessionProblem.wrongAccount`. `applyRegistration`, `resetRegistration` and `signOut` go away; removal is the controller's (Task 9).
  - `SessionProblem` gains `wrongAccount`, `alreadyAdded` and `noIdentity` (a sign-in whose tokens carry no readable ID token). The classification moves to a top-level `SessionError? sessionErrorFor(Object e)` that Task 8 reuses.

- [ ] **Step 1: Write the failing tests:** `'restore takes the state from that account\'s tokens'`, `'sign-in sends the account address as the login hint'`, `'a sign-in as someone else is rejected and stores nothing'` (stub `openBrowser` drives the loopback with a code and a fake token endpoint returning an ID token for another `oid`; follow the existing interactive sign-in test's harness), `'signInRequired signs out with the session-expired problem'` (kept), and for the store `'each key is its own secret'`.
- [ ] **Step 2–4:** Run `cd app && flutter test test/state/session_test.dart test/platform/secure_token_store_test.dart` (fail), implement, run (pass).
- [ ] **Step 5: Commit** `refactor: a session per account`.

### Task 8: The accounts holder and the upgrade

**Files:**
- Create: `app/lib/state/accounts.dart`, `app/lib/state/migration.dart`
- Modify: `app/lib/state/settings.dart` (remove `customClientId`, `customTenantId`, `registration`)
- Test: `app/test/state/accounts_test.dart`, `app/test/state/migration_test.dart`

**Interfaces:**
- Consumes: `AccountList`, `NamespacedStore`, `inboxStoreKeys` (Task 2); `Session`, `sessionErrorFor`, `SecureTokenStore.keyFor` (Task 7).
- Produces:
  - `class Accounts extends ChangeNotifier { Accounts({required KeyValueStore store, required TokenStore Function(String accountId) tokenStoreFor, required openBrowser, SignIn signIn = signInInteractive}); List<Session> get sessions; Session? get viewed; Future<void> load(); Future<void> view(String id); bool get adding; SessionError? get addError; Future<void> add({String clientId = '', String tenantId = ''}); void cancelAdd(); Future<void> remove(String id); String? labelFor(String id); }`.
    - `load` builds a `Session` per stored account and restores each; an unreadable keyring entry leaves only that session signed out with `storage`.
    - `add` signs in with `Registration.custom(...)` and no hint, reads the claims (`noIdentity` when absent), refuses an existing identity with `alreadyAdded` without writing anything, and otherwise writes the tokens under a new account id, appends the account, restores its session and views it. A cancelled sign-in sets no error.
    - `remove` clears the account's token store and `NamespacedStore`, drops it from the list and disposes its session.
    - `labelFor` returns `accountShortName` when there are two or more accounts, null otherwise.
  - `Future<void> migrateSingleAccount({required KeyValueStore store, required TokenStore legacyTokens, required TokenStore Function(String) tokenStoreFor})` in `migration.dart`: when `blick.accounts` is absent and `legacyTokens` holds tokens with readable claims, creates the account (registration from the raw `blick.customClientId` / `blick.customTenantId` values), writes the tokens under the new key, moves each `inboxStoreKeys` value except `showingAllEmails` (a global setting) from its bare key to the namespaced key, then clears the legacy tokens and the two `blick.custom*` keys. Legacy tokens without readable claims are cleared, and the user signs in fresh. Idempotent: does nothing once `blick.accounts` exists.

- [ ] **Step 1: Write the failing tests** (fake `signIn` returning a `TokenSet` with `fakeIdToken`):

```dart
test('adding a second account keeps the first and views the new one', ...);
test('adding an identity already present is refused and writes nothing', () async {
  // add A; add again returning A's tid/oid via a different registration
  expect(accounts.addError!.problem, SessionProblem.alreadyAdded);
  expect(accounts.sessions, hasLength(1));
  expect(await tokensFor(firstId).read(), originalTokens);
});
test('a sign-in without an ID token is refused with noIdentity', ...);
test('one unreadable keyring entry leaves the other accounts signed in', ...);
test('removing an account clears its tokens and its stored data only', ...);
test('labels appear only with two or more accounts', ...);
// migration_test.dart
test('the single account and its custom registration become the first account', ...);
test('inbox data moves under the new account', ...);   // 'starredSenders' bare → namespaced
test('legacy tokens without claims are cleared', ...);
test('migration runs once', ...);
```

- [ ] **Step 2–4:** Run `flutter test test/state/accounts_test.dart test/state/migration_test.dart` (fail), implement, run (pass).
- [ ] **Step 5: Commit** `refactor: an accounts holder and the single-account upgrade`.

### Task 9: The controller runs every account

**Files:**
- Modify: `app/lib/state/app_controller.dart`
- Test: `app/test/state/app_controller_test.dart`

**Interfaces:**
- Consumes: `Accounts` (Task 8), `AccountNotifier` (Task 4), `NamespacedStore` (Task 2), `scheduleDailyBrief` (Task 5), `Inbox.setCustomStatusMessage` returning bool (Task 6).
- Produces:
  - `AppController({required Accounts accounts, required Settings settings, required l10n, required Notifier notifier, required KeyValueStore store, required GraphApi Function(Session session) makeGraph, bool demo, ...timing})`. `session` goes away.
  - `Inbox? get inbox`: the viewed account's inbox (null when that account is signed out). `Iterable<({Session session, Inbox inbox})> get openInboxes`: every open one, in account order.
  - An inbox opens for each signed-in session (store `NamespacedStore(store, id)`, notifier `AccountNotifier(notifier, accountId: id, label: () => accounts.labelFor(id))`) and closes and resets when its session signs out. The refresh timer, `refresh()`, focus and resume refresh every open inbox in parallel, and then call `scheduleDailyBrief` with every open inbox and its label. A settings change applies preferences to every inbox and reschedules the brief.
  - `run`/`guard` act on the viewed inbox, as today. A `SignInRequired` from any inbox calls `signInRequired()` on that inbox's session only.
  - `Future<void> setPresence(Presence p)`, `Future<void> toggleOutOfOffice()` (target is `!inbox.isOutOfOffice` of the viewed inbox) and `Future<void> setStatusMessage(String text)` apply to every open inbox in parallel. With two or more accounts, any that return false produce one banner on the viewed inbox, `l10n.presenceFailedFor(<short names joined with ', '>)`, of kind error.
  - `Future<void> removeAccount(String id)`: ends that inbox's presence session, closes and resets it, then `accounts.remove(id)`. `signOut` goes away.
  - Switching the view (`accounts.view`) notifies listeners and refreshes the newly viewed inbox if stale.

- [ ] **Step 1: Write the failing tests**, adapting the harness to two accounts (`RecordingGraph` per session, recording which account each call went to):

```dart
testWidgets('every signed-in account gets an inbox and refreshes on the timer', ...);
testWidgets('inbox is the viewed account\'s and follows the view', ...);
testWidgets('SignInRequired from one account leaves the other open', ...);
testWidgets('presence goes to every account', ...);
testWidgets('a presence change that fails on one account names it in the banner', ...);
testWidgets('removing the viewed account views the first remaining', ...);
testWidgets('removing the last account leaves no inbox', ...);
testWidgets('removing an account ends its presence session, then resets it', ...);
testWidgets('one morning brief covers both accounts', ...);
```

Keep the existing cases (settings before first refresh, timers, banner on failure, resume), rewritten against one account.

- [ ] **Step 2–4:** Run `flutter test test/state/app_controller_test.dart` (fail), implement, run (pass).
- [ ] **Step 5: Commit** `refactor: the controller runs an inbox per account`.

### Task 10: Tray, notification clicks and start-up

**Files:**
- Modify: `app/lib/state/tray_menu.dart`, `app/lib/platform/window.dart`, `app/lib/main.dart`
- Test: `app/test/state/tray_menu_test.dart`, `app/test/state/app_controller_test.dart`

**Interfaces:**
- Consumes: `AppController.openInboxes`, `setPresence`, `toggleOutOfOffice` (Task 9); `Accounts` (Task 8); `migrateSingleAccount` (Task 8); `DemoGraphApi(second:)` (Task 6).
- Produces:
  - `trayTooltip(l10n, Iterable<Inbox> inboxes)` and `trayMenu(l10n, {required Iterable<Inbox> inboxes, required Inbox? viewed, required now, required actions})`: the unread counts are summed; the meeting is the earliest current or later-today meeting across `inboxes`; the presence checkmarks read from `viewed`. `window.dart` routes `onPresence` and `onOutOfOffice` to the controller's fan-out methods.
  - `Future<void> AppController.openNotification(LocalNotification n)`: views `n.payload['account']` when that account still exists, then sets `notificationToOpen`; for an unknown account, does nothing more. `main.dart`'s `notifier.onTap` calls it, keeping the `joinUrl` branch first.
  - `main.dart`: run `migrateSingleAccount` (real mode), build `Accounts` with `tokenStoreFor: (id) => SecureTokenStore(key: SecureTokenStore.keyFor(id))`, `await accounts.load()`, and `makeGraph: (session) => GraphApi(GraphHttp(session.auth.accessToken), clientId: session.account.registration.clientId, token: session.auth.accessToken)`. Demo mode: `Accounts` over a memory store seeded with two signed-in accounts (`alex.morgan@northwind.example`, `alex.morgan@tailspin.example`) and `makeGraph` returning `DemoGraphApi` with the matching domain, `second: true` for the second.

- [ ] **Step 1: Write the failing tests:** `'the tray sums unread across accounts'`, `'the tray shows the earliest meeting across accounts'`, `'a notification click views its account and opens it'`, `'a notification for a removed account opens nothing'`.
- [ ] **Step 2–4:** Run `flutter test test/state/` (fail), implement, run (pass).
- [ ] **Step 5: Commit** `refactor: tray, notifications and start-up across accounts`.

### Task 11: Accounts in the interface

**Files:**
- Create: `app/lib/ui/accounts/account_filter.dart`, `app/lib/ui/accounts/accounts_section.dart`, `app/lib/ui/accounts/add_account_dialog.dart`
- Modify: `app/lib/ui/app_root.dart`, `app/lib/ui/sign_in_screen.dart`, `app/lib/ui/settings/settings_screen.dart`, `app/lib/ui/summary/summary_screen.dart`, `app/lib/ui/summary/summary_actions.dart`, `app/lib/l10n/app_en.arb`
- Delete: `app/lib/ui/registration_section.dart`
- Test: `app/test/ui/accounts/account_filter_test.dart`, `app/test/ui/accounts/accounts_section_test.dart`, `app/test/ui/app_root_test.dart`, `app/test/ui/sign_in_screen_test.dart`, `app/test/ui/settings/…`

**Interfaces:**
- Consumes: `Accounts`, `AppController.removeAccount`, `setPresence`, `toggleOutOfOffice`, `setStatusMessage`.
- Produces:
  - `AccountFilter({required Accounts accounts})`: a dropdown of short names (`accounts.labelFor`) at the left of the summary's app bar and the reconnect screen's app bar. A signed-out account shows a warning icon. Hidden with one account. Selecting calls `accounts.view`.
  - `AppRoot`: no accounts → `SignInScreen` (first run: "Sign in with Microsoft" calls `accounts.add()`; the settings icon opens `AddAccountDialog` for a custom registration). Viewed account signed out → `SignInScreen` in reconnect mode (`session:` given): the account's address, its sign-in button calling `session.signIn`, the `AccountFilter`, and the session's error. Otherwise `SummaryScreen`. Routes pop when the viewed inbox changes identity, not only when it becomes null.
  - `AccountsSection` in Settings replaces the registration section and the Sign out row: a tile per account (address; `registrationCustom(clientId)` under it when custom; "Sign in" when signed out; Remove with a confirmation naming the address) and an "Add account" tile opening `AddAccountDialog` (client ID, tenant ID, the existing help text, Sign in, the waiting and cancel state, `addError`).
  - `summary_actions.dart` presence, Out of Office and status-message actions call the controller's fan-out methods; Settings gets `controller` / `accounts` in place of `session` and `onSignOut`.
  - ARB: add `accountsTitle`, `addAccount`, `removeAccount`, `removeAccountConfirm(address)`, `accountSignedOut`, `problemWrongAccount`, `problemAlreadyAdded`, `problemNoIdentity`, `presenceFailedFor(accounts)`; remove the strings no longer used (`signOut` and its confirmation, `resetToDefaults`, `registrationPublished`, if nothing else uses them).

- [ ] **Step 1: Write the failing widget tests:** `'the filter is hidden with one account'`, `'picking an account in the filter views it'`, `'a signed-out viewed account shows the reconnect screen with the filter'`, `'no accounts shows first-run sign-in'`, `'remove asks, then removes the account'`, `'add account with a custom client ID calls add with it'`, `'an already-added error shows its message'`.
- [ ] **Step 2–4:** Run `cd app && flutter test` (fail), implement, run (pass; whole app suite).
- [ ] **Step 5: Commit** `feat: sign in to several Microsoft 365 accounts and switch between them`.

### Task 12: Verify in the running app and update the docs

**Files:**
- Modify: `CLAUDE.md` (Identity and privacy: accounts, one keyring entry per account, Settings → Accounts), `README.md` (the sign-in and custom registration description; read `~/notes/doc_standards.md` first)

- [ ] **Step 1:** `dart test` in `packages/blick_core`, `flutter test` in `app`, both analyzers: all pass, no issues.
- [ ] **Step 2:** `cd app && flutter build linux`, then run the bundle under `xvfb-run` with `GDK_BACKEND=x11`, `WAYLAND_DISPLAY` unset, `BLICK_DEMO=1`, `BLICK_NON_UNIQUE=1`, and screenshot the summary with the filter on each demo account, plus Settings → Accounts. Expected: two accounts in the filter, distinct workdays, notifications titled `northwind: …` / `tailspin: …`.
- [ ] **Step 3:** Update `CLAUDE.md` and `README.md`.
- [ ] **Step 4: Commit** `docs: accounts in the identity section and README`.
