// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  group('EmailAddressValidation', () {
    test('accepts an ordinary address', () {
      expect(EmailAddressValidation.isValid('david@excelano.com'), isTrue);
      expect(
        EmailAddressValidation.isValid('first.last+tag@sub.domain.co.uk'),
        isTrue,
      );
    });

    test('rejects missing parts', () {
      for (final bad in [
        '',
        'noatsign.com',
        '@excelano.com',
        'david@',
        'two@@signs.com',
      ]) {
        expect(EmailAddressValidation.isValid(bad), isFalse, reason: bad);
      }
    });

    test(
      'rejects a domain without a dot, or with a leading or trailing one',
      () {
        expect(EmailAddressValidation.isValid('david@localhost'), isFalse);
        expect(EmailAddressValidation.isValid('david@.com'), isFalse);
        expect(EmailAddressValidation.isValid('david@excelano.'), isFalse);
      },
    );

    test('rejects an embedded space', () {
      expect(EmailAddressValidation.isValid('da vid@excelano.com'), isFalse);
    });

    test('normalized trims, unwraps and keeps case', () {
      expect(
        EmailAddressValidation.normalized('  david@excelano.com  '),
        'david@excelano.com',
      );
      expect(
        EmailAddressValidation.normalized(
          'David Anderson <david@excelano.com>',
        ),
        'david@excelano.com',
      );
      expect(
        EmailAddressValidation.normalized('<david@excelano.com>'),
        'david@excelano.com',
      );
      expect(
        EmailAddressValidation.normalized('David.Anderson@Excelano.com'),
        'David.Anderson@Excelano.com',
      );
      expect(EmailAddressValidation.normalized('not an address'), isNull);
      expect(EmailAddressValidation.normalized('   '), isNull);
    });

    test('parseList splits on comma and semicolon', () {
      final result = EmailAddressValidation.parseList(
        'a@x.com, b@y.com; c@z.com',
      );
      expect(result.valid, ['a@x.com', 'b@y.com', 'c@z.com']);
      expect(result.invalid, isEmpty);
    });

    test('parseList keeps display-name recipients intact', () {
      final result = EmailAddressValidation.parseList(
        'David A <david@excelano.com>, Sam <sam@excelano.com>',
      );
      expect(result.valid, ['david@excelano.com', 'sam@excelano.com']);
      expect(result.invalid, isEmpty);
    });

    test('parseList separates invalid pieces', () {
      final result = EmailAddressValidation.parseList(
        'good@x.com, nope, also-bad',
      );
      expect(result.valid, ['good@x.com']);
      expect(result.invalid, ['nope', 'also-bad']);
    });

    test('parseList de-duplicates ignoring case', () {
      final result = EmailAddressValidation.parseList(
        'David@X.com, david@x.com, DAVID@X.COM',
      );
      expect(result.valid, ['David@X.com']);
    });

    test('parseList handles empty and separator-only input', () {
      expect(EmailAddressValidation.parseList('').valid, isEmpty);
      expect(EmailAddressValidation.parseList(' , ; ').valid, isEmpty);
      expect(EmailAddressValidation.parseList(' , ; ').invalid, isEmpty);
    });

    test('domainOf lowercases and strips the local part', () {
      expect(
        EmailAddressValidation.domainOf('David@Excelano.COM'),
        'excelano.com',
      );
      expect(
        EmailAddressValidation.domainOf('  jane@sub.domain.co.uk  '),
        'sub.domain.co.uk',
      );
      expect(EmailAddressValidation.domainOf('not-an-address'), isNull);
    });

    test('offDomainRecipients flags outsiders, not colleagues', () {
      expect(
        EmailAddressValidation.offDomainRecipients(
          'colleague@excelano.com, chris@outside.com, JANE@EXCELANO.COM',
          orgDomain: 'excelano.com',
        ),
        ['chris@outside.com'],
      );
    });

    test('offDomainRecipients is empty without an org domain', () {
      expect(
        EmailAddressValidation.offDomainRecipients('chris@outside.com'),
        isEmpty,
      );
      expect(
        EmailAddressValidation.offDomainRecipients(
          'chris@outside.com',
          orgDomain: '',
        ),
        isEmpty,
      );
    });
  });

  group('RecipientSuggest', () {
    test('ranks people by how often, then how recently', () {
      AddressBookEntry person(String name, [String? address]) =>
          AddressBookEntry(name: name, address: address ?? '$name@x.com');
      final ranked = RecipientSuggest.ranked([
        person('newest'),
        person('', 'often@x.com'),
        person('older'),
        person('Often', 'OFTEN@x.com'),
      ]);
      expect(ranked, [
        person('Often', 'OFTEN@x.com'),
        person('newest'),
        person('older'),
      ]);
    });

    const book = [
      AddressBookEntry(name: 'Alice Adams', address: 'alice@excelano.com'),
      AddressBookEntry(name: 'Bob Baker', address: 'bob@excelano.com'),
      AddressBookEntry(name: 'Carol Chen', address: 'carol@outside.com'),
    ];

    test('activeToken is the fragment after the last separator', () {
      expect(RecipientSuggest.activeToken('alice@x.com, bo'), 'bo');
      expect(RecipientSuggest.activeToken('bob'), 'bob');
      expect(RecipientSuggest.activeToken('alice@x.com; carol'), 'carol');
    });

    test('activeToken is empty after a separator', () {
      expect(RecipientSuggest.activeToken('alice@x.com, '), isEmpty);
      expect(RecipientSuggest.activeToken(''), isEmpty);
    });

    test('completing replaces the token and keeps prior recipients', () {
      expect(
        RecipientSuggest.completing(
          'alice@x.com, bo',
          address: 'bob@excelano.com',
        ),
        'alice@x.com, bob@excelano.com, ',
      );
    });

    test('completing from a bare token replaces the whole', () {
      expect(
        RecipientSuggest.completing('bo', address: 'bob@excelano.com'),
        'bob@excelano.com, ',
      );
    });

    test('matches by name and address', () {
      expect(RecipientSuggest.matches('ali', book), [book[0]]);
      expect(RecipientSuggest.matches('bob@', book), [book[1]]);
    });

    test('a prefix match ranks above a contains match', () {
      const entries = [
        AddressBookEntry(name: 'Manager Bob', address: 'mbob@x.com'),
        AddressBookEntry(name: 'Bob Baker', address: 'bob@x.com'),
      ];
      expect(RecipientSuggest.matches('bob', entries).first, entries[1]);
    });

    test('matches de-duplicate by address and cap at the limit', () {
      const dupes = [
        AddressBookEntry(name: 'Bob', address: 'bob@x.com'),
        AddressBookEntry(name: 'Bob B', address: 'BOB@X.COM'),
      ];
      expect(RecipientSuggest.matches('bob', dupes).length, 1);
      expect(RecipientSuggest.matches('a', book, limit: 1).length, 1);
    });

    test('matches are empty for a blank query', () {
      expect(RecipientSuggest.matches('  ', book), isEmpty);
    });
  });

  group('normalizedSubjectKey', () {
    test('strips repeated reply and forward prefixes', () {
      expect(
        normalizedSubjectKey('Re: Re: Fwd: Status update'),
        'status update',
      );
      expect(normalizedSubjectKey('  AW: SV:Status update '), 'status update');
      expect(normalizedSubjectKey('Status update'), 'status update');
      expect(normalizedSubjectKey('Reunion plans'), 'reunion plans');
    });
  });

  group('Presence', () {
    test('maps Graph availability', () {
      expect(
        Presence.fromGraphAvailability('AvailableIdle'),
        Presence.available,
      );
      expect(Presence.fromGraphAvailability('BusyIdle'), Presence.busy);
      expect(
        Presence.fromGraphAvailability('DoNotDisturb'),
        Presence.doNotDisturb,
      );
      expect(
        Presence.fromGraphAvailability('BeRightBack'),
        Presence.beRightBack,
      );
      expect(Presence.fromGraphAvailability('Away'), Presence.away);
      expect(Presence.fromGraphAvailability('Offline'), Presence.offline);
      expect(Presence.fromGraphAvailability('InACall'), Presence.unknown);
    });

    test('offline pairs with OffWork and unknown has no availability', () {
      expect(Presence.offline.graphAvailability, 'Offline');
      expect(Presence.offline.graphActivity, 'OffWork');
      expect(Presence.busy.graphActivity, 'Busy');
      expect(Presence.unknown.graphAvailability, isNull);
      expect(Presence.unknown.graphActivity, isNull);
    });

    test('settable states exclude unknown, and names round-trip', () {
      expect(Presence.settableStates, isNot(contains(Presence.unknown)));
      expect(Presence.settableStates.length, 6);
      for (final presence in Presence.values) {
        expect(Presence.fromName(presence.name), presence);
      }
      expect(Presence.fromName('nonsense'), isNull);
    });

    test('style gives each presence a tint and label key', () {
      expect(Presence.available.tintArgb, 0xFF34C759);
      expect(Presence.busy.tintArgb, Presence.doNotDisturb.tintArgb);
      expect(Presence.away.tintArgb, Presence.beRightBack.tintArgb);
      expect(Presence.offline.tintArgb, Presence.unknown.tintArgb);
      expect(Presence.doNotDisturb.labelKey, 'do_not_disturb');
    });
  });
}
