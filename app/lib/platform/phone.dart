// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:flutter/widgets.dart';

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
