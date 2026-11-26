# Blick Desktop: design

## Intent

Blick Desktop is the Flutter build of Blick for the Linux desktop: the user's Microsoft 365 workday (meetings, unread mail, Teams chats, presence) in one window, with the same triage, reply and scheduling actions the iOS app has. It ships as a Debian package through apt. The core is pure Dart with no Flutter dependency, so an Android build stays possible later without a rewrite. David liked how Unitempo came out in Flutter, and this repo follows its shape.

## Goals

Feature parity with `excelano/blick-ios` as `FEATURES.md` there describes it, on a desktop surface. That covers meetings (next meeting card, later today, a seven-day agenda, conflicts and their resolution, RSVP from every surface, needs-reply pills, invite-email matching and auto-mark-read, copy link or organizer, delete, scheduling with a Teams link and free/busy), notifications (meeting reminders, new mail and chat nudges for starred senders or everyone, the morning brief, remind-me on an email), mail (the unread front with its 20 cap and "show all", flags, starred senders and the starred filter, the preview with text and HTML views and blocked remote images, attachments, recipients, mark read and unread, reply, forward, every bulk action with selective revert, restore today's or flagged mail to unread, archive, move, delete, the eight-second undo, the full list with search and "show older"), Teams chats (the unread front, participants, the preview back to your last message, the "earlier messages are in Teams" link, mark read and unread, reply, open in Teams, copy link, restore today's chats, the not-shown captions, the combined mail-and-chats list, the full list with "show older"), compose (new email or chat, cc and bcc, type-ahead, the off-organization warning, forward, cross-channel reply, attachments), presence (the six presences, Out of Office, reset to auto, custom status message, Offline outside working hours), settings (every iOS setting that has a desktop meaning, starred senders, Bogenzeit, the custom Azure registration and its reset, sign out) and the iPad split view when the window is wide.

## Non-goals

No Siri or App Intents, no Apple Watch, no Focus filters, no Control Center: Linux has no equivalent. No README, SECURITY, IT-approval document or website page in this round. No release: the work stops at a `.deb` built locally. No German strings yet, though every string goes through `gen_l10n` so adding them later is translation only.

## Anti-goals

Any network destination other than Microsoft Graph and the Microsoft identity endpoints. Any analytics, telemetry or off-device logging. A new Graph permission: the app requests what iOS requests (`User.Read`, `Mail.ReadWrite`, `Mail.Send`, `Calendars.ReadWrite`, `MailboxSettings.ReadWrite`, `Chat.ReadWrite`, `Chat.Create`, `Presence.ReadWrite`, plus `offline_access openid profile`), so every tenant that already approved Blick stays approved. A token in plain text on disk.

## Constraints

Sign-in uses the published `blick` Entra registration (client ID `0ce3820d-db53-4b2e-9621-6c4ccc086d5a`, authority `organizations`) through the system browser with PKCE and a loopback redirect to `http://localhost:<port>/`. The registration carries `http://localhost` under Mobile and desktop applications, and Entra accepts any port there. Settings lets the user replace the client ID and tenant ID with their own registration and reset to the published one, as iOS does.

Flutter stable at `~/.local/share/flutter`. Material widgets come from the `material_ui` package, not `package:flutter/material.dart`, as in Unitempo. The display name is "Blick", the application ID is `com.excelano.blick`, and the apt package and binary are `blick-desktop`, so the app installs beside blick-cli's `blick` without a conflict. Brand colors are navy `#0D2D5B` and cyan `#00ADEE`, with `#06142A`, `#0072A4` and `#6a8899` as the darker, dimmed and muted tones.

## Approaches

Three ways of building it were weighed. A straight port that keeps Swift's layering (an `Inbox` god-object, views calling it) would be fastest to transcribe but drags iOS-specific structure into Dart and leaves nothing testable without Flutter. A web view shell over a web build was rejected because Flutter on Linux has no mature embedded web view and it would abandon the Unitempo shape David liked. The chosen approach is Unitempo's: a pub workspace with `packages/blick_core` (pure Dart: auth, token refresh, the Graph client, models, the Klartext port, every piece of logic from BlickKit and the domain logic in `Inbox.swift`) tested first with `dart test`, and `app/` (Flutter: state over the core, screens, tray, notifications, packaging). David approved the recommended answers to all ten up-front questions, which fixed this layout, the names, the registration, the scope list and the scope of the round.

## Decisions taken with David

The tray replaces the widget and Control Center: a tray icon showing the unread count, a menu with the next meeting, unread counts, the presence choices and Out of Office, and show or quit. Closing the window keeps Blick running in the tray and refreshing, which replaces iOS background refresh. Desktop notifications replace iOS local notifications. Recipient suggestions come from addresses already seen in fetched mail and chats, with no contact picker and no `People.Read`. Bogenzeit takes its place from coordinates or a city the user enters in Settings, never from a location service. The email preview defaults to cleaned text from a Dart port of Klartext; its HTML view renders through a Flutter HTML widget with remote images blocked until the user loads them for that message.

## Left to the builder

Package choices within those decisions: `flutter_secure_storage` (libsecret) for tokens and `shared_preferences` for settings as in Unitempo, `tray_manager` for the tray, `flutter_local_notifications` for notifications, `flutter_widget_from_html_core` for the HTML view, `file_selector` for attachments and `url_launcher` for Teams links and the browser. The arrangement of screens on a desktop window, where iOS long-press menus become right-click context menus and swipes become buttons or keyboard shortcuts. The icon, drawn from the iOS `Icon/AppIcon.svg`. The Debian packaging, adapted from Unitempo's `packaging/debian`.
