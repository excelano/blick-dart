// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:blick_core/blick_core.dart';
import 'package:workmanager/workmanager.dart';

import '../l10n/app_localizations.dart';
import '../state/accounts.dart';
import '../state/app_controller.dart';
import '../state/app_host.dart';
import '../state/session.dart';
import '../state/settings.dart';
import 'android_notifier.dart';
import 'browser.dart';
import 'prefs_store.dart';
import 'secure_token_store.dart';
import 'time_zone.dart';

const _uiPortName = 'com.excelano.blick/ui';
const _taskName = 'com.excelano.blick.refresh';

Future<void> scheduleBackgroundRefresh(AppHost host) async {
  final requests = ReceivePort();
  IsolateNameServer.removePortNameMapping(_uiPortName);
  IsolateNameServer.registerPortWithName(requests.sendPort, _uiPortName);
  requests.listen((reply) async {
    if (reply is! SendPort) return;
    try {
      await host.controller.refreshInBackground();
    } finally {
      reply.send(true);
    }
  });
  await Workmanager().initialize(refreshInBackground);
  await Workmanager().registerPeriodicTask(
    _taskName,
    _taskName,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

@pragma('vm:entry-point')
void refreshInBackground() {
  Workmanager().executeTask((_, _) async {
    if (!await _askTheApp()) await _refreshHere();
    return true;
  });
}

Future<bool> _askTheApp() async {
  final app = IsolateNameServer.lookupPortByName(_uiPortName);
  if (app == null) return false;
  final reply = ReceivePort();
  try {
    app.send(reply.sendPort);
    return await reply.first
        .then((_) => true)
        .timeout(const Duration(minutes: 1), onTimeout: () => false);
  } finally {
    reply.close();
  }
}

Future<void> _refreshHere() async {
  useLocalTimeZone(await androidTimeZoneName());
  final l10n = lookupAppLocalizations(const Locale('en'));
  final prefs = await PrefsStore.load();
  final notifier = AndroidNotifier(
    FlutterAlarmNotifications(channelNames: notificationChannelNames(l10n)),
  );
  await notifier.start();
  final accounts = Accounts(
    store: prefs,
    tokenStoreFor: (id) => SecureTokenStore(key: SecureTokenStore.keyFor(id)),
    openBrowser: openBrowser,
  );
  await accounts.load();
  final controller = AppController(
    accounts: accounts,
    settings: Settings(prefs),
    l10n: l10n,
    notifier: notifier,
    store: prefs,
    makeGraph: graphFor,
  );
  try {
    await controller.refreshInBackground();
  } finally {
    controller.dispose();
  }
}
