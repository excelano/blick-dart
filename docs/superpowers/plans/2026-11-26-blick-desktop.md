# Blick Desktop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Flutter Linux app with feature parity to `excelano/blick-ios`, packaged as `blick-desktop` for apt.

**Architecture:** A pub workspace in Unitempo's shape. `packages/blick_core` is pure Dart: sign-in, the Graph client, models, the Klartext port, every piece of BlickKit logic and the domain state of `Inbox.swift`, tested with `dart test`. `app/` is Flutter: platform services (secure storage, settings, notifications, tray), the screens, and Debian packaging.

**Tech Stack:** Dart 3.10+, Flutter stable (`~/.local/share/flutter`), `material_ui`, `http`, `crypto`, `flutter_secure_storage`, `shared_preferences`, `dbus` (StatusNotifierItem tray), `window_manager` 0.5, `flutter_local_notifications`, `flutter_widget_from_html_core`, `file_selector`, `url_launcher`, `path_provider`.

**Spec:** `docs/superpowers/specs/2026-11-26-blick-desktop-design.md`

**Sources being ported:** iOS app at `~/repos/m365/blick-ios` (`FEATURES.md` is the parity checklist), Klartext at `~/repos/communication/klartext`, the Flutter template at `~/repos/communication/unitempo`. Each task names the Swift files it ports; their tests are ported with them.

## Global Constraints

- Network destinations: `graph.microsoft.com` and `login.microsoftonline.com` only.
- Default registration: client ID `0ce3820d-db53-4b2e-9621-6c4ccc086d5a`, tenant `organizations`; a custom client ID and tenant ID replace them.
- Scopes: `User.Read Mail.ReadWrite Mail.Send Calendars.ReadWrite MailboxSettings.ReadWrite Chat.ReadWrite Chat.Create Presence.ReadWrite offline_access openid profile`. No others.
- Redirect: `http://localhost:<free port>/` (listener bound to 127.0.0.1), PKCE S256.
- Tokens only in `flutter_secure_storage`; never in preferences, logs or files.
- Display name `Blick`; application ID `com.excelano.blick`; apt package and binary `blick-desktop`.
- Brand: navy `#0D2D5B`, darker `#06142A`, cyan `#00ADEE`, cyan dim `#0072A4`, muted `#6A8899`.
- Material from `package:material_ui`, never `package:flutter/material.dart`.
- Every user-facing string in `app/lib/l10n/app_en.arb`; English only.
- Every Dart, C++ and shell source file opens with `// Author: David M. Anderson` and `// Built with AI assistance (Claude, Anthropic)` (`#` for shell), as Unitempo's do. Generated files excepted.
- Comments minimal; no deliberation in source.
- Commits: Conventional Commits, no trailers.

## Review Focus

- A refresh token that has expired or been revoked: the app returns to the sign-in screen with a message instead of looping on 401s. Test in Task 2 (`AuthSession` throws `SignInRequired` on `invalid_grant`).
- Graph throttling (429 with `Retry-After`) and transient 5xx: one retry after the stated delay, then the orange "Couldn't reach Microsoft" banner. Test in Task 3.
- A `$batch` where some operations fail: only those rows revert. Test in Task 4 (`batchMarkRead` returns the failed ids) and Task 7 (bulk mark-read reverts only failed rows).
- An all-day event or one in a non-UTC mailbox zone: start and end land on the right local day. Test in Task 4 (`parseGraphDate` with `timeZone`).
- The window closed while a refresh or a send is in flight: the app keeps running in the tray and the operation completes. Covered in Task 8 (close hides, quit exits).

---

### Task 1: Scaffold the workspace

**Files:**
- Create: `pubspec.yaml` (workspace: `app`, `packages/blick_core`), `.gitignore` (Unitempo's, with `/dist/`, `/ship.toml`, `.dart_tool/`), `CLAUDE.md` (layout, toolchain, commands, rules, as Unitempo's), `ship.toml` (`repo = "excelano/blick-dart"`, `kind = "flutter"`, `[flutter] app = "app"`), `packages/blick_core/{pubspec.yaml,lib/blick_core.dart,test/smoke_test.dart,analysis_options.yaml}`, `app/` via `flutter create --platforms=linux --org com.excelano --project-name blick_desktop app`, `app/l10n.yaml`, `app/lib/l10n/app_en.arb`, `app/lib/{main.dart,app.dart}`, `packaging/icon/{AppIcon.svg,render.sh}` (from `blick-ios/Icon/AppIcon.svg`).

