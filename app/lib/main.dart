// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'l10n/app_localizations.dart';
import 'platform/android_notifier.dart';
import 'platform/background_refresh.dart';
import 'platform/browser.dart';
import 'platform/desktop_notifier.dart';
import 'platform/phone.dart';
import 'platform/platform_notifier.dart';
import 'platform/prefs_store.dart';
import 'platform/secure_token_store.dart';
import 'platform/android_property.dart';
import 'platform/time_zone.dart';
import 'platform/window.dart';
import 'platform/windows_time_zone.dart';
import 'state/app_controller.dart';
import 'state/app_host.dart';
import 'state/accounts.dart';
import 'state/migration.dart';
import 'state/session.dart';
import 'state/settings.dart';
import 'ui/hosted_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useLocalTimeZone(
    Platform.isAndroid
        ? await androidTimeZoneName()
        : Platform.isWindows
        ? windowsTimeZoneName()
        : systemTimeZoneName(),
  );
  final l10n = lookupAppLocalizations(const Locale('en'));
  final prefs = await PrefsStore.load();

  final alarms = FlutterAlarmNotifications(
    channelNames: notificationChannelNames(l10n),
  );
  final PlatformNotifier notifier = Platform.isAndroid
      ? AndroidNotifier(alarms)
      : DesktopNotifier(
          LocalNotificationPlugin(
            appName: appName,
            actionName: l10n.notificationOpen,
            iconAsset: 'assets/tray/blick.png',
          ),
        );
  await notifier.start();

  Future<AppController> buildController({required bool demo}) async {
    final store = demo ? await _demoStore() : prefs;
    final demoTokens = _demoTokenStores();
    final now = demo ? demoClock() : DateTime.now;
    final accounts = Accounts(
      store: store,
      tokenStoreFor: demo
          ? (id) => demoTokens.putIfAbsent(id, MemoryTokenStore.new)
          : (id) => SecureTokenStore(key: SecureTokenStore.keyFor(id)),
      openBrowser: openBrowser,
      signIn: demo
          ? _neverSignIn
          : Platform.isAndroid
          ? _signInOnPhone
          : signInInteractive,
    );
    if (!demo) {
      await migrateSingleAccount(
        store: prefs,
        legacyTokens: const SecureTokenStore(key: SecureTokenStore.legacyKey),
        tokenStoreFor: accounts.tokenStoreFor,
      ).catchError((Object _) {});
    }
    await accounts.load();
    return AppController(
      accounts: accounts,
      settings: Settings(demo ? MemoryKeyValueStore() : prefs),
      l10n: l10n,
      notifier: notifier,
      store: store,
      demo: demo,
      now: now,
      makeGraph: demo ? (session) => _demoGraph(session, now) : graphFor,
    );
  }

  final host = await AppHost.start(
    build: buildController,
    clearNotifications: notifier.cancelAll,
    demo:
        Platform.environment['BLICK_DEMO'] == '1' ||
        Platform.isAndroid && await androidProperty('debug.blick.demo') == '1',
  );
  final shell = Platform.isAndroid ? null : DesktopShell(host);
  if (shell == null) {
    unawaited(scheduleBackgroundRefresh(host));
    askForPermissions(
      host,
      notifications: alarms.requestPermission,
      exactAlarms: alarms.requestExactAlarms,
    );
    followVisibility(
      (visible) => visible
          ? host.controller.windowFocusGained()
          : host.controller.windowFocusLost(),
    );
  }
  notifier.onTap = (notification) {
    if (shell != null) unawaited(shell.bringForward());
    if (notification.payload['joinUrl'] case final url?) {
      unawaited(openBrowser(Uri.parse(url)).catchError((_) {}));
    } else {
      unawaited(host.controller.openNotification(notification));
    }
  };

  runApp(HostedApp(host: host));
  await shell?.start();
}

const _demoDomains = ['northwind.example', 'tailspin.example'];

Future<KeyValueStore> _demoStore() async {
  final store = MemoryKeyValueStore();
  final list = AccountList(store);
  for (final domain in _demoDomains) {
    await list.add(
      Account(
        id: domain,
        registration: Registration.published,
        tenantId: 'tenant-$domain',
        objectId: 'object-$domain',
        address: 'alex.morgan@$domain',
        name: 'Alex Morgan',
      ),
    );
  }
  return store;
}

Map<String, TokenStore> _demoTokenStores() => {
  for (final domain in _demoDomains)
    domain: MemoryTokenStore(
      TokenSet(
        accessToken: 'demo',
        refreshToken: 'demo',
        expiresAt: DateTime.utc(2099),
      ),
    ),
};

Future<TokenSet> _signInOnPhone(
  Registration registration, {
  required Future<void> Function(Uri url) openBrowser,
  String? loginHint,
  Future<void>? cancel,
}) => signInInteractive(
  registration,
  openBrowser: openBrowser,
  loginHint: loginHint,
  cancel: cancel,
  returnLink: signInReturnLink,
  beforeExchange: untilResumed,
);

Future<TokenSet> _neverSignIn(
  Registration registration, {
  required Future<void> Function(Uri url) openBrowser,
  String? loginHint,
  Future<void>? cancel,
}) => throw StateError('demo mode does not sign in');

GraphApi _demoGraph(Session session, DateTime Function() now) {
  final domain = session.account.address.split('@').last;
  return DemoGraphApi(
    now: now,
    domain: domain,
    second: domain == _demoDomains.last,
  );
}
