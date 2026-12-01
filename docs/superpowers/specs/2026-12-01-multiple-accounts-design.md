# Blick Desktop: multiple accounts

## Intent

David works for several clients at once, and each client issues him an account in its own tenant with its own mailbox, calendar and Teams. Blick Desktop holds one account today, so following every client means signing out and in. This change lets Blick hold several Microsoft 365 accounts at the same time, each signed in through its own Entra registration (the published `blick` one or a custom client and tenant ID), and shows them as one integrated workday that can be filtered down to a single account. The desktop goes first; the iOS app follows with the same design, and blick-cli only if it comes cheap afterwards.

## Goals

Any number of accounts, each with its own registration fixed at the time it is added. One dashboard across all of them: meetings, unread mail and chats interleaved, every item tagged with its account, every action routed to the account that owns the item. A filter that narrows the dashboard to one account. Notifications from every account. One presence: setting a status sets it on every account. A meeting in one tenant that overlaps a meeting in another shows as a conflict.

## Non-goals

Guest access, where David's own identity signs into a client tenant without a mailbox there: every account is client-issued, with its own mailbox. Per-account app settings: reminders, nudges, the morning brief, Bogenzeit, the combined inbox and offline outside working hours stay global. Moving an item between accounts, such as forwarding a client's email from another client's account by drag. iOS and blick-cli, which get their own designs once this ships.

## Anti-goals

Any new network destination, telemetry or Graph permission; each account requests the scopes Blick requests today, so a tenant that approved Blick stays approved. A token outside the Secret Service. One account's expired sign-in, failed refresh or throttling taking the others down with it. An action reaching the wrong tenant: a reply, RSVP, mark-read or delete always goes through the account the item came from.

## Constraints

The published registration (client `0ce3820d-db53-4b2e-9621-6c4ccc086d5a`, authority `organizations`) and the loopback PKCE sign-in stay as they are; a custom registration still needs `http://localhost` under Mobile and desktop applications. Each account signs in through the system browser, so adding a second client account while the browser holds a session for the first must reach the account picker; the authorize request sends `prompt=select_account` when adding an account. The pub workspace layout, `material_ui`, `gen_l10n` and tests written before code hold as the repo's `CLAUDE.md` describes them.

## Approaches

Three ways were weighed, and David picked the first. One `Inbox` per account with a merged view on top keeps each account's `Inbox`, its actions and their tests as they are, and adds a layer that merges what the inboxes show and routes each action back to the owning inbox; the filter only changes which inboxes feed the merge. Making `Inbox` itself multi-account would rewrite `inbox.dart` and every `*_actions.dart` so items carry an account, with nothing visible gained. An account switcher first and a merged view later is the safest first release, but its "current account" plumbing and switcher UI would be thrown away when the merge arrives.

The work comes in two phases, each releasable. Phase 1 builds the foundation and shows one account at a time through the filter; phase 2 adds the merged "All accounts" view. The filter is one control across both phases: with one account chosen it is the switcher, and phase 2 adds the "All accounts" choice.

## Phase 1: several accounts, one shown at a time

**Accounts.** An account is a stable local ID (generated when added), its registration (client ID and tenant), and the user's address and display name read from Graph after sign-in. The list lives in preferences; its tokens live in the Secret Service under a key carrying the account ID. An account's identity is the directory and user it signed into, the `tid` and `oid` claims of the ID token, never the registration's tenant (the published one is `organizations` for everyone). Adding an identity already in the list is refused with a message saying it is already added; to give it a different registration, remove it first. Signing an expired account back in sends its address as `login_hint`, and a sign-in that returns a different `tid` and `oid` is rejected without storing its tokens, so one account's tokens never land under another.

**Settings.** The custom Azure registration section becomes an Accounts section: each account by address with its registration shown when custom, a sign-in action when its tokens have expired, and Remove. "Add account" takes an optional client ID and tenant ID (blank means published) and runs the browser sign-in. A registration is changed by removing the account and adding it again. Removing an account ends its presence session while its tokens still work, clears its tokens and its stored data, and drops it from the list. Sign out of everything is Remove for each account.

