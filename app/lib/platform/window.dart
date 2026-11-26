// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../app.dart';
import '../state/app_controller.dart';
import '../state/tray_menu.dart';
import 'browser.dart';
import 'tray.dart';

/// The window and the tray around the app. Closing the window hides it
/// while a tray icon can bring it back, and minimizes it otherwise, so Blick
/// keeps refreshing and notifying either way; Quit exits.
class DesktopShell with WindowListener {
  DesktopShell(this._controller);

  final AppController _controller;
  Tray? _tray;
  Timer? _trayUpdate;

  Future<void> start() async {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);
    _tray = await Tray.start(
      title: appName,
      iconPixmap: await pixmapFromPng(
        (await rootBundle.load('assets/tray/blick.png')).buffer.asUint8List(),
      ),
      onActivate: () => unawaited(bringForward()),
      menu: _menu(),
    );
    if (_tray != null) {
      _controller.addListener(_scheduleTrayUpdate);
      _controller.clock.addListener(_scheduleTrayUpdate);
      _scheduleTrayUpdate();
    }
  }

  Future<void> bringForward() async {
    await windowManager.show();
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.focus();
  }

  Future<void> quit() async {
    _trayUpdate?.cancel();
    await _tray?.close();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  @override
  void onWindowClose() => unawaited(
    _tray == null ? windowManager.minimize() : windowManager.hide(),
  );

  @override
  void onWindowFocus() => _controller.windowFocusGained();

  @override
  void onWindowBlur() => _controller.windowFocusLost();

  void _scheduleTrayUpdate() {
    _trayUpdate?.cancel();
    _trayUpdate = Timer(const Duration(milliseconds: 300), () async {
      final tray = _tray;
      if (tray == null) return;
      await tray.setMenu(_menu());
      await tray.setTooltip(trayTooltip(_controller.l10n, _controller.inbox));
    });
  }

  List<TrayMenuItem> _menu() => trayMenu(
    _controller.l10n,
    inbox: _controller.inbox,
    now: _controller.clock.value,
    actions: TrayActions(
      onJoin: (url) => unawaited(openBrowser(url).catchError((_) {})),
      onPresence: (presence) =>
          unawaited(_controller.run((inbox) => inbox.setPresence(presence))),
      onOutOfOffice: () => unawaited(
        _controller.run((inbox) => inbox.setOutOfOffice(!inbox.isOutOfOffice)),
      ),
      onShow: () => unawaited(bringForward()),
      onQuit: () => unawaited(quit()),
    ),
  );
}
