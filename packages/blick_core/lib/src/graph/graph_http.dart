// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'graph_error.dart';

const _baseUrl = 'https://graph.microsoft.com/v1.0';
const _batchSize = 20;
const _defaultRetryDelay = Duration(milliseconds: 250);
const _maxRetryDelay = Duration(seconds: 30);

/// One sub-request of a Graph `/$batch` call.
class BatchRequest {
  const BatchRequest({
    required this.id,
    required this.method,
    required this.url,
    this.body,
  });

  final String id;
  final String method;

  /// Relative to the Graph root, for example `/me/messages/{id}`.
  final String url;
  final Object? body;

  Map<String, Object?> toJson() => {
    'id': id,
    'method': method,
    'url': url,
    if (body != null) 'headers': {'Content-Type': 'application/json'},
    if (body != null) 'body': body,
  };
}

class BatchResult {
  const BatchResult({required this.id, required this.status});

  final String id;
  final int status;

  bool get succeeded => status >= 200 && status < 300;
}

/// Authenticated access to Microsoft Graph. A 429 or 503 is retried once,
/// after the `Retry-After` delay when Graph gives one; dropped connections
/// (client, socket and timeout errors) are retried once for every method except POST, which may not be idempotent.
class GraphHttp {
  GraphHttp(
    this._token, {
    http.Client? client,
    Future<void> Function(Duration)? sleep,
    DateTime Function()? now,
  }) : _client = client ?? http.Client(),
       _sleep = sleep ?? Future<void>.delayed,
       _now = now ?? DateTime.now;

  final Future<String> Function() _token;
  final http.Client _client;
  final Future<void> Function(Duration) _sleep;
  final DateTime Function() _now;

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String> query = const {},
    Map<String, String> headers = const {},
  }) async {
    final response = await _send('GET', _url(path, query), headers: headers);
    return _decode(response) ?? const {};
  }

  /// Fetches an `@odata.nextLink`; refuses any URL outside the Graph root.
  Future<Map<String, dynamic>> getUrl(Uri nextLink) async {
    if (!nextLink.toString().startsWith('$_baseUrl/')) {
      throw ArgumentError.value(nextLink, 'nextLink', 'not a Graph URL');
    }
    final response = await _send('GET', nextLink);
    return _decode(response) ?? const {};
  }

  /// The decoded JSON response, or null when Graph returned no body.
  Future<Map<String, dynamic>?> post(
    String path,
    Object? body, {
    Map<String, String> headers = const {},
  }) async {
    final response = await _send(
      'POST',
      _url(path),
      headers: headers,
      body: body,
    );
    return _decode(response);
  }

  Future<void> patch(String path, Object body) async {
    await _send('PATCH', _url(path), body: body);
  }

  Future<void> delete(String path) async {
    await _send('DELETE', _url(path));
  }

  Future<List<int>> getBytes(String path) async {
    final response = await _send('GET', _url(path));
    return response.bodyBytes;
  }

  /// Sends [requests] through `/$batch` in chunks of 20 and returns one
  /// result per sub-response, in order.
  Future<List<BatchResult>> batch(List<BatchRequest> requests) async {
    final results = <BatchResult>[];
    for (var start = 0; start < requests.length; start += _batchSize) {
      final end = start + _batchSize;
      final chunk = requests.sublist(
        start,
        end > requests.length ? requests.length : end,
      );
      final decoded = await post('/\$batch', {
        'requests': [for (final request in chunk) request.toJson()],
      });
      for (final item in (decoded?['responses'] as List? ?? const [])) {
        results.add(
          BatchResult(
            id: '${item['id']}',
            status: (item['status'] as num).toInt(),
          ),
        );
      }
    }
    return results;
  }

  Uri _url(String path, [Map<String, String> query = const {}]) {
    final uri = Uri.parse('$_baseUrl$path');
    return query.isEmpty ? uri : uri.replace(queryParameters: query);
  }

  Future<http.Response> _send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    final retryDroppedConnection = method != 'POST';
    var retried = false;
    while (true) {
      final request = http.Request(method, url)
        ..headers.addAll(headers)
        ..headers['Authorization'] = 'Bearer ${await _token()}';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final http.Response response;
      try {
        response = await http.Response.fromStream(await _client.send(request));
      } on Object catch (error) {
        if (error is! http.ClientException &&
            error is! SocketException &&
            error is! TimeoutException) {
          rethrow;
        }
        if (retried || !retryDroppedConnection) rethrow;
        retried = true;
        await _sleep(_defaultRetryDelay);
        continue;
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      final transient =
          response.statusCode == 429 || response.statusCode == 503;
      if (!transient || retried) throw _error(method, url, response);
      retried = true;
      await _sleep(_retryDelay(response));
    }
  }

  Duration _retryDelay(http.Response response) {
    final delay = _retryAfter(response.headers['retry-after'] ?? '');
    if (delay == null) return _defaultRetryDelay;
    if (delay.isNegative) return Duration.zero;
    return delay > _maxRetryDelay ? _maxRetryDelay : delay;
  }

  /// `Retry-After` is a number of seconds or an HTTP date.
  Duration? _retryAfter(String header) {
    final seconds = int.tryParse(header);
    if (seconds != null) return Duration(seconds: seconds);
    try {
      return HttpDate.parse(header).difference(_now());
    } on HttpException {
      return null;
    }
  }

  GraphError _error(String method, Uri url, http.Response response) {
    String? code;
    try {
      final error = (jsonDecode(response.body) as Map)['error'];
      code = (error as Map)['code'] as String?;
    } on Object {
      code = null;
    }
    return GraphError(
      status: response.statusCode,
      method: method,
      path: url.path,
      code: code,
      body: response.body,
    );
  }

  Map<String, dynamic>? _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }
}
