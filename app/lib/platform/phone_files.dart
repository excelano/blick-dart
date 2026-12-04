// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/services.dart';

class PhoneFiles {
  const PhoneFiles();

  static const _channel = MethodChannel('com.excelano.blick/files');

  Future<void> open(String path) async {
    if (await _channel.invokeMethod<bool>('open', {'path': path}) != true) {
      throw StateError('no app opens $path');
    }
  }

  Future<void> save(String name, List<int> bytes) =>
      _channel.invokeMethod<bool>('save', {
        'name': name,
        'bytes': Uint8List.fromList(bytes),
      });
}
