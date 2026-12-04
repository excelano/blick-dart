// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:blick_desktop/platform/android_property.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a property is read with getprop, trimmed', () async {
    final asked = <String>[];
    Future<ProcessResult> run(String command, List<String> args) async {
      asked.addAll([command, ...args]);
      return ProcessResult(0, 0, '1\n', '');
    }

    expect(await androidProperty('debug.blick.demo', run: run), '1');
    expect(asked, ['getprop', 'debug.blick.demo']);
  });

  test('an unset property, or no getprop, reads as null', () async {
    expect(
      await androidProperty(
        'debug.blick.demo',
        run: (_, _) async => ProcessResult(0, 0, '\n', ''),
      ),
      isNull,
    );
    expect(
      await androidProperty(
        'debug.blick.demo',
        run: (_, _) async => throw const ProcessException('getprop', []),
      ),
      isNull,
    );
  });
}
