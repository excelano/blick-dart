// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  late MemoryKeyValueStore store;
  late AccountList list;

  Account account(String id) => Account(
    id: id,
    registration: Registration.published,
    tenantId: 'tenant-$id',
    objectId: 'object-$id',
    address: '$id@contoso.example',
    name: 'Person $id',
  );

  setUp(() {
    store = MemoryKeyValueStore();
    list = AccountList(store);
  });

  test('add persists and the first account becomes the viewed one', () async {
    await list.add(account('a'));
    expect(list.viewedId, 'a');

    await list.add(account('b'));
    expect([for (final a in list.accounts) a.id], ['a', 'b']);
  });

  test('adding a second account views all accounts', () async {
    await list.add(account('a'));
    await list.add(account('b'));
    expect(list.viewedId, AccountList.allAccountsView);
    expect(AccountList(store).viewedId, AccountList.allAccountsView);

    await list.setViewed('a');
    await list.add(account('c'));
    expect(list.viewedId, 'a');
  });

  test('removing down to one account views it', () async {
    await list.add(account('a'));
    await list.add(account('b'));
    await list.add(account('c'));

    await list.remove('a');
    expect(list.viewedId, AccountList.allAccountsView);

    await list.remove('c');
    expect(list.viewedId, 'b');
    expect(AccountList(store).viewedId, 'b');
  });

  test(
    'a fresh AccountList over the same store reads the accounts back',
    () async {
      await list.add(account('a'));
      await list.add(account('b'));
      await list.setViewed('b');

      final reread = AccountList(store);

      expect([for (final a in reread.accounts) a.id], ['a', 'b']);
      expect(reread.viewedId, 'b');
      expect(reread.accounts.first.address, 'a@contoso.example');
    },
  );

  test('removing the viewed account views the first remaining', () async {
    await list.add(account('a'));
    await list.add(account('b'));
    await list.add(account('c'));
    await list.setViewed('b');

    await list.remove('b');

    expect([for (final a in list.accounts) a.id], ['a', 'c']);
    expect(list.viewedId, 'a');
  });

  test('removing another account keeps the view', () async {
    await list.add(account('a'));
    await list.add(account('b'));
    await list.add(account('c'));
    await list.setViewed('a');

    await list.remove('b');

    expect(list.viewedId, 'a');
  });

  test('removing the last account clears the view', () async {
    await list.add(account('a'));

    await list.remove('a');

    expect(list.accounts, isEmpty);
    expect(list.viewedId, isNull);
    expect(AccountList(store).viewedId, isNull);
  });

  test('an unreadable list reads as empty', () {
    store.setString('blick.accounts', 'not json');

    expect(AccountList(store).accounts, isEmpty);
  });

  test('a list of malformed accounts reads as empty', () {
    store.setString('blick.accounts', '[{"id": 1}]');

    expect(AccountList(store).accounts, isEmpty);
  });
}
