// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

/// The system's IANA zone in the order libc reads it, so the zone agrees
/// with `DateTime.toLocal`: the `TZ` variable, the target of
/// `/etc/localtime`, then `/etc/timezone`. Null when none names a zone.
String? systemTimeZoneName({
  Map<String, String>? environment,
  String? Function(String path)? readLink,
  String? Function(String path)? readFile,
}) {
  final tz = (environment ?? Platform.environment)['TZ']?.trim();
  if (tz != null && tz.isNotEmpty) {
    return tz.startsWith(':') ? tz.substring(1) : tz;
  }
  final link = (readLink ?? _readLink)('/etc/localtime');
  const marker = 'zoneinfo/';
  final at = link?.indexOf(marker) ?? -1;
  if (at >= 0) return link!.substring(at + marker.length);
  final file = (readFile ?? _readFile)('/etc/timezone')?.trim();
  return file == null || file.isEmpty ? null : file;
}

String? _readLink(String path) {
  try {
    return Link(path).targetSync();
  } on FileSystemException {
    return null;
  }
}

String? _readFile(String path) {
  try {
    return File(path).readAsStringSync();
  } on FileSystemException {
    return null;
  }
}

Future<String?> androidTimeZoneName({
  Future<ProcessResult> Function(String command, List<String> args)? run,
}) async {
  try {
    final result = await (run ?? Process.run)('getprop', [
      'persist.sys.timezone',
    ]);
    final name = '${result.stdout}'.trim();
    return name.isEmpty ? null : name;
  } on ProcessException {
    return null;
  }
}
