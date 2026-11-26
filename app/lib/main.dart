// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'l10n/app_localizations.dart';
import 'platform/browser.dart';
import 'platform/desktop_notifier.dart';
import 'platform/prefs_store.dart';
import 'platform/secure_token_store.dart';
import 'platform/time_zone.dart';
import 'platform/window.dart';
import 'state/app_controller.dart';
import 'state/session.dart';
import 'state/settings.dart';
import 'ui/app_root.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useLocalTimeZone(systemTimeZoneName());
  final demo = Platform.environment['BLICK_DEMO'] == '1';
  final l10n = lookupAppLocalizations(const Locale('en'));
  final prefs = await PrefsStore.load();
  final settings = Settings(prefs);
  final session = Session(
    settings: settings,
    tokenStore: const SecureTokenStore(),
    openBrowser: openBrowser,
  );
  if (!demo) await session.restore();

  final notifier = DesktopNotifier(
    LinuxNotificationPlugin(
      actionName: l10n.notificationOpen,
      iconAsset: 'assets/tray/blick.png',
    ),
  );
  await notifier.start();

  final controller = AppController(
    session: session,
    settings: settings,
    l10n: l10n,
    notifier: notifier,
    store: demo ? MemoryKeyValueStore() : prefs,
    demo: demo,
    makeGraph: demo
        ? DemoGraphApi.new
        : () => GraphApi(
            GraphHttp(session.auth.accessToken),
            clientId: settings.registration.clientId,
            token: session.auth.accessToken,
          ),
  );
  final shell = DesktopShell(controller);
  notifier.onTap = (notification) {
    unawaited(shell.bringForward());
    if (notification.payload['joinUrl'] case final url?) {
      unawaited(openBrowser(Uri.parse(url)).catchError((_) {}));
    } else {
      controller.notificationToOpen.value = notification;
    }
  };

  controller.start();
  runApp(BlickApp(home: AppRoot(controller: controller)));
  await shell.start();
}
