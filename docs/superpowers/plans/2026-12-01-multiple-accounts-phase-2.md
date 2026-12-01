# Multiple Accounts, Phase 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The account filter gains "All accounts": one workday interleaving every account's meetings, mail and chats, each item tagged with its account, every action routed to the account that owns the item, conflicts computed across accounts.

**Architecture:** The UI stops depending on `Inbox` and depends on a `Workday` interface instead: the surface the screens read and act on. `Inbox` implements it for one account; a new `MergedWorkday` in `blick_core` implements it over every open inbox, merging reads and routing each item action to the inbox that owns the item (looked up by id). Account-level actions that need a sender (new email, new chat, new meeting, free/busy) are not on `Workday`; the UI runs them on `controller.inboxFor(accountId)` after the user picks the sender. Phase 1's per-account machinery (sessions, notifiers, brief, presence fan-out, tray) is unchanged.

**Tech Stack:** Dart 3 / Flutter stable, `material_ui`, `gen_l10n`, `dart test`, `flutter test`.

**Spec:** `docs/superpowers/specs/2026-12-01-multiple-accounts-design.md` (Phase 2 section; Phase 1 is shipped in 0.2.0).

## Global Constraints

- No new network destination, Graph permission or scope.
- An action on an item always runs on the inbox that owns the item; a reply always goes from that account. An action never falls back to another account when the owner is not found: it does nothing and shows the existing `actionFailed` banner.
- With one account, or with one account chosen in the filter, Blick looks and behaves exactly as in 0.2.0 (no tags, no sender picker, conflicts within that account only).
- Material widgets from `material_ui` only; every user-facing string through `app/lib/l10n/app_en.arb`.
- Tests before code. New Dart files carry the two-line `Author: David M. Anderson` / `Built with AI assistance (Claude, Anthropic)` header.
- Conventional Commits, no trailers; internal steps `refactor`/`test`, user-visible ones `feat`. Work in a worktree on the overflow drive (`/media/anderix/overflow/worktrees/blick-dart-<branch>`), branch `all-accounts`. Run `flutter pub get` at the root after any ARB change.
- After every task: core `dart test`, app `flutter test`, `dart analyze packages/blick_core && (cd app && flutter analyze)` clean, `dart format packages app/lib app/test`.

## Decisions this plan makes (the spec leaves them open)

