// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/services.dart';

import 'tray.dart';

class WindowsTray implements Tray {
  WindowsTray._(this._channel, this._onActivate);

  static const channelName = 'com.excelano.blick/tray';

  final MethodChannel _channel;
  final void Function() _onActivate;
  final _items = <int, TrayMenuItem>{};

  static Future<WindowsTray?> start({
    required String title,
    required void Function() onActivate,
    List<TrayMenuItem> menu = const [],
  }) async {
    const channel = MethodChannel(channelName);
    final tray = WindowsTray._(channel, onActivate);
    try {
      await channel.invokeMethod<void>('show', title);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    channel.setMethodCallHandler(tray._handle);
    await tray.setMenu(menu);
    return tray;
  }

  @override
  Future<void> setMenu(List<TrayMenuItem> items) {
    _items.clear();
    var nextId = 1;
    List<Map<String, Object?>> encode(List<TrayMenuItem> items) => [
      for (final item in items)
        () {
          final id = nextId++;
          _items[id] = item;
          return {
            'id': id,
            'label': item.label,
            'enabled': item.enabled,
            'checked': item.checked,
            'separator': item.isSeparator,
            'children': encode(item.children),
          };
        }(),
    ];
    return _channel.invokeMethod<void>('setMenu', encode(items));
  }

  @override
  Future<void> setTooltip(String text) =>
      _channel.invokeMethod<void>('setTooltip', text);

  @override
  Future<void> close() {
    _channel.setMethodCallHandler(null);
    return _channel.invokeMethod<void>('hide');
  }

  Future<void> _handle(MethodCall call) async {
    switch (call.method) {
      case 'activate':
        _onActivate();
      case 'select':
        final item = _items[call.arguments as int];
        if (item != null && item.enabled) item.onTap?.call();
    }
  }
}