- [ ] Write `test/smoke_test.dart` in core asserting `blickCoreVersion` is non-empty; run `dart test` (fails), add the export, run (passes).
- [ ] `flutter create`, switch to `material_ui`, set `appName = 'Blick'` and the GTK window title, application ID `com.excelano.blick`, binary name `blick-desktop` in `linux/CMakeLists.txt`.
- [ ] Verify: `flutter pub get`, `dart analyze packages/blick_core`, `(cd app && flutter analyze && flutter test)`, `(cd app && flutter build linux)` all succeed.
- [ ] Commit `build: scaffold the Blick Desktop workspace`.

### Task 2: Sign-in (core)

Ports Unitempo `packages/unitempo_core/lib/src/auth/{oauth,pkce}.dart` and the registration rules of `blick-ios/Blick/Services/AuthService.swift` and `BlickKit/{GraphScopes,PublishedConfig}.swift`.

**Files:** `packages/blick_core/lib/src/auth/{pkce.dart,oauth.dart,registration.dart,token_store.dart,auth_session.dart}`, tests under `test/auth/`.

**Interfaces (produces):**
- `class Registration { final String clientId; final String tenant; static const published; bool get isPublished; Uri get authorizeUrl; Uri get tokenUrl; }`
- `const List<String> graphScopes` (the Global Constraints list)
- `class TokenSet { String accessToken; String refreshToken; DateTime expiresAt; String? idToken; Map<String,Object?> toJson(); factory fromJson }`
- `abstract interface class TokenStore { Future<TokenSet?> read(); Future<void> write(TokenSet t); Future<void> clear(); }` and `MemoryTokenStore` for tests
- `Future<TokenSet> signInInteractive(Registration r, {required Future<void> Function(Uri) openBrowser, http.Client? client, DateTime Function()? now})`
- `class AuthSession { AuthSession(Registration, TokenStore, {http.Client?, DateTime Function()? now}); Future<String> accessToken(); Future<bool> get isSignedIn; Future<void> signOut(); }`; refreshes when fewer than 5 minutes remain; throws `SignInRequired` on `invalid_grant` or a missing token and clears the store.
- `class SignInRequired implements Exception`

- [ ] Tests: PKCE challenge vector (RFC 7636 appendix B), authorize URL carries client_id, scope, code_challenge, `prompt=select_account`; loopback flow against a fake token endpoint returns a `TokenSet`; `accessToken()` refreshes near expiry and writes the new set; `invalid_grant` throws `SignInRequired` and clears; custom tenant changes both URLs.
- [ ] Implement, run `dart test test/auth`, commit `feat(core): sign in with Microsoft through the system browser`.

### Task 3: Graph transport (core)

Ports `BlickGraph/Sources/BlickGraph/GraphCore.swift`.

**Files:** `packages/blick_core/lib/src/graph/{graph_http.dart,graph_dates.dart,graph_error.dart}`, tests.