**Upgrade.** The existing single account becomes the first account with no new sign-in: the `blick.tokens` entry, `customClientId` and `customTenantId`, and the account-scoped preference keys move under the new account's ID.

**Per-account storage.** Each `Inbox` gets a `KeyValueStore` namespaced by account ID, so starred senders, email reminders, the new-message tracker, and preferred and automatic presence state belong to their account. Settings stay global, "show all emails" among them: `AppController` pushes it onto every inbox, and its key is not moved on upgrade.

**Running.** `AppController` holds one `Session` (registration, token store, `AuthSession`, sign-in state and error) and one `Inbox` per account, opens an inbox for every signed-in account, and refreshes them all on the existing timer, on focus and after resume. A `SignInRequired` marks only that account as needing sign-in; its inbox closes and the rest keep running. The window focus and user-present signals feed every inbox.

**Dashboard.** A filter at the top of the summary lists the accounts by short name (the part of the address after `@`, without the top-level domain, e.g. `contoso`) and shows the chosen account's workday exactly as today. The choice persists. With one account, the filter is hidden and Blick looks as it does now. Compose and New meeting send from the account being viewed. An account needing sign-in shows a sign-in prompt in place of its workday.

**Presence.** Every presence choice in the menu and the tray (the six presences, reset to automatic, Out of Office, the custom status message) applies to every signed-in account, and the menu shows the result read back from the account being viewed. A change that fails on some accounts keeps what succeeded on the others and shows a banner naming the accounts it failed on. Each account keeps its own presence session alive on refresh. Offline outside working hours follows each account's own mailbox working hours.

**Notifications and tray.** Meeting reminders, nudges and the morning brief come from every account; with more than one account, each notification names its account's short name, and clicking one opens the item with the filter moved to its account. The morning brief is one notification covering every account: `DailyBrief.compose` gets every account's meetings and the summed unread counts, and the first meeting in its title carries its account's short name when there is more than one account. The tray shows the unread count across all accounts and the next meeting across all accounts.

**Demo.** `BLICK_DEMO=1` runs two made-up accounts, so both phases can be seen without a tenant.

## Phase 2: the integrated workday

**All accounts.** The filter gains "All accounts", the default once there is more than one account. The merged view interleaves the inboxes: meetings by start time, unread mail by received time, chats by last activity, the combined mail-and-chats list by time. The next meeting card is the earliest across accounts. Each row and card carries its account's short name as a small tag, shown only in the merged view. Counts and section captions sum across accounts; "show all emails" and "show older" apply to every account. The presence menu and the tray show the presence when every account agrees, and otherwise read "Mixed" with each account's presence listed beneath it by short name.

**Routing.** Every item keeps its account ID, and every action on an item goes to the owning inbox. A bulk action (mark today's mail unread, restore chats, the selections in the bulk menu) fans out to each inbox for its own items, and its undo restores each. Transient banners from any inbox show in the merged view. Compose and New meeting in the merged view ask which account to send from, defaulting to the last one used; a reply always goes from the account the item came from.

**Conflicts.** Conflict flags in the merged view are computed over every account's meetings, so a Contoso meeting overlapping a Fabrikam meeting is marked on both. The conflict dialog lists meetings from any account, each tagged, and declining one goes through its own account. Filtered to one account, conflicts are that account's only, as today.

**Agenda and scheduling.** The seven-day agenda merges every account's days. Free/busy in New meeting covers the sending account's calendar only; overlap with another account's meetings shows as a conflict once the meeting exists.

## Left to the builder

Where the merge layer lives (a class in `blick_core` alongside `Inbox`, or in `app/lib/state`), as long as it is testable without Flutter. The exact shape of the account and session classes, the namespacing scheme for preference keys, and the token-store key format. How the filter looks on a narrow and a wide window, and how the account tag looks on a row. Whether accounts refresh in parallel or staggered. The order of work inside each phase.
