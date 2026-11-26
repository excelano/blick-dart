// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const clientId = 'client-id-1';

String fixture(String name) =>
    File('test/graph/fixtures/$name').readAsStringSync();

http.Response fixtureResponse(String name) =>
    http.Response(fixture(name), 200, headers: _json);

http.Response jsonResponse(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _json);

const _json = {'content-type': 'application/json; charset=utf-8'};

String tokenWithTenant(String tenantId) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({'tid': tenantId})}.sig';
}

/// A [GraphApi] over [handler]; every request is appended to [log].
GraphApi apiFor(
  Future<http.Response> Function(http.Request request) handler, {
  List<http.Request>? log,
  DateTime? now,
  PeriodicTimerFactory? timerFactory,
  Future<void> Function(Duration)? sleep,
  String token = 'tok',
}) {
  Future<String> tokenSource() async => token;
  final client = MockClient((request) {
    log?.add(request);
    return handler(request);
  });
  return GraphApi(
    GraphHttp(tokenSource, client: client, sleep: (_) async {}),
    clientId: clientId,
    token: tokenSource,
    now: now == null ? null : () => now,
    sleep: sleep ?? (_) async {},
    timerFactory: timerFactory,
  );
}

Map<String, dynamic> bodyOf(http.Request request) =>
    jsonDecode(request.body) as Map<String, dynamic>;