**Interfaces (produces):**
- `class GraphHttp { GraphHttp(Future<String> Function() token, {http.Client? client, Future<void> Function(Duration)? sleep}); Future<Map<String,dynamic>> get(String path, {Map<String,String> query, Map<String,String> headers}); Future<Map<String,dynamic>> getUrl(Uri nextLink); Future<Map<String,dynamic>?> post(String path, Object? body, {Map<String,String> headers}); Future<void> patch(String path, Object body); Future<void> delete(String path); Future<List<int>> getBytes(String path); Future<List<BatchResult>> batch(List<BatchRequest> requests); }`
- `class BatchRequest { String id; String method; String url; Object? body; }`, `class BatchResult { String id; int status; }`
- `class GraphError implements Exception { int status; String method; String path; String? code; }`
- `DateTime? parseIso8601(String)`, `DateTime parseGraphDate(String dateTime, String timeZone)` (Graph's zone names, Windows and IANA, with UTC fallback)

- [ ] Tests: bearer header present; 429 with `Retry-After: 2` sleeps 2s and retries once; 503 retries once; second failure throws `GraphError`; batch chunks at 20 and maps statuses; `parseGraphDate("2026-11-26T09:00:00.0000000","UTC")` and `"Pacific Standard Time"` give the right UTC instants.
- [ ] Implement, run, commit `feat(core): Microsoft Graph transport with retry and batching`.

### Task 4: Models and Graph APIs (core)

Ports `Blick/Services/GraphClient.swift`, `Blick/Services/GraphTypes.swift`, `Blick/Models/*.swift`, `BlickGraph/Sources/BlickGraph/{GraphPresence,GraphFilters,GraphText}.swift`, `BlickKit/Presence.swift`.

**Files:** `packages/blick_core/lib/src/model/{email.dart,meeting.dart,chat.dart,presence.dart,mail_folder.dart,recipient.dart,outgoing_attachment.dart,email_content.dart,working_hours.dart,inbox_item.dart}`, `packages/blick_core/lib/src/graph/{graph_api.dart,mail_api.dart,calendar_api.dart,chat_api.dart,presence_api.dart,filters.dart}`, tests with JSON fixtures under `test/graph/fixtures/`.

**Interfaces (produces):** one `GraphApi` facade class holding `GraphHttp` and the user identity, with one method per Swift `GraphClient`/`GraphPresence` method, same names in lowerCamelCase and the same parameters (e.g. `Future<({Meeting? next, List<Meeting> laterToday})> todaysMeetings()`, `Future<({List<Email> emails, int totalCount})> unreadEmails({int top = 20})`, `Future<Set<String>> batchMarkRead(List<String> ids)`, `Future<String> moveMessage(String id, String toFolder)`, `Future<({List<ChatMessage> chats, Uri? nextLink})> recentChatsPage(Uri? nextLink)`). Watch-only and snapshot methods (`GraphWatchData`, `GraphSnapshot`) are not ported. Models mirror the Swift structs field for field, immutable with `copyWith`.

- [ ] Tests per API file: request path and query match the Swift source; fixture JSON decodes; `isUnreadChat`, `isAttendableMeeting`, `todayMeetingWindow` vectors; partial batch failure returns only failed ids; `moveMessage` returns the new id.
- [ ] Implement, run, commit `feat(core): mail, calendar, chat and presence over Graph`.

### Task 5: Klartext in Dart (core)

Ports `~/repos/communication/klartext/Sources/Klartext/*.swift` and `Sources/KlartextUI/{TrackingPixel,EmailLink}.swift`, with `Tests/KlartextTests` including the `Corpus`.

**Files:** `packages/blick_core/lib/src/klartext/*.dart` (one per Swift file), `test/klartext/` with the corpus copied.

**Interfaces (produces):** `ParsedBody parseEmailBody(String html, {KlartextOptions options})`, `String previewText(String html)`, `bool isUserFacingAttachment(...)`, `bool isTrackingPixel(...)`, matching the Swift names.

- [ ] Port the tests first; run (fail); port; run (pass); commit `feat(core): read email bodies as clean text`.

### Task 6: Workday logic (core)

Ports `BlickKit/Sources/BlickKit/{RelativeTime,MeetingTimeLabel,WorkingHours,NewMessageTracker,StarredSenderStore,SolarClock,EmailAddressValidation,FreeBusy,RecipientSuggest,AutomaticPresence,PreferredPresenceStore,DailyBrief,ReminderPreset,PresenceStyle}.swift` and `Blick/Utilities/{SubjectNormalizer,AppTimeFormatting}.swift`, with their tests in `BlickKit/Tests`.

**Files:** `packages/blick_core/lib/src/logic/<snake_case of each>.dart`, tests. Stores take a `KeyValueStore` interface (`String? getString(k)`, `Future<void> setString(k,v)`, `remove`) instead of UserDefaults, with `MemoryKeyValueStore` for tests.

- [ ] Port tests; fail; port; pass; commit `feat(core): the workday logic behind meetings, presence and nudges`.

### Task 7: The inbox (core)

Ports `Blick/Services/Inbox.swift` minus the watch relay, intents, Focus and badge sections, plus `MeetingNotifications`, `MessageNotifications`, `DailyBriefNotification`, `EmailReminders` as calls on an injected interface.

**Files:** `packages/blick_core/lib/src/inbox/{inbox.dart,inbox_state.dart,undo.dart,bulk.dart,meetings_store.dart,notifier.dart}`, tests with a fake `GraphApi`.

**Interfaces (produces):**
- `abstract interface class Notifier { Future<void> scheduleMeetingReminders(List<Meeting>); Future<void> clearMeetingReminders(); Future<void> showNewMessages(List<InboxItem>); Future<void> scheduleDailyBrief(DateTime at, String body); Future<void> scheduleEmailReminder(Email, DateTime); Future<void> cancelEmailReminder(String id); }`
- `class Inbox` with `addListener/removeListener`, every public property and action from the Swift class listed in its MARK sections other than those excluded above, same names.

- [ ] Tests: refresh fills meetings, chats and emails and clears `lastRefreshFailed`; a Graph error sets it; optimistic mark-read reverts on failure; bulk mark-read reverts only failed ids and offers undo for 8 s; undo after move uses the returned id; RSVP marks matching invite emails read; conflict detection; working-hours presence reconciliation.
- [ ] Implement, run, commit `feat(core): the inbox that holds the workday and its actions`.

### Task 8: Platform services and sign-in screen (app)

**Files:** `app/lib/platform/{secure_token_store.dart,prefs_store.dart,desktop_notifier.dart,tray.dart,status_item.dart,browser.dart}` (the tray ports `~/repos/m365/blick-cli/cmd/blick/{statusitem,tray}.go` to the `dbus` package), `app/lib/state/{settings.dart,app_controller.dart}`, `app/lib/ui/sign_in_screen.dart`, `app/lib/ui/settings/registration_section.dart`.

- [ ] `AppController` owns `AuthSession`, `GraphApi`, `Inbox`, and switches between sign-in and summary; `SignInRequired` returns to sign-in with a message. Window close hides to tray; tray menu has next meeting, counts, presence choices, Out of Office, Show, Quit. A 5-minute refresh timer runs while hidden.
- [ ] Widget tests: sign-in screen shows the button and the settings gear; saving a custom registration signs out and rebuilds the session.
- [ ] Commit `feat: sign in, tray and desktop notifications`.

### Task 9: The summary screen (app)

Ports `Blick/Views/{SummaryView,MeetingCard,LaterMeetingRow,EmailRow,ChatRow,InboxBanners,BulkActionsMenu,PresenceMenu,CustomMessageSheet,RsvpButton,MeetingContextMenu,EmailDispositionMenu,EmailReminderMenu,SummaryDetailPane}.swift`. Long-press menus become right-click menus; swipes become row buttons. Window width ≥ 900 px gives the split view.

- [ ] Widget tests against a demo inbox (port `BlickKit/DemoSnapshot.swift`, reachable with `BLICK_DEMO=1`): sections render, RSVP buttons call the inbox, undo banner appears after bulk mark-read, error banner shows when `lastRefreshFailed`.
- [ ] Commit `feat: the workday summary`.

### Task 10: Previews and compose (app)

Ports `Blick/Views/{MessagePreviewSheet,ComposeView,ComposerBodyStyle,QuickLookPreview}.swift`.

- [ ] Email preview: Text (Klartext) and Web View (`flutter_widget_from_html_core`, remote images blocked until "Load images"), attachments open or save via `file_selector`, recipients line, mark unread, reply, forward, archive, move, delete, remind me. Chat preview: transcript back to your last message, "Earlier messages are in Teams", reply, mark unread.
- [ ] Composer: chat or email, To/Cc/Bcc with type-ahead, off-organization warning, validation, attachments, cross-channel reply.
- [ ] Widget tests for the text/HTML toggle and the composer's validation; commit `feat: read, reply and compose`.

### Task 11: Agenda, scheduling, lists and settings (app)

Ports `Blick/Views/{AgendaView,NewMeetingView,ConflictResolutionSheet,EmailListView,ChatListView,BrowseListSupport,StarredSendersView,MoveToFolderSheet,SettingsView}.swift`.

- [ ] Settings carries meeting reminders, new email and new chat nudge scope, morning brief, combined list, offline outside working hours, Bogenzeit with typed coordinates, starred senders, custom registration, sign out.
- [ ] Widget tests for the agenda grouping and the settings toggles; commit `feat: agenda, scheduling, full lists and settings`.

### Task 12: Debian package

Adapts Unitempo `packaging/debian/*` and `packaging/linux`.

- [ ] `packaging/debian/build-deb.sh` writes `dist/blick-desktop_<version>_<arch>.deb` with `/usr/bin/blick-desktop`, the `.desktop` file, icons, and `Depends` on `libsecret-1-0`, `libgtk-3-0`.
- [ ] Verify: build the deb, `lintian` clean apart from the overrides, install into a scratch root with `dpkg-deb -x`, run the binary under `xvfb-run` with `BLICK_DEMO=1` and confirm the window comes up.
- [ ] Commit `build: package Blick Desktop for Debian`.
