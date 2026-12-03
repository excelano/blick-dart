// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

import 'package:blick_desktop/platform/windows_time_zone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Uint16List information(String keyName) {
    final units = Uint16List(dynamicTimeZoneInformationUnits);
    units.setAll(timeZoneKeyNameOffset, keyName.codeUnits);
    units[0] = 360;
    return units;
  }

  test('the key name is read up to its terminating zero', () {
    expect(
      timeZoneKeyName(information('Central Standard Time')),
      'Central Standard Time',
    );
  });

  test('an empty key name is no zone', () {
    expect(timeZoneKeyName(information('')), isNull);
  });
}
