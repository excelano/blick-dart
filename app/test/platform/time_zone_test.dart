// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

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
}
