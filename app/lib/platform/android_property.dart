// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

typedef ProcessRunner = Future<ProcessResult> Function(
  String command,
  List<String> args,
);

Future<String?> androidProperty(String name, {ProcessRunner? run}) async {
  try {
    final result = await (run ?? Process.run)('getprop', [name]);
    final value = '${result.stdout}'.trim();
    return value.isEmpty ? null : value;
  } on ProcessException {
    return null;
  }
}
