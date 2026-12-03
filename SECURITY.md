# Security Policy

## Reporting a vulnerability

Please report suspected vulnerabilities privately, using the **Report a vulnerability** button on the Security tab of this repository. If that button is not there, or you would rather not go through GitHub, email david.anderson@excelano.com instead. I aim to respond within seven days.

Please do not open public issues for security problems.

## Supported versions

The latest release receives security fixes. Older versions are not supported. A fix ships in a new release; update the way you installed.

## What Blick can access

Blick connects only to Microsoft Graph (`graph.microsoft.com`) and the Microsoft identity platform (`login.microsoftonline.com`), with the delegated permissions in `packages/blick_core/lib/src/auth/registration.dart` and the signed-in user's own token. It writes to the Microsoft 365 account only when the user acts, apart from three writes that follow from what the user did: opening an unread email or chat marks it read; while the user is at the computer, Blick renews its Teams presence session on each refresh, which carries the presence they chose; and with Offline outside working hours turned on, Blick sets Offline when working hours end and releases it when they begin.

Sign-in opens the system browser at the Microsoft sign-in page, using the authorization code flow with PKCE. To receive the result, Blick listens on a random port on `127.0.0.1` for the length of one sign-in and closes the port when the browser returns. Links the user chooses to follow, such as a Teams meeting link or Open in Teams, open in the system browser or the application registered for them. The HTML view of an email loads no remote content until the user asks for that message's images.

## What Blick stores

Each account's Microsoft access and refresh tokens are one entry, `blick.tokens.<accountId>`. On Linux the entry is in Blick's item in the desktop's Secret Service keyring (GNOME Keyring or KWallet) through libsecret, and never in a file Blick writes. On Windows it is in `flutter_secure_storage.dat` in Blick's application data folder, `%APPDATA%\Excelano\Blick`; the file is encrypted for the Windows user with the Data Protection API. Blick's preferences file, `~/.local/share/com.excelano.blick/shared_preferences.json` on Linux and `shared_preferences.json` in the same application data folder on Windows, holds the account list, with each account's address, display name, Microsoft tenant and object ID, and the client and tenant ID it signs in with; the display and notification settings; and the coordinates entered for Bogenzeit while it is on. Each account's own data is kept there under keys beginning `blick.account.<accountId>.`: its starred senders, a pinned presence and its expiry, the remind-me times set on emails, and the identifiers used to tell new messages from seen ones. Removing an account in Settings deletes its tokens and its data and cancels its pending notifications. An attachment the user opens is written to a new directory under the system temporary directory so another application can open it; one the user saves goes where they choose. Blick writes no log file and keeps no copy of mail, chats or calendar on disk.
