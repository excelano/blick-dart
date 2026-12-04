# Blick for Linux, Windows and Android: Privacy Statement

Blick is an app for Linux, Windows and Android that reads from and writes to your Microsoft 365 accounts on your behalf. This document is the canonical statement of what it does and does not do with your data. The repository is open source so that every claim here can be checked against the code.

## What stays on your device

When Blick refreshes, it fetches calendar events, unread email, Teams chats and your presence from the Microsoft Graph API with each account's own credentials. That data is held in memory long enough to show it, and is fetched again on the next refresh rather than kept between runs. On Android, Blick also refreshes in the background while it is closed, about every 15 minutes or as often as Android allows, so that its notifications arrive; that refresh makes the same requests as one in the open app.

Each account's Microsoft sign-in tokens are stored separately, under a key for that account: on Linux in Blick's item in your desktop's Secret Service (GNOME Keyring, KWallet or another provider), on Windows in a file in Blick's application data folder, encrypted for your Windows user with the Data Protection API, and on Android in Blick's private storage, encrypted with a key held in the Android Keystore.

Blick keeps a settings file in your user account's application data, or on Android in Blick's private storage, which Android's backup to your Google account leaves out. It holds the list of accounts you have added, with each one's address, display name and the app registration it signs in with; your choices in Settings; for each account the senders you have starred, a Teams status you have pinned with the time that pin expires, and the message identifiers it uses to tell a new message from one you have already seen. If you turn on Bogenzeit, the latitude and longitude you type in are kept there too, to compute solar times for your meetings; Blick never asks the operating system for your location. Removing an account deletes its tokens and its entries, and uninstalling Blick removes the rest.

Notifications you turn on, for meeting reminders, new mail and chats, and the morning brief, are shown by your desktop's notification service or by Android. Their text, such as a sender and a subject, appears there and stays in the notification history the system keeps, under its own settings.

When you open an attachment, Blick writes it to your temporary folder and hands it to the application your computer uses for that kind of file. When you save one, it is written where you choose.

Try a sample workday, on the first screen, shows made-up accounts held in memory, and sends nothing anywhere.

## What leaves your device

**Sign-in.** Adding an account opens Microsoft's sign-in page in your web browser. Blick never sees your password. The browser hands the result back to Blick over a loopback address on your own device (`http://localhost`), protected by PKCE, and Blick exchanges it for tokens at `login.microsoftonline.com`.

**Microsoft Graph API calls.** Every request Blick makes goes to `graph.microsoft.com` or to `login.microsoftonline.com` for sign-in and token renewal. Each carries the access token of one account and returns the calendar, mail, chat and presence data that account can see. When you act on something, the write goes to the same destinations through the account the item came from; a token is never used for another account's data. Blick adds no headers, identifiers or analytics of its own to this traffic.

**What you choose to open.** An email's remote images are held back until you choose to load them for that message. Loading them fetches them from wherever the sender put them, as any mail client does. A link, a Teams meeting's join link or a chat you open in Teams goes to your web browser or the Teams app, and from there is that application's business.

**Nothing else.** Blick makes no other network requests: no analytics, no crash reporting, no telemetry, no logging that leaves the device, and no third-party SDK that would. There is no Excelano server for it to talk to. This is enforced by the absence of code, not by a policy that depends on the developer behaving well.

## Writes

Blick writes to your Microsoft 365 account only in response to something you do. From email you can mark messages read or unread, flag them, move them to a folder, reply, forward and send new mail. From the calendar you can RSVP to an invitation, remove an event and schedule a meeting. You can send and mark Teams chat messages, start a new chat, set your Teams presence and status message, and turn Out of Office on or off. Each write follows a click, a keystroke or a menu choice, in the window or the tray menu, and opening an unread message marks it read, as Outlook does. The one write Blick makes on its own is one you ask for in Settings: if you turn on going offline outside your working hours, it sets your presence at those times.

The Microsoft 365 permissions Blick requests match that surface and are the same as Blick for iPhone's, so an organization that approved one has approved the other: `Mail.ReadWrite` and `Mail.Send` for email, `Calendars.ReadWrite` for meetings and RSVP, `MailboxSettings.ReadWrite` for Out of Office, `Chat.ReadWrite` and `Chat.Create` for Teams chats, and `Presence.ReadWrite` for your Teams status. Sign-in also uses `User.Read` and the standard `openid`, `profile` and `offline_access`.

## What Blick does not collect

Blick does not collect Microsoft 365 content, usage events, screen views, clicks, feature counts, crash reports, performance metrics, diagnostic logs, device identifiers, advertising identifiers, installation identifiers or anything else. Nothing is sent to Excelano.

## Outside the app's control

On Windows, Windows Error Reporting can send a report to Microsoft when an app crashes, under the diagnostic-data setting in **Settings > Privacy & security > Diagnostics & feedback**, and Microsoft shows developers aggregate failure data for their Microsoft Store apps. Blick neither collects nor sends this data, and the repository contains no code that touches it, but the developer account may still see aggregate crash signatures. That setting applies to every app on the computer. On Android, Google Play's Android vitals collects crash and app-not-responding data for apps installed from Play when the phone's usage and diagnostics setting allows it, and shows developers aggregate figures. Blick does not touch that data either.

## How to verify the claims yourself

The full source is at [github.com/excelano/blick-dart](https://github.com/excelano/blick-dart). The dependencies are listed in `app/pubspec.yaml` and `packages/blick_core/pubspec.yaml`, and none of them is an analytics or crash-reporting SDK. Every Graph request is built in `packages/blick_core/lib/src/graph/`, and every sign-in request in `packages/blick_core/lib/src/auth/`. A search of `app/lib` and `packages/blick_core/lib` for `print(` finds nothing that writes your data out.

If you would rather not depend on Excelano's published Azure app registration, add your account with the client ID and tenant ID of your own registration, which needs `http://localhost` as a redirect URI under Mobile and desktop applications.

## Updates to this document

This document changes as the design changes, and its change history is the git log of `PRIVACY.md`. A change to the privacy posture, such as a new data flow or a dependency that touches data, updates this document in the same commit.
