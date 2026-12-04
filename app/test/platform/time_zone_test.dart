// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:blick_desktop/platform/time_zone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? none(String _) => null;

  test('TZ wins, without its leading colon', () {
    expect(
      systemTimeZoneName(
        environment: {'TZ': ':Europe/Berlin'},
        readLink: (_) => '/usr/share/zoneinfo/America/Chicago',
        readFile: (_) => 'Asia/Tokyo\n',
      ),
      'Europe/Berlin',
    );
  });

  test('the /etc/localtime link comes before /etc/timezone', () {
    expect(
      systemTimeZoneName(
        environment: const {},
        readLink: (_) => '../usr/share/zoneinfo/America/Chicago',
        readFile: (_) => 'Asia/Tokyo\n',
      ),
      'America/Chicago',
    );
  });

  test('/etc/timezone is the last resort, and nothing gives null', () {
    expect(
      systemTimeZoneName(
        environment: const {},
        readLink: none,
        readFile: (_) => 'Asia/Tokyo\n',
      ),
      'Asia/Tokyo',
    );
    expect(
      systemTimeZoneName(environment: const {}, readLink: none, readFile: none),
      isNull,
    );
  });

  test('Android names its zone in the persist.sys.timezone property', () async {
    late List<String> asked;
    Future<ProcessResult> run(String command, List<String> args) async {
      asked = [command, ...args];
      return ProcessResult(0, 0, 'America/Chicago\n', '');
    }

    expect(await androidTimeZoneName(run: run), 'America/Chicago');
    expect(asked, ['getprop', 'persist.sys.timezone']);
  });

  test('Android without the property or getprop has no zone', () async {
    expect(
      await androidTimeZoneName(
        run: (_, _) async => ProcessResult(0, 0, '\n', ''),
      ),
      isNull,
    );
    expect(
      await androidTimeZoneName(
        run: (_, _) async => throw const ProcessException('getprop', []),
      ),
      isNull,
    );
  });
}
