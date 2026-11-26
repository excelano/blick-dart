// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

import 'package:dbus/dbus.dart';
import 'package:blick_desktop/platform/tray.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('argbFromRgba moves alpha to the front of every pixel', () {
    final rgba = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
    expect(argbFromRgba(rgba), [4, 1, 2, 3, 8, 5, 6, 7]);
  });

  test('Tray.start returns null when no watcher is on the bus', () async {
    final client = DBusClient.session();
    final hasWatcher = await client
        .nameHasOwner('org.kde.StatusNotifierWatcher')
        .catchError((_) => false);
    await client.close();
    if (hasWatcher) {
      markTestSkipped('a StatusNotifierWatcher is running');
      return;
    }

    final tray = await Tray.start(
      title: 'Blick',
      iconPixmap: (width: 1, height: 1, argb: Uint8List(4)),
      onActivate: () {},
    );
    expect(tray, isNull);
  });
}