- **Same meeting in two accounts.** A client meeting that invites two of the user's identities appears in both calendars with the same `iCalUId`. The merged view shows both rows (each is a separate invitation with its own response), each tagged, and two meetings with the same `iCalUId` never count as conflicting with each other.
- **Browse lists and search** ("show older", the full mail and chat lists, search) in the merged view query every account and merge by date, each row tagged. Paging keeps a cursor per account.
- **Starred senders in Settings** while viewing All accounts: the list is the union, each tagged; adding a sender there stars it on every account; removing removes it from every account holding it. Starring from a row stars it on the row's account.
- **Undo** in the merged view: the banner shows the most recent undoable action from any account; a bulk action that fanned out shows one combined banner with the summed count, and Undo restores every account's part.
- **Notification click** while viewing All accounts keeps All accounts and opens the item; while viewing one account it behaves as in 0.2.0 (moves the filter to the item's account).
- **"All accounts" as default:** when a second account is added, the view becomes All accounts. The stored view keeps whatever the user last chose.
- **Sender picker** default is the last sender used (persisted globally, key `blick.lastSenderAccount`), else the first account.

## Review Focus

- Two accounts hold the same Teams chat (`chatId` equal, a federated chat): ownership lookup returns the first account in list order and the row shows that account's tag; actions go there. Test in Task 3.
- An item whose owner inbox closed (signed out) while its row was on screen: the action does nothing and shows `actionFailed`; it never runs on another inbox. Test in Task 4.
- A bulk action where one account fails: the other accounts' parts stand, the combined undo restores only what succeeded, and the error banner shows. Test in Task 4.
- Switching between All accounts and one account with a detail pane open: the pane clears unless the selected item belongs to the newly viewed workday. Test in Task 6.
- The same meeting (same `iCalUId`) in two accounts plus a third overlapping meeting: the third conflicts with both copies; the two copies don't conflict with each other. Test in Task 2.

---

### Task 1: The `Workday` interface

**Files:**
- Create: `packages/blick_core/lib/src/inbox/workday.dart`
- Modify: `packages/blick_core/lib/src/inbox/inbox.dart` (`Inbox implements Workday`), `packages/blick_core/lib/src/inbox/mail_actions.dart` (add `isExternalSender`), `packages/blick_core/lib/blick_core.dart`
- Test: `packages/blick_core/test/inbox/inbox_test.dart`

**Interfaces:**
- Produces: `abstract interface class Workday` with exactly the members the UI uses today, signatures copied from `Inbox` (see the inventory below), plus:
  - `void addListener(void Function() listener)`, `void removeListener(void Function() listener)`.
  - `bool isExternalSender(Email email)`: the domain check `bulk_actions_menu.dart:33-53` does today against `userMailDomain`; `Inbox` implements it with its own domain. The bulk menu switches to it.
  - `String? accountIdOfEmail(String emailId)`, `String? accountIdOfChat(ChatMessage chat)`, `String? accountIdOfMeeting(String meetingId)`: `Inbox` returns null.
  - `Future<List<MailFolder>> mailFoldersFor(Email email)` replacing `mailFolders()` at the UI's call sites (`Inbox` ignores the argument).
- Members on `Workday` (reads): `summary`, `currentMeeting`, `remainingLaterToday`, `agendaMeetings`, `allKnownMeetings`, `meetingWithId`, `meetingMatching`, `showingAllEmails`, `lastRefreshFailed`, `pendingUndo`, `transientMessage`, `activeBulkActivity`, `starredSenders`, `reminders`, `workingHours`, `isOutOfOffice`, `customStatusMessage`, `currentPresence`, `currentUserMail`, `currentUserDomain`, `isStarred`, `isStarredName`, `recipientSuggestions`. Item actions: `markRead`, `markUnread`, `setFlagged`, `archiveEmail`, `deleteEmail`, `moveEmail`, `fetchEmailContent`, `downloadAttachment`, `star`, `remind`, `cancelReminder`, `setEmailReadFromBrowse`, `setEmailFlaggedFromBrowse`, `replyAllToEmail`, `forwardEmail`, `markChatRead`, `markChatUnread`, `setChatReadFromBrowse`, `fetchChatThread`, `sendChatMessage`, `respondToMeeting`, `deleteMeeting`, `starSender`, `unstar`. Bulk: `markAllVisibleRead`, `markOtherInboxRead`, `markMeetingNoticesRead`, `markMailingListsRead`, `markExternalSendersRead`, `markAllFromSenderRead`, `markAllWithSubjectRead`, `setFlaggedAllVisible`, `markTodayUnread`, `markFlaggedUnread`, `markTodayChatsUnread`. Lists: `refreshAgenda`, `recentInbox`, `recentChats`, `searchEmails`, `loadWorkingHours`. Banners: `performUndo`, `dismissUndo`, `showTransientMessage`, `dismissTransientMessage`.
- Not on `Workday` (sender-bound, run on a specific `Inbox`): `sendNewEmail`, `startChat`, `scheduleMeeting`, `freeBusy`; and everything controller-only (`refresh`, `reset`, presence setters, `applyPreferences`, …).

- [ ] **Step 1: Write the failing tests:** `'Inbox is a Workday'` (assign an `Inbox` to a `Workday` variable and read `summary`), `'isExternalSender compares the sender domain with the mailbox domain'`, `'an Inbox owns no account ids'`.
- [ ] **Step 2: Run** `cd packages/blick_core && dart test test/inbox/inbox_test.dart`: expect compile failure.
- [ ] **Step 3: Implement** the interface and `implements Workday`; `bulk_actions_menu.dart` uses `isExternalSender`.
- [ ] **Step 4: Run** both suites: expect pass (no app behavior change).
- [ ] **Step 5: Commit** `refactor(core): the workday the screens read, as an interface`.

### Task 2: Conflicts over any set of meetings

**Files:**
- Create: `packages/blick_core/lib/src/logic/conflicts.dart`
- Modify: `packages/blick_core/lib/src/inbox/meetings_store.dart` (use it)
- Test: `packages/blick_core/test/logic/conflicts_test.dart`

**Interfaces:**
- Produces: `List<Meeting> markConflicts(Iterable<Meeting> meetings)`: returns each meeting with `hasConflict` set when it overlaps another meeting that is neither declined nor the same meeting. "The same meeting" is the same `id`, or the same non-empty `iCalUId`. Declined meetings never conflict. `MeetingsStore.recomputeConflicts` calls it.

- [ ] **Step 1: Write the failing tests:** `'overlapping meetings conflict'`, `'a declined meeting never conflicts'`, `'the same meeting in two calendars does not conflict with itself'` (two meetings, different `id`, same `iCalUId`), `'a third meeting conflicts with both copies of a shared meeting'`, `'touching end and start do not conflict'`.
- [ ] **Step 2–4:** Run (fail), implement, run core suite (pass).
- [ ] **Step 5: Commit** `refactor(core): conflicts computed over any set of meetings`.

### Task 3: The merged workday, reading

**Files:**
- Create: `packages/blick_core/lib/src/accounts/merged_workday.dart`
- Modify: `packages/blick_core/lib/blick_core.dart`
- Test: `packages/blick_core/test/accounts/merged_workday_test.dart`

**Interfaces:**
- Consumes: `Workday`, `Inbox` (Task 1), `markConflicts` (Task 2).
- Produces: `class MergedWorkday implements Workday { MergedWorkday(List<({String accountId, Inbox inbox})> accounts); void dispose(); }` — the list is in account order and fixed for the instance's life (the controller builds a new one when the set of open inboxes changes). It listens to every inbox and notifies its own listeners on any change.
  - `summary`: emails of every inbox newest first by `received`, chats newest first by `sent`, `totalUnreadEmails` summed; null only when every inbox's summary is null.
  - `currentMeeting(now)`: the earliest across inboxes. `remainingLaterToday(now)`, `agendaMeetings`, `allKnownMeetings`: merged by start, passed through `markConflicts` over the union of every inbox's `allKnownMeetings` so flags reflect every account.
  - Ownership: `accountIdOfEmail`, `accountIdOfChat` (by `chatId`, else by `id`), `accountIdOfMeeting` scan the inboxes in account order and return the first holder's `accountId`; `meetingWithId`, `meetingMatching(email)` ask the email's owner.
  - `lastRefreshFailed`: any. `activeBulkActivity`: the first non-null. `showingAllEmails`: the first inbox's. `starredSenders`: union by address. `reminders`: union. `isStarred(email)`/`isStarredName`: the owner's answer / any. `recipientSuggestions`: union by address. `isExternalSender(email)`: the owner's answer. `workingHours`, `currentUserMail`, `currentUserDomain`: the first inbox's (the UI uses them only where a sender is known; Tasks 6–7 switch those call sites).
  - Presence reads (`currentPresence`, `isOutOfOffice`, `customStatusMessage`): the first inbox's here; Task 6 adds the Mixed display on top.
  - `transientMessage`: the most recently changed non-null among the inboxes and its own. `pendingUndo`: see Task 4.

- [ ] **Step 1: Write the failing tests** over two `Inbox`es on `DemoGraphApi(domain: 'northwind.example')` and `DemoGraphApi(domain: 'tailspin.example', second: true)` after `refresh()`:
  - `'mail and chats interleave newest first and totals sum'`
  - `'the next meeting is the earliest across accounts'`
  - `'a meeting overlapping another account's meeting is marked on both'`
  - `'ownership finds the account that holds an email, a chat and a meeting'`
  - `'a chat held by two accounts belongs to the first'`
  - `'a change in any inbox notifies the merged workday'`
- [ ] **Step 2–4:** Run (fail), implement, run (pass).
- [ ] **Step 5: Commit** `refactor(core): a workday merged across accounts`.

### Task 4: The merged workday, acting

**Files:**
- Modify: `packages/blick_core/lib/src/accounts/merged_workday.dart`, `packages/blick_core/lib/src/inbox/undo.dart`, the bulk methods that record undo (`packages/blick_core/lib/src/inbox/bulk.dart`, `chat_actions.dart`, `mail_actions.dart`)
- Test: `packages/blick_core/test/accounts/merged_workday_test.dart`

**Interfaces:**
- Produces:
  - `UndoableBulkAction({required String summary, required Future<void> Function() undo, int count = 1, String Function(int count)? describe})`: `count` and `describe` let a merged undo sum counts; the bulk methods pass them (`describe: (n) => 'Marked $n read'` and so on, the strings they use today).
  - Every item action on `MergedWorkday` finds the owner (Task 3) and delegates; with no owner it throws `StateError('no account holds <id>')` so `controller.run` shows `actionFailed` (the Global Constraint forbids a fallback).
  - Bulk actions fan out to every inbox in parallel; the merged workday then takes each inbox's new `pendingUndo` and sets one combined undo: `summary` from the first part's `describe` with the summed `count` (or the single part's `summary` when only one account had anything), `undo` running every part. If any inbox's call threw, the others' parts still form the undo, and the merged workday rethrows the first error after setting it.
  - `pendingUndo`: its own combined undo when set, else the most recent from any inbox. `performUndo` runs what `pendingUndo` shows. `dismissUndo` clears it (and the inbox's, if it came from one).
  - `refreshAgenda`: every inbox, in parallel; a failure in one rethrows after the others finish.
  - `recentInbox({before})`, `searchEmails(query)`: every inbox in parallel, merged newest first; `recentInbox` pages with one shared `before` cursor (each account returns its page older than it). `recentChats({after})`: per-account cursors held in the merged workday keyed by the `Uri` it hands out (a synthetic `Uri` that maps to every account's `nextLink`).
  - `mailFoldersFor(email)`: the owner's.
  - `starSender`/`unstar` (Settings path): every inbox / every inbox holding the address. `star(email)`: the owner.
  - `loadWorkingHours`: every inbox.

- [ ] **Step 1: Write the failing tests:**
  - `'marking an email read goes to its own account only'` (the other inbox's graph records no call)
  - `'an action on an email no account holds fails without touching any account'`
  - `'mark all read fans out and one undo restores both accounts'` (combined summary shows the summed count)
  - `'a bulk action that fails on one account keeps the other's part undoable and reports the error'`
  - `'search merges both accounts newest first'`
  - `'show older pages both accounts by one cursor'`
  - `'archive in one account shows that account's undo in the merged view'`
- [ ] **Step 2–4:** Run (fail), implement, run core suite (pass).
- [ ] **Step 5: Commit** `refactor(core): the merged workday routes actions to their accounts`.

### Task 5: The controller serves a workday

**Files:**
- Modify: `packages/blick_core/lib/src/accounts/account_list.dart` (an "all" view), `app/lib/state/accounts.dart`, `app/lib/state/app_controller.dart`, `app/lib/ui/accounts/account_filter.dart`, `app/lib/l10n/app_en.arb`
- Test: `packages/blick_core/test/accounts/account_list_test.dart`, `app/test/state/accounts_test.dart`, `app/test/state/app_controller_test.dart`, `app/test/ui/accounts/account_filter_test.dart`

**Interfaces:**
- Consumes: `MergedWorkday` (Tasks 3–4).
- Produces:
  - `AccountList.allAccountsView = '*'` stored in `blick.viewedAccount`; `AccountList.add` sets the view to it when the list grows from one account to two; `remove` falls back as today, and to the remaining account when one is left.
  - `Accounts.viewingAll` (bool), `Accounts.viewAll()`; `Accounts.viewed` is null while viewing all; `labelFor` unchanged.
  - `AppController.workday` (`Workday?`): the viewed account's `Inbox`, or while viewing all a `MergedWorkday` over the open inboxes (rebuilt and the old one disposed whenever the set of open inboxes changes; null when none is open). `AppController.inbox` stays for the controller's own per-account work and is renamed nowhere else; the UI moves to `workday` in Task 6.
  - `AppController.inboxFor(String accountId)` (`Inbox?`) for sender-bound actions.
  - `run`/`guard` act on `workday`. `openNotification` keeps All accounts when viewing all (Decision above).
  - `AccountFilter` lists "All accounts" first (ARB `allAccounts`), selected when `viewingAll`.

- [ ] **Step 1: Write the failing tests:** `'adding a second account views all accounts'`, `'removing down to one account views it'`, `'while viewing all, the workday merges every open inbox'`, `'the merged workday is rebuilt when an account signs out'`, `'run acts on the merged workday while viewing all'`, `'a notification click while viewing all keeps all accounts'`, `'the filter offers All accounts first'`.
- [ ] **Step 2–4:** Run (fail), implement, run both suites (pass; the UI still reads `controller.inbox`, which is null while viewing all — Task 6 completes the switch, so an app test that views all and renders the summary belongs to Task 6).
- [ ] **Step 5: Commit** `refactor: the controller serves a workday for one account or all`.

### Task 6: The screens read the workday, with account tags

**Files:**
- Modify: every `app/lib/ui/**` file that reads `controller.inbox` or takes an `Inbox` (summary_screen, summary_actions, detail_pane, selection, bulk_actions_menu, email_row, chat_row, meeting_card, later_meeting_row, presence_menu, agenda, app_root, settings), `app/lib/state/tray_menu.dart`, `app/lib/l10n/app_en.arb`
- Create: `app/lib/ui/accounts/account_tag.dart`
- Test: the matching `app/test/ui/**` files, `app/test/state/tray_menu_test.dart`

**Interfaces:**
- Consumes: `controller.workday`, `Workday.accountIdOf*` (Task 1), `accounts.labelFor`.
- Produces:
  - Every UI read and `run`/`guard` closure is typed on `Workday`; `Selection.refreshed(Workday)`; the detail pane keeps a selection only while the item still belongs to the current workday (`accountIdOf*` non-null in merged view, or present in the single inbox).
  - `AccountTag({required String label})`: a small muted text chip. Rows (email, chat, later meeting, agenda) and the meeting card show it after the title line when `controller.accounts.viewingAll` and `label != null`.
  - Presence menu and tray: when viewing all and the open inboxes disagree on presence (or Out of Office), the label reads `presenceMixed` and the menu lists each account's presence beneath, `"<short name>: <presence>"` (ARB `presenceForAccount`); choosing a presence still fans out as in 0.2.0. With agreement it shows that presence.
  - Settings while viewing all: starred senders as the union with tags (adding stars every account, per Decisions); working hours line hidden.

- [ ] **Step 1: Write the failing widget tests:** `'all accounts shows both accounts' mail interleaved with tags'`, `'one account chosen shows no tags'`, `'acting on a row in the merged view reaches its account'` (mark read on a tailspin email; only tailspin's graph records it), `'switching from all to one account clears a selection from the other account'`, `'presence reads Mixed when accounts disagree and lists each'`, `'the tray reads Mixed when accounts disagree'`.
- [ ] **Step 2–4:** Run (fail), implement, run the whole app suite (pass).
- [ ] **Step 5: Commit** `feat: an All accounts view of every account's workday`.

### Task 7: Sending from a chosen account

**Files:**
- Modify: `app/lib/ui/compose/composer.dart`, `app/lib/ui/meeting/new_meeting_form.dart`, `app/lib/ui/summary/summary_actions.dart`, `app/lib/state/settings.dart` (`lastSenderAccount`), `app/lib/l10n/app_en.arb`
- Test: `app/test/ui/compose/composer_test.dart`, `app/test/ui/meeting/new_meeting_form_test.dart`, `app/test/ui/summary/summary_actions_test.dart`

**Interfaces:**
- Consumes: `controller.inboxFor`, `accounts.sessions`, `labelFor`.
- Produces:
  - `Composer` and `NewMeetingForm` take `List<({String id, String label})>? senders` and `String? initialSender`; when `senders` has two or more entries (only in the merged view, for new messages and new meetings) they show a "From" dropdown (ARB `fromAccount`) and return the chosen id with the result.
  - New email, new chat and new meeting run on `controller.inboxFor(chosenId)`; suggestions, user domain, `currentUserMail` and free/busy come from that inbox and update when the sender changes. `Settings.lastSenderAccount` stores the last one used; the default is it when still an account, else the first account.
  - Replies, forwards, reply-to-chat and email-to-chat never show the picker and run on the item's owner (through `Workday`'s routing for item actions; `EmailToChat`'s `startChat` runs on `inboxFor(owner)`).

- [ ] **Step 1: Write the failing tests:** `'the composer offers a sender only in the merged view'`, `'a new email from the merged view sends from the chosen account'`, `'the last sender is remembered'`, `'switching sender reloads suggestions and free/busy'`, `'a reply in the merged view goes from the email's account without asking'`, `'email to chat starts the chat from the email's account'`.
- [ ] **Step 2–4:** Run (fail), implement, run the app suite (pass).
- [ ] **Step 5: Commit** `feat: choose which account sends a new message or meeting`.

### Task 8: Conflicts and agenda across accounts

**Files:**
- Modify: `app/lib/ui/meeting/conflict_dialog.dart`, `app/lib/ui/summary/summary_actions.dart` (`overlapping`, `resolveConflict`, `_AgendaScreen`), `app/lib/ui/agenda/agenda_view.dart`
- Test: `app/test/ui/meeting/conflict_dialog_test.dart`, `app/test/ui/agenda/…`, `app/test/ui/summary/summary_actions_test.dart`

**Interfaces:**
- Consumes: `Workday.allKnownMeetings`, `agendaMeetings`, `refreshAgenda`, `accountIdOfMeeting`, `markConflicts`.
- Produces:
  - `overlapping(meeting)` uses the same rule as `markConflicts` (same `iCalUId` is not an overlap) over `workday.allKnownMeetings`.
  - `ConflictDialog` rows carry the account tag when viewing all; Accept/Decline/Delete run through `Workday` routing, so each goes to its own account.
  - The agenda screen refreshes through `workday.refreshAgenda()` and shows the merged days, rows tagged when viewing all.

- [ ] **Step 1: Write the failing tests:** `'a conflict across accounts opens a dialog listing both, tagged'`, `'declining in the dialog goes to that meeting's account'`, `'the agenda merges both accounts' days'`, `'a meeting shared by two accounts is not offered as a conflict with itself'`.
- [ ] **Step 2–4:** Run (fail), implement, run the app suite (pass).
- [ ] **Step 5: Commit** `feat: conflicts and the agenda across every account`.

### Task 9: Verify in the running app and update the docs

**Files:**
- Modify: `README.md` (the accounts paragraph gains the All accounts view and the sender choice), `CLAUDE.md` (Layout: `Workday` and `MergedWorkday` in one sentence each)

- [ ] **Step 1:** Both suites and both analyzers: all pass, no issues.
- [ ] **Step 2:** `cd app && flutter build linux`, run under `xvfb-run` with `GDK_BACKEND=x11`, `WAYLAND_DISPLAY` unset, `BLICK_DEMO=1`, `BLICK_NON_UNIQUE=1`; screenshot All accounts (tags visible, mail interleaved; if no second-account meeting in `DemoGraphApi(second: true)` overlaps a first-account meeting, move one so it does, keeping `demo_graph_api_test.dart` green, so a cross-account conflict shows), one account chosen (no tags), the composer's From picker, and the presence menu. Save PNGs to the run's scratch folder.
- [ ] **Step 3:** Update `README.md` and `CLAUDE.md` (read `~/notes/doc_standards.md` first).
- [ ] **Step 4: Commit** `docs: the All accounts view`.
