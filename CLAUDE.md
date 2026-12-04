# CLAUDE.md

Blick Desktop is the Flutter build of Blick for the Linux and Windows desktop and for Android phones: the user's Microsoft 365 workday (meetings, unread mail, Teams chats, presence) in one window, at feature parity with the iOS app in `excelano/blick-ios` (`~/repos/m365/blick-ios`, whose `FEATURES.md` is the parity checklist). It ships as the Debian package `blick-desktop`, as the Microsoft Store package `Excelano.Blick` (Store ID `9NS03MFBGGB1`, identity in `packaging/windows/identity.psd1`) and on Google Play as `com.excelano.blick`.

## Layout

The root `pubspec.yaml` is a pub workspace, with one `pubspec.lock` for every member.

- `packages/blick_core/` is pure Dart with no Flutter dependency: sign-in with PKCE and a loopback redirect in `lib/src/auth/`, the Graph transport and APIs in `lib/src/graph/`, the domain model in `lib/src/model/`, the Dart port of Klartext in `lib/src/klartext/`, the workday logic ported from BlickKit in `lib/src/logic/`, and the inbox that holds the workday and its actions in `lib/src/inbox/`. `Workday` (`lib/src/inbox/workday.dart`) is the interface the screens read and act on, implemented by one account's `Inbox` and by `MergedWorkday` (`lib/src/accounts/merged_workday.dart`), which merges every open account's reads and runs each action on the inbox that owns the item. Its public API is exported from `lib/blick_core.dart`.
- `app/` is the Flutter app, application ID `com.excelano.blick`, binary `blick-desktop`. `lib/platform/` holds the desktop services (secure token storage, preferences, desktop notifications, the tray, the system time zone), `lib/state/` the controller and settings, `lib/ui/` the screens. `windows/runner/` is the Windows host: `tray_icon.cpp` is the notification-area icon the Dart `WindowsTray` drives over the `com.excelano.blick/tray` channel, and `main.cpp` keeps one instance, bringing the running window forward when Blick is started again. The display name is the `appName` constant in `lib/app.dart`; the window title in `linux/runner/my_application.cc` and `windows/runner/main.cpp`, `windows/runner/Runner.rc` and `packaging/windows/AppxManifest.xml.in` repeat it. The toast activator GUID in `lib/platform/desktop_notifier.dart` is repeated in the manifest, and the two must match.
- `app/android/` is the Android host. On Android there is no window shell or tray: `lib/platform/phone.dart` waits for the app to come back from the browser before the sign-in code exchange (Android blocks a background app's network), follows visibility for presence, and asks for notification and exact-alarm permission once an account is signed in and a notification setting wants them. `AndroidNotifier` leaves future notifications to alarms that fire with the app closed, and `lib/platform/background_refresh.dart` runs a WorkManager job about every 15 minutes, which hands the refresh to the running app when there is one and otherwise refreshes headlessly. The local zone is read from `getprop persist.sys.timezone`.
- `android/` at the root holds the Google Play release files: `build.sh`, `release-notes.toml`, `store-listing.toml` and `shots.sh`.
- The icon is drawn in `packaging/icon/blick.svg` (the iOS icon) and rendered by `packaging/icon/render.sh` into the Linux icons, the tray PNG, the Windows `.ico`, the MSIX assets in `packaging/windows/assets/` and the Android launcher and notification icons, never edited by hand.

## Identity and privacy

Blick holds several accounts, each signed in separately. Every account uses the published `blick` Entra registration (client ID `0ce3820d-db53-4b2e-9621-6c4ccc086d5a`, authority `organizations`, which carries `http://localhost` under Mobile and desktop applications) unless it was added with its own client and tenant ID in the add-account dialog; a blank field means the published value. An account is identified by the ID token's `tid` and `oid`, never by its registration's tenant. Settings → Accounts adds and removes accounts. The scopes are the iOS app's and no others, so a tenant that approved Blick has approved this app. The only network destinations are Microsoft Graph and the Microsoft identity endpoints; there is no analytics, telemetry or off-device logging, and tokens live only in `flutter_secure_storage`, one entry per account, `blick.tokens.<accountId>`: on Linux in the Secret Service, in one item for Blick, on Windows in a DPAPI-encrypted file in Blick's application data folder, and on Android in app-private storage under an Android Keystore key, with backup turned off in the manifest.

## Toolchain

Flutter stable lives in `~/.local/share/flutter`, with `flutter` and `dart` linked into `~/.local/bin`. Material widgets come from the `material_ui` package and its localization delegates; `package:flutter/material.dart` and the Material and Cupertino delegates in `flutter_localizations` are deprecated in this Flutter and must not be used. Plugins stay on their GTK plugin releases (`window_manager` 0.5): the 0.7 line builds through `nativeapi` hooks that fail on this box. On Linux the tray speaks StatusNotifierItem over D-Bus in Dart, so the app needs no appindicator library; on Windows it is `Shell_NotifyIcon` in the runner. On Windows the local zone is the registry key name from `GetDynamicTimeZoneInformation`, which `useLocalTimeZone` maps to IANA.

## Commands

Run from the repo root unless noted.

| Task | Command |
|---|---|
| Fetch dependencies | `flutter pub get` |
| Test the core | `cd packages/blick_core && dart test` |
| Test the app | `cd app && flutter test` |
| Analyze | `dart analyze packages/blick_core && (cd app && flutter analyze)` |
| Format | `dart format packages app/lib app/test` |
| Run on Linux | `cd app && flutter run -d linux` |
| Run with sample data | `cd app && BLICK_DEMO=1 flutter run -d linux` |
| Build for Linux | `cd app && flutter build linux` |
| Render the icons | `packaging/icon/render.sh` (needs `rsvg-convert`) |
| Build the Android APK for the emulator | `android/build.sh apk` (prints its path last) |
| Run with sample data on Android | `android-host adb shell setprop debug.blick.demo 1`, then start Blick (`0` turns it off) |
| Build the Debian package | `packaging/debian/build-deb.sh` (writes `dist/blick-desktop_<version>_<arch>.deb`) |
| Build the MSIX package (on Windows) | `packaging/windows/build-msix.ps1` with `STORE_PUBLISHER` set to the `[winstore] publisher` in `ship.toml` (writes `dist\Blick-<version>.0-x64.msix`) |
| Take the Store screenshots | `shots-winstore` (runs `packaging/windows/shots.ps1` on the Windows VM) |

A failed build that complains about `native_assets` or `cnativeapi` is a stale hooks cache: delete `.dart_tool` at the root and in `app/`, and `app/build`, then fetch again.

Windows builds and runs happen on the Windows VM, `winwork`, where ssh lands in session 0: anything with a window, and `Add-AppxPackage`, runs in the console session through `schtasks /ru anderix /it`. To see the Linux app without opening a window on the desktop, run the built bundle under `xvfb-run` with `GDK_BACKEND=x11` and `WAYLAND_DISPLAY` unset. The app is single-instance; `BLICK_NON_UNIQUE=1` runs a separate copy beside one already open.

Android runs on the shared emulator through `android-host` (`android-host adb ...`). `app/build` may be a symlink to a build directory on another disk; `app/.gitignore` ignores it either way.

Releases go through `build-release`, `ship-apt`, `ship-winstore` and `ship-play` with the repo's kind `flutter`; the version is the one in `app/pubspec.yaml`, and `packaging/release-notes.toml` and `android/release-notes.toml` must name it before a release. The Store listing is `packaging/store-listing.toml`, the Play listing `android/store-listing.toml`, and `shots-play` takes the Play screenshots.

## Localization

Every user-facing string goes through `gen_l10n`: `app/lib/l10n/app_en.arb` is the template. The generated `app_localizations*.dart` files are rebuilt by `flutter pub get` and every build, and are gitignored.

Tests are written before the code they cover.
