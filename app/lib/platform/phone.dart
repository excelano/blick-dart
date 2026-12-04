// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../state/app_host.dart';
import '../state/session.dart';

const signInReturnLink = 'com.excelano.blick://signed-in';

Future<void> untilResumed() {
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
    return Future.value();
  }
  final resumed = Completer<void>();
  late final AppLifecycleListener listener;
  listener = AppLifecycleListener(
    onResume: () {
      listener.dispose();
      resumed.complete();
    },
  );
  return resumed.future;
}

AppLifecycleListener followVisibility(void Function(bool visible) changed) =>
    AppLifecycleListener(
      onShow: () => changed(true),
      onHide: () => changed(false),
    );

class PermissionAsker {
  PermissionAsker(this._request);

  final Future<void> Function() _request;
  bool _wanted = false;

  void update({required bool wanted}) {
    if (wanted && !_wanted) unawaited(_request());
    _wanted = wanted;
  }
}

void askForNotifications(AppHost host, Future<void> Function() request) {
  final asker = PermissionAsker(request);
  void check() {
    final controller = host.controller;
    asker.update(
      wanted:
          controller.settings.wantsNotifications &&
          controller.accounts.sessions.any(
            (session) => session.state == SessionState.signedIn,
          ),
    );
  }

  Listenable? watched;
  void watch() {
    watched?.removeListener(check);
    watched = Listenable.merge([host.controller, host.controller.settings])
      ..addListener(check);
    check();
  }

  host.addListener(watch);
  watch();
}
