// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final log = <http.Request>[];
  setUp(log.clear);

  Future<http.Response> me(_) async => jsonResponse({
    'id': 'u-me',
    'mail': 'Me@Contoso.com',
    'userPrincipalName': 'upn@contoso.com',
  });

  test('fetchUserId selects id, mail and principal name', () async {
    final api = apiFor(me, log: log, token: tokenWithTenant('t-1'));
    await api.fetchUserId();
    expect(log.single.url.path, '/v1.0/me');
    expect(log.single.url.queryParameters, {
      r'$select': 'id,mail,userPrincipalName',
    });
  });

  test(
    'it reads the id, mail domain and the tenant id from the token',
    () async {
      final api = apiFor(me, token: tokenWithTenant('t-1'));
      expect(api.currentUserId, '');
      expect(api.userMailDomain, '');
      await api.fetchUserId();
      expect(api.currentUserId, 'u-me');
      expect(api.currentUserMail, 'Me@Contoso.com');
      expect(api.userMailDomain, 'contoso.com');
      expect(api.currentTenantId, 't-1');
    },
  );

  test('without mail it falls back to the user principal name', () async {
    final api = apiFor(
      (_) async =>
          jsonResponse({'id': 'u', 'userPrincipalName': 'u@fabrikam.com'}),
    );
    await api.fetchUserId();
    expect(api.currentUserMail, 'u@fabrikam.com');
  });

  test('a token without a tenant claim leaves the tenant id empty', () async {
    await expectLater(
      (() async {
        final api = apiFor(me, token: 'opaque');
        await api.fetchUserId();
        return api.currentTenantId;
      })(),
      completion(''),
    );
  });

  test('clearUser drops the identity', () async {
    final api = apiFor(me, token: tokenWithTenant('t-1'));
    await api.fetchUserId();
    api.clearUser();
    expect(
      [
        api.currentUserId,
        api.currentUserMail,
        api.currentTenantId,
        api.userMailDomain,
      ],
      ['', '', '', ''],
    );
  });
}
