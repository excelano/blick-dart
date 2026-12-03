// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/foundation.dart';

import 'app_controller.dart';

typedef ControllerBuilder = Future<AppController> Function({
  required bool demo,
});

class AppHost extends ChangeNotifier {
  AppHost._(this._build, this._clearNotifications, this._controller);

  static Future<AppHost> start({
    required ControllerBuilder build,
    required Future<void> Function() clearNotifications,
    bool demo = false,
  }) async {
    final controller = await build(demo: demo);
    controller.start();
    return AppHost._(build, clearNotifications, controller);
  }

  final ControllerBuilder _build;
  final Future<void> Function() _clearNotifications;
  AppController _controller;
  bool _inSample = false;

  AppController get controller => _controller;

  bool get inSample => _inSample;

  Future<void> trySample() async {
    if (_inSample) return;
    await _swap(demo: true);
    _inSample = true;
    notifyListeners();
  }

  Future<void> leaveSample() async {
    if (!_inSample) return;
    await _swap(demo: false);
    _inSample = false;
    notifyListeners();
  }

  Future<void> _swap({required bool demo}) async {
    final next = await _build(demo: demo);
    final previous = _controller;
    next.onQuit = previous.onQuit;
    previous.dispose();
    await _clearNotifications();
    next.start();
    _controller = next;
  }
}
