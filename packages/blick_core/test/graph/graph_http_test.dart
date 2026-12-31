// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  final sleeps = <Duration>[];

  GraphHttp graph(MockClient client) => GraphHttp(
    () async => 'tok',
    client: client,
    sleep: (d) async => sleeps.add(d),
    now: () => DateTime.utc(2026, 11, 26, 14),
  );

  setUp(sleeps.clear);

  test('sends the bearer token and query', () async {
    late http.Request seen;
    final result = await graph(
      MockClient((request) async {
        seen = request;
        return http.Response('{"value":[1]}', 200);
      }),
    ).get('/me/messages', query: {r'$top': '5'});
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(
      seen.url.toString(),
      r'https://graph.microsoft.com/v1.0/me/messages?%24top=5',
    );
    expect(result['value'], [1]);
  });

  test('429 sleeps for Retry-After and retries once', () async {
    var calls = 0;
    final result = await graph(
      MockClient((request) async {
        calls++;
        return calls == 1
            ? http.Response('', 429, headers: {'retry-after': '2'})
            : http.Response('{"ok":true}', 200);
      }),
    ).get('/me');
    expect(calls, 2);
    expect(sleeps, [const Duration(seconds: 2)]);
    expect(result['ok'], true);
  });

  test('a long Retry-After is capped', () async {
    var calls = 0;
    await graph(
      MockClient((request) async {
        calls++;
        return calls == 1
            ? http.Response('', 429, headers: {'retry-after': '300'})
            : http.Response('{}', 200);
      }),
    ).get('/me');
    expect(sleeps, [const Duration(seconds: 30)]);
  });

  for (final (header, delay) in [
    ('Thu, 26 Nov 2026 14:00:12 GMT', const Duration(seconds: 12)),
    ('Thu, 26 Nov 2026 15:00:00 GMT', const Duration(seconds: 30)),
    ('Thu, 26 Nov 2026 13:59:00 GMT', Duration.zero),
    ('soon', const Duration(milliseconds: 250)),
  ]) {
    test('Retry-After "$header" waits $delay', () async {
      var calls = 0;
      await graph(
        MockClient((request) async {
          calls++;
          return calls == 1
              ? http.Response('', 429, headers: {'retry-after': header})
              : http.Response('{}', 200);
        }),
      ).get('/me');
      expect(sleeps, [delay]);
    });
  }

  test('503 retries once', () async {
    var calls = 0;
    await graph(
      MockClient((request) async {
        calls++;
        return calls == 1 ? http.Response('', 503) : http.Response('{}', 200);
      }),
    ).get('/me');
    expect(calls, 2);
    expect(sleeps, hasLength(1));
  });

  test('a second failure throws GraphError with the Graph code', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('{"error":{"code":"ErrorBusy"}}', 503);
    });
    await expectLater(
      graph(client).get('/me'),
      throwsA(
        isA<GraphError>()
            .having((e) => e.status, 'status', 503)
            .having((e) => e.method, 'method', 'GET')
            .having((e) => e.path, 'path', '/v1.0/me')
            .having((e) => e.code, 'code', 'ErrorBusy'),
      ),
    );
    expect(calls, 2);
  });

  test('a 404 is not retried', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('not json', 404);
    });
    await expectLater(
      graph(client).delete('/me/messages/x'),
      throwsA(isA<GraphError>().having((e) => e.code, 'code', isNull)),
    );
    expect(calls, 1);
  });

  test('a dropped connection is retried for GET but not POST', () async {
    var calls = 0;
    final flaky = MockClient((request) async {
      calls++;
      if (calls == 1) throw http.ClientException('connection lost');
      return http.Response('{}', 200);
    });
    await graph(flaky).get('/me');
    expect(calls, 2);

    calls = 0;
    await expectLater(
      graph(flaky).post('/me/sendMail', {'a': 1}),
      throwsA(isA<http.ClientException>()),
    );
    expect(calls, 1);
  });

  for (final failure in <Object>[
    const SocketException('unreachable'),
    TimeoutException('timed out'),
  ]) {
    test('a ${failure.runtimeType} is retried once for GET', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls <= 2) throw failure;
        return http.Response('{}', 200);
      });
      await expectLater(graph(client).get('/me'), throwsA(failure));
      expect(calls, 2);
      await graph(client).get('/me');
      expect(calls, 3);
    });
  }

  test(
    'post sends a JSON body and returns null for an empty response',
    () async {
      late http.Request seen;
      final result = await graph(
        MockClient((request) async {
          seen = request;
          return http.Response('', 202);
        }),
      ).post('/me/sendMail', {'a': 1});
      expect(seen.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(seen.body), {'a': 1});
      expect(result, isNull);
    },
  );

  test('getUrl refuses a URL outside Graph', () async {
    final client = MockClient((request) async => http.Response('{}', 200));
    expect(
      () => graph(client).getUrl(Uri.parse('https://evil.example/v1.0/me')),
      throwsArgumentError,
    );
  });

  test('getBytes returns the raw body', () async {
    final bytes = await graph(
      MockClient((request) async => http.Response.bytes([1, 2, 3], 200)),
    ).getBytes('/me/photo/\$value');
    expect(bytes, [1, 2, 3]);
  });

  group('batch', () {
    test('chunks at 20 and maps statuses', () async {
      final bodies = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        expect(
          request.url.toString(),
          r'https://graph.microsoft.com/v1.0/$batch',
        );
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(body);
        final responses = [
          for (final r in body['requests'] as List)
            {'id': r['id'], 'status': r['id'] == '25' ? 404 : 200},
        ];
        return http.Response(jsonEncode({'responses': responses}), 200);
      });
      final results = await graph(client).batch([
        for (var i = 0; i < 45; i++)
          BatchRequest(
            id: '$i',
            method: 'PATCH',
            url: '/me/messages/m$i',
            body: {'isRead': true},
          ),
      ]);
      expect(bodies.map((b) => (b['requests'] as List).length), [20, 20, 5]);
      expect(results, hasLength(45));
      expect(results.where((r) => !r.succeeded).map((r) => r.id), ['25']);
      expect(bodies.first['requests'][0], {
        'id': '0',
        'method': 'PATCH',
        'url': '/me/messages/m0',
        'headers': {'Content-Type': 'application/json'},
        'body': {'isRead': true},
      });
    });

    test('an empty list sends nothing', () async {
      final client = MockClient((request) async => fail('no request expected'));
      expect(await graph(client).batch([]), isEmpty);
    });
  });
}
