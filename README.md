# Blick for Linux and Windows

Blick is a Microsoft 365 status panel: the next meeting, the rest of the day's calendar, unread Outlook email, Teams chats with new activity and Teams presence in one window. From there you RSVP, reply, triage mail, schedule a meeting, and set presence and Out of Office without opening Outlook or Teams.

It is the desktop sibling of [Blick for iPhone, iPad and Apple Watch](https://github.com/excelano/blick-ios), with the same features and the same Microsoft permissions. It talks only to Microsoft Graph and Microsoft identity, with your own account. There is no backend, no analytics and no telemetry, and nothing passes between the desktop and the phone except through your Microsoft 365 account.

## Install

On Debian and Ubuntu (amd64), from the Excelano apt repository:

```
curl -fsSL https://excelano.com/apt/setup.sh | sudo sh && sudo apt install blick-desktop
```

That installs the `blick-desktop` program and a launcher named Blick. `sudo apt install blick` instead installs it together with [blick-cli](https://github.com/excelano/blick-cli), the same panel in the terminal.

On Windows, Blick comes from the Microsoft Store. https://excelano.com/blick/ is the product page for every platform.

## Signing in

Blick signs in through your web browser with your work or school Microsoft account, and the browser hands the sign-in back to Blick on this computer. It asks for the same permissions as the iOS app, so an organization that has approved Blick for the phone has approved it here too; one that requires an administrator's approval first can follow the [IT approval guide](https://github.com/excelano/blick-ios/blob/main/IT-APPROVAL.md) in the iOS repository. Blick holds several work or school accounts at once: Settings → Accounts adds an account through the same browser sign-in and removes one. The summary has a menu for switching between them, and its default choice, All accounts, merges every account's meetings, chats and mail into one workday, with a small tag naming the account on each item and conflicts found across accounts; choosing one account shows that account alone, without tags. An action on an item runs in the account that owns it, and a new message or meeting asks which account sends it. Each account's sign-in is stored under its own key: on Linux in Blick's item in your desktop's Secret Service, and on Windows in a file encrypted for your Windows user with the Windows Data Protection API. An account can use the client ID and tenant ID of your own Azure app registration in place of the published one, entered when you add it; your registration needs `http://localhost` as a redirect URI under Mobile and desktop applications.

## Using it

Try a sample workday, on the first screen, shows made-up accounts in place of yours, with nothing sent anywhere, until you leave the sample from the banner across the top.

A wide window shows the summary beside the meeting, email or chat you open, and a narrow one opens each on its own page. Right-click a row for everything you can do with it. F5 or Ctrl+R refreshes, Ctrl+N starts a new email or chat, Ctrl+, opens Settings, and Escape closes what is open. The Down and Up arrows, or J and K, step through the unread chats and email, marking each read as it opens; Down past the last closes it. On the open message E or Backspace archives, Delete deletes and U keeps it unread, each moving on to the next, while R replies and F forwards. The email preview shows cleaned text first and the original HTML on request, with remote images held back until you load them for that message.

Blick keeps running and refreshing after its window closes, and posts desktop notifications for meeting reminders, new mail or chats, and the morning brief, each turned on in Settings. The Blick icon in the Windows notification area, or in the tray of a Linux desktop that shows one, offers the next meeting, the unread counts, presence and Out of Office; on GNOME that needs the AppIndicator extension, and without a tray closing the window minimizes it. Ctrl+Q, or Quit in Settings, ends Blick.

## Building

Blick is a Flutter app; install Flutter from [flutter.dev](https://flutter.dev), along with the desktop build tools Flutter lists for your platform, and on Linux `libsecret-1-dev`. `flutter pub get` at the root fetches everything, `cd app && flutter run` builds and starts the app, and `BLICK_DEMO=1` in front of it shows a made-up workday in place of a Microsoft 365 account. The Microsoft 365 logic lives in `packages/blick_core`, pure Dart tested with `dart test` there; the app's tests run with `flutter test` in `app`. `packaging/debian/build-deb.sh` builds the Debian package into `dist/`, and on Windows `packaging/windows/build-msix.ps1` builds the MSIX package there.

## License

MIT. See [LICENSE](LICENSE).
