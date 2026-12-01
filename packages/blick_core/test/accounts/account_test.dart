// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

import 'support.dart';

Account account(String address, {String tid = 't1', String oid = 'o1'}) =>
    Account(
      id: Account.newId(),
      registration: Registration.published,
      tenantId: tid,
      objectId: oid,
      address: address,
      name: 'Name',
    );

void main() {
  group('IdTokenClaims.parse', () {
    test('reads tid, oid, preferred_username and name', () {
      final claims = IdTokenClaims.parse(
        fakeIdToken({
          'tid': 't1',
          'oid': 'o1',
          'preferred_username': 'david@contoso.com',
          'name': 'David',
        }),
      )!;
      expect(
        [claims.tenantId, claims.objectId, claims.address, claims.name],
        ['t1', 'o1', 'david@contoso.com', 'David'],
      );
    });

    test('falls back to email, then upn, for the address', () {
      final viaEmail = IdTokenClaims.parse(
        fakeIdToken({
          'tid': 't',
          'oid': 'o',
          'email': 'e@x.com',
          'upn': 'u@x.com',
        }),
      )!;
      final viaUpn = IdTokenClaims.parse(
        fakeIdToken({'tid': 't', 'oid': 'o', 'upn': 'u@x.com'}),
      )!;
      expect(viaEmail.address, 'e@x.com');
      expect(viaUpn.address, 'u@x.com');
      expect(viaUpn.name, '');
    });

    test('returns null without tid or oid', () {
      expect(IdTokenClaims.parse(fakeIdToken({'oid': 'o'})), isNull);
      expect(IdTokenClaims.parse(fakeIdToken({'tid': 't'})), isNull);
    });

    test('returns null for null, two-part and non-JSON tokens', () {
      expect(IdTokenClaims.parse(null), isNull);
      expect(IdTokenClaims.parse('a.b'), isNull);
      expect(IdTokenClaims.parse('a.!!!.c'), isNull);
      expect(IdTokenClaims.parse('a.bm90IGpzb24.c'), isNull);
    });
  });

  group('Account', () {
    test('isIdentity compares tid and oid, not address', () {
      final one = account('david@contoso.com');
      IdTokenClaims claims(String tid, String oid) => IdTokenClaims.parse(
        fakeIdToken({
          'tid': tid,
          'oid': oid,
          'preferred_username': 'other@x.com',
        }),
      )!;
      expect(one.isIdentity(claims('t1', 'o1')), isTrue);
      expect(one.isIdentity(claims('t1', 'o2')), isFalse);
      expect(one.isIdentity(claims('t2', 'o1')), isFalse);
    });

    test('round-trips through JSON with a custom registration', () {
      final original = Account(
        id: 'abc',
        registration: Registration.custom(clientId: 'cid', tenant: 'ten'),
        tenantId: 't1',
        objectId: 'o1',
        address: 'david@contoso.com',
        name: 'David',
      );
      final copy = Account.fromJson(original.toJson());
      expect(copy.toJson(), original.toJson());
      expect(copy.registration.clientId, 'cid');
      expect(copy.registration.tenant, 'ten');
    });

    test('newId yields distinct url-safe ids', () {
      expect(Account.newId(), isNot(Account.newId()));
      expect(Account.newId(), matches(RegExp(r'^[A-Za-z0-9_-]+$')));
    });
  });

  group('accountShortName', () {
    test('drops the last domain label', () {
      final com = account('David@Contoso.com');
      final uk = account('d@client.co.uk');
      expect(accountShortName(com, [com]), 'contoso');
      expect(accountShortName(uk, [uk]), 'client.co');
    });

    test('colliding short names fall back to the full address', () {
      final one = account('david@contoso.com');
      final two = account('dma@contoso.com');
      expect(accountShortName(one, [one, two]), 'david@contoso.com');
    });
  });
}
