// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final _now = DateTime.utc(2026, 11, 26, 12);

MockClient _tokenEndpoint(
  void Function(Uri url, Map<String, String> form) check, {
  Map<String, Object?> body = const {
    'access_token': 'access-1',
    'refresh_token': 'refresh-1',
    'expires_in': 3600,
  },
  int status = 200,
}) => MockClient((request) async {
  check(request.url, Uri.splitQueryString(request.body));
  return http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
});

Future<http.Response> _visit(Uri redirect, Map<String, String> query) async {
  final target = redirect.replace(host: '127.0.0.1', queryParameters: query);
  final response = await HttpClient().getUrl(target).then((r) => r.close());
  final body = await utf8.decodeStream(response);
  return http.Response(body, response.statusCode);
}

void main() {
  test('RFC 7636 appendix B challenge', () {
    expect(
      pkceChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  group('registration', () {
    test('the published registration uses organizations', () {
      const r = Registration.published;
      expect(r.clientId, '0ce3820d-db53-4b2e-9621-6c4ccc086d5a');
      expect(r.isPublished, isTrue);
      expect(
        r.authorizeUrl.toString(),
        'https://login.microsoftonline.com/organizations/oauth2/v2.0/authorize',
      );
      expect(
        r.tokenUrl.toString(),
        'https://login.microsoftonline.com/organizations/oauth2/v2.0/token',
      );
    });

    test('empty custom fields fall back to the published values', () {
      expect(
        Registration.custom(clientId: ' ', tenant: '').isPublished,
        isTrue,
      );
    });

    test('a custom tenant changes both URLs', () {
      final r = Registration.custom(clientId: ' my-id ', tenant: ' my-tenant ');
      expect(r.clientId, 'my-id');
      expect(r.isPublished, isFalse);
      expect(r.authorizeUrl.path, '/my-tenant/oauth2/v2.0/authorize');
      expect(r.tokenUrl.path, '/my-tenant/oauth2/v2.0/token');
    });

    test('the scopes are the iOS set plus the OpenID ones', () {
      expect(
        graphScopes.join(' '),
        'User.Read Mail.ReadWrite Mail.Send Calendars.ReadWrite '
        'MailboxSettings.ReadWrite Chat.ReadWrite Chat.Create '
        'Presence.ReadWrite offline_access openid profile',
      );
    });
  });

  group('signInInteractive', () {
    test('runs the loopback flow and returns tokens', () async {
      late Uri authorization;
      final tokens = await signInInteractive(
        Registration.published,
        now: () => _now,
        openBrowser: (url) async {
          authorization = url;
          final q = url.queryParameters;
          final page = await _visit(Uri.parse(q['redirect_uri']!), {
            'code': 'code-1',
            'state': q['state']!,
          });
          expect(page.statusCode, 200);
          expect(page.body, contains('Blick'));
        },
        client: _tokenEndpoint((url, form) {
          expect(url, Registration.published.tokenUrl);
          expect(form['grant_type'], 'authorization_code');
          expect(form['code'], 'code-1');
          expect(form['client_id'], Registration.published.clientId);
          expect(form.containsKey('client_secret'), isFalse);
          expect(
            pkceChallenge(form['code_verifier']!),
            authorization.queryParameters['code_challenge'],
          );
          expect(
            form['redirect_uri'],
            authorization.queryParameters['redirect_uri'],
          );
        }),
      );

      final q = authorization.queryParameters;
      expect(authorization.host, 'login.microsoftonline.com');
      expect(q['client_id'], Registration.published.clientId);
      expect(q['scope'], graphScopes.join(' '));
      expect(q['code_challenge_method'], 'S256');
      expect(q['prompt'], 'select_account');
      expect(q['response_type'], 'code');
      final redirect = Uri.parse(q['redirect_uri']!);
      expect(redirect.host, 'localhost');
      expect(redirect.port, isNot(0));
      expect(tokens.accessToken, 'access-1');
      expect(tokens.refreshToken, 'refresh-1');
      expect(tokens.expiresAt, _now.add(const Duration(hours: 1)));
    });

    test('a callback with the wrong state is refused', () async {
      await expectLater(
        signInInteractive(
          Registration.published,
          openBrowser: (url) => _visit(
            Uri.parse(url.queryParameters['redirect_uri']!),
            {'code': 'c', 'state': 'forged'},
          ),
          client: _tokenEndpoint((_, _) => fail('no exchange expected')),
        ),
        throwsA(
          isA<OAuthException>().having((e) => e.code, 'code', 'state_mismatch'),
        ),
      );
    });

    test('a denied consent is reported', () async {
      await expectLater(
        signInInteractive(
          Registration.published,
          openBrowser: (url) => _visit(
            Uri.parse(url.queryParameters['redirect_uri']!),
            {'error': 'access_denied', 'state': url.queryParameters['state']!},
          ),
          client: _tokenEndpoint((_, _) => fail('no exchange expected')),
        ),
        throwsA(
          isA<OAuthException>().having((e) => e.code, 'code', 'access_denied'),
        ),
      );
    });

    test('a failing openBrowser reaches the caller and nothing else', () async {
      await expectLater(
        signInInteractive(
          Registration.published,
          openBrowser: (_) async => throw const OAuthException('no_browser'),
        ),
        throwsA(
          isA<OAuthException>().having((e) => e.code, 'code', 'no_browser'),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    test('a callback that never comes times out', () async {
      await expectLater(
        signInInteractive(
          Registration.published,
          openBrowser: (_) async {},
          timeout: const Duration(milliseconds: 50),
        ),
        throwsA(isA<OAuthException>().having((e) => e.code, 'code', 'timeout')),
      );
    });

    test('a malformed token response is an OAuthException', () async {
      await expectLater(
        requestTokens(
          Registration.published,
          _tokenEndpoint((_, _) {}, body: {'access_token': 'a'}),
          null,
          {'grant_type': 'refresh_token', 'refresh_token': 'r'},
          previousRefreshToken: 'r',
        ),
        throwsA(
          isA<OAuthException>().having(
            (e) => e.code,
            'code',
            'malformed_response',
          ),
        ),
      );
    });

    Future<Map<String, String>> authorizeQuery({String? loginHint}) async {
      late Uri authorization;
      await expectLater(
        signInInteractive(
          Registration.published,
          loginHint: loginHint,
          openBrowser: (url) async => authorization = url,
          cancel: Future<void>.delayed(Duration.zero),
        ),
        throwsA(isA<OAuthException>()),
      );
      return authorization.queryParameters;
    }

    test('a login hint replaces the account picker', () async {
      final q = await authorizeQuery(loginHint: 'david@contoso.com');
      expect(q['login_hint'], 'david@contoso.com');
      expect(q.containsKey('prompt'), isFalse);
    });

    test('without a hint the picker is requested', () async {
      final q = await authorizeQuery();
      expect(q['prompt'], 'select_account');
      expect(q.containsKey('login_hint'), isFalse);
    });

    test('a return link sends the browser back to the app', () async {
      const link = 'com.excelano.blick://signed-in';
      Future<String> pageFor(Map<String, String> Function(String) query) async {
        late String body;
        await signInInteractive(
          Registration.published,
          returnLink: link,
          openBrowser: (url) async {
            final q = url.queryParameters;
            body = (await _visit(
              Uri.parse(q['redirect_uri']!),
              query(q['state']!),
            )).body;
          },
          client: _tokenEndpoint((_, _) {}),
        ).then((_) {}, onError: (_) {});
        return body;
      }

      final signedIn = await pageFor((s) => {'code': 'c', 'state': s});
      final failed = await pageFor(
        (s) => {'error': 'access_denied', 'state': s},
      );
      for (final page in [signedIn, failed]) {
        expect(page, contains('href="$link"'));
        expect(page, contains('location.href = "$link"'));
      }
    });

    test('without a return link the page has no link', () async {
      late String body;
      await signInInteractive(
        Registration.published,
        openBrowser: (url) async {
          final q = url.queryParameters;
          body = (await _visit(Uri.parse(q['redirect_uri']!), {
            'code': 'c',
            'state': q['state']!,
          })).body;
        },
        client: _tokenEndpoint((_, _) {}),
      );
      expect(body, isNot(contains('href=')));
    });

    test('the code is exchanged only once beforeExchange completes', () async {
      final back = Completer<void>();
      var exchanged = false;
      final signIn = signInInteractive(
        Registration.published,
        beforeExchange: () => back.future,
        openBrowser: (url) async {
          final q = url.queryParameters;
          await _visit(Uri.parse(q['redirect_uri']!), {
            'code': 'c',
            'state': q['state']!,
          });
        },
        client: _tokenEndpoint((_, _) => exchanged = true),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(exchanged, isFalse);
      back.complete();
      await signIn;
      expect(exchanged, isTrue);
    });

    test('the wait can be cancelled', () async {
      final cancelled = Future<void>.value();
      await expectLater(
        signInInteractive(
          Registration.published,
          openBrowser: (_) async {},
          cancel: cancelled,
        ),
        throwsA(
          isA<OAuthException>().having((e) => e.code, 'code', 'cancelled'),
        ),
      );
    });
  });

  group('AuthSession', () {
    TokenSet tokens(DateTime expiresAt) => TokenSet(
      accessToken: 'access-old',
      refreshToken: 'refresh-old',
      expiresAt: expiresAt,
    );

    test(
      'returns the stored token while more than five minutes remain',
      () async {
        final session = AuthSession(
          Registration.published,
          MemoryTokenStore(tokens(_now.add(const Duration(minutes: 6)))),
          client: _tokenEndpoint((_, _) => fail('no refresh expected')),
          now: () => _now,
        );
        expect(await session.accessToken(), 'access-old');
      },
    );

    test('refreshes near expiry once and writes the new set', () async {
      final store = MemoryTokenStore(
        tokens(_now.add(const Duration(minutes: 4))),
      );
      var refreshes = 0;
      final session = AuthSession(
        Registration.published,
        store,
        now: () => _now,
        client: _tokenEndpoint((url, form) {
          refreshes++;
          expect(url, Registration.published.tokenUrl);
          expect(form['grant_type'], 'refresh_token');
          expect(form['refresh_token'], 'refresh-old');
        }, body: {'access_token': 'access-new', 'expires_in': 3600}),
      );
      final both = await Future.wait([
        session.accessToken(),
        session.accessToken(),
      ]);
      expect(both, ['access-new', 'access-new']);
      expect(refreshes, 1);
      final saved = (await store.read())!;
      expect(saved.accessToken, 'access-new');
      expect(saved.refreshToken, 'refresh-old');
      expect(saved.expiresAt, _now.add(const Duration(hours: 1)));
    });

    test('invalid_grant clears the store and requires sign-in', () async {
      final store = MemoryTokenStore(tokens(_now));
      final session = AuthSession(
        Registration.published,
        store,
        now: () => _now,
        client: _tokenEndpoint(
          (_, _) {},
          body: {'error': 'invalid_grant'},
          status: 400,
        ),
      );
      await expectLater(session.accessToken(), throwsA(isA<SignInRequired>()));
      expect(await store.read(), isNull);
      expect(await session.isSignedIn, isFalse);
    });

    test('other refresh failures keep the tokens', () async {
      final store = MemoryTokenStore(tokens(_now));
      final session = AuthSession(
        Registration.published,
        store,
        now: () => _now,
        client: MockClient((_) async => http.Response('', 503)),
      );
      await expectLater(
        session.accessToken(),
        throwsA(
          isA<OAuthException>().having((e) => e.code, 'code', 'transport503'),
        ),
      );
      expect(await store.read(), isNotNull);
    });

    test('no stored tokens requires sign-in; sign-out clears', () async {
      final store = MemoryTokenStore();
      final session = AuthSession(Registration.published, store);
      expect(await session.isSignedIn, isFalse);
      await expectLater(session.accessToken(), throwsA(isA<SignInRequired>()));
      await store.write(tokens(_now));
      expect(await session.isSignedIn, isTrue);
      await session.signOut();
      expect(await session.isSignedIn, isFalse);
    });

    test('a sign-out during a refresh is not undone by it', () async {
      final store = MemoryTokenStore(tokens(_now));
      final response = Completer<http.Response>();
      final session = AuthSession(
        Registration.published,
        store,
        now: () => _now,
        client: MockClient((_) => response.future),
      );

      final pending = session.accessToken();
      await pumpEventQueue();
      await session.signOut();
      response.complete(
        http.Response(
          jsonEncode({'access_token': 'access-new', 'expires_in': 3600}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );

      await expectLater(pending, throwsA(isA<SignInRequired>()));
      expect(await store.read(), isNull);
    });

    test('a refresh refused after sign-out leaves a new sign-in', () async {
      final store = MemoryTokenStore(tokens(_now));
      final response = Completer<http.Response>();
      final session = AuthSession(
        Registration.published,
        store,
        now: () => _now,
        client: MockClient((_) => response.future),
      );

      final pending = session.accessToken();
      await pumpEventQueue();
      await session.signOut();
      final next = tokens(_now.add(const Duration(hours: 1)));
      await store.write(next);
      response.complete(
        http.Response(
          jsonEncode({'error': 'invalid_grant'}),
          400,
          headers: {'content-type': 'application/json'},
        ),
      );

      await expectLater(pending, throwsA(isA<SignInRequired>()));
      expect(await store.read(), same(next));
    });

    test('tokens round-trip through JSON', () {
      final original = TokenSet(
        accessToken: 'a',
        refreshToken: 'r',
        expiresAt: _now,
        idToken: 'id',
      );
      final back = TokenSet.fromJson(original.toJson());
      expect(
        (back.accessToken, back.refreshToken, back.expiresAt, back.idToken),
        ('a', 'r', _now, 'id'),
      );
    });
  });
}
