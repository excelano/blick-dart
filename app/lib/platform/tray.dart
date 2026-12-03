// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'status_item.dart';
import 'windows_tray.dart';

export 'status_item.dart' show TrayMenuItem, TrayPixmap;

/// Straight RGBA bytes reordered to the ARGB32 byte order of a tray pixmap.
Uint8List argbFromRgba(Uint8List rgba) {
  final argb = Uint8List(rgba.length);
  for (var i = 0; i < rgba.length; i += 4) {
    argb[i] = rgba[i + 3];
    argb[i + 1] = rgba[i];
    argb[i + 2] = rgba[i + 1];
    argb[i + 3] = rgba[i + 2];
  }
  return argb;
}

Future<TrayPixmap> pixmapFromPng(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final rgba = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  final pixmap = (
    width: image.width,
    height: image.height,
    argb: argbFromRgba(rgba!.buffer.asUint8List()),
  );
  image.dispose();
  codec.dispose();
  return pixmap;
}

abstract interface class Tray {
  /// Returns null, without throwing, when there is no session bus or no
  /// StatusNotifierWatcher, so the app runs without a tray.
  static Future<Tray?> start({
    required String title,
    required TrayPixmap iconPixmap,
    required void Function() onActivate,
    List<TrayMenuItem> menu = const [],
  }) => Platform.isWindows
      ? WindowsTray.start(title: title, onActivate: onActivate, menu: menu)
      : StatusItem.start(
          title: title,
          icon: iconPixmap,
          onActivate: onActivate,
          menuItems: menu,
        );

  Future<void> setMenu(List<TrayMenuItem> items);

  Future<void> setTooltip(String text);

  Future<void> close();
}
