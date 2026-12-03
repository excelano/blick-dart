// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

const dynamicTimeZoneInformationUnits = 432 ~/ 2;
const timeZoneKeyNameOffset = 172 ~/ 2;
const _timeZoneKeyNameUnits = 128;
const _timeZoneIdInvalid = 0xFFFFFFFF;

String? timeZoneKeyName(Uint16List information) {
  final name = String.fromCharCodes(
    information
        .sublist(
          timeZoneKeyNameOffset,
          timeZoneKeyNameOffset + _timeZoneKeyNameUnits,
        )
        .takeWhile((unit) => unit != 0),
  );
  return name.isEmpty ? null : name;
}

String? windowsTimeZoneName() {
  final getDynamicTimeZoneInformation = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Uint32 Function(Pointer<Uint16>),
        int Function(Pointer<Uint16>)
      >('GetDynamicTimeZoneInformation');
  final information = calloc<Uint16>(dynamicTimeZoneInformationUnits);
  try {
    if (getDynamicTimeZoneInformation(information) == _timeZoneIdInvalid) {
      return null;
    }
    return timeZoneKeyName(
      information.asTypedList(dynamicTimeZoneInformationUnits),
    );
  } finally {
    calloc.free(information);
  }
}
