// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  group('NewMessageTracker.advance', () {
    test('first refresh seeds silently', () {
      final r = NewMessageTracker.advance(
        const NewMessageState(),
        emailIds: ['e1', 'e2'],
        chatKeys: ['c1'],
      );
      expect(r.newEmailIds, isEmpty);
      expect(r.newChatKeys, isEmpty);
      expect(r.state.seeded, isTrue);
      expect(r.state.emails, ['e1', 'e2']);
      expect(r.state.chats, ['c1']);
    });

    test('reports only unseen after seeding', () {
      const seeded = NewMessageState(
        seeded: true,
        emails: ['e1'],
        chats: ['c1'],
      );
      final r = NewMessageTracker.advance(
        seeded,
        emailIds: ['e1', 'e2', 'e3'],
        chatKeys: ['c1', 'c2'],
      );
      expect(r.newEmailIds, ['e2', 'e3']);
      expect(r.newChatKeys, ['c2']);
      expect(r.state.emails, ['e1', 'e2', 'e3']);
    });

    test('seen stays seen after leaving and returning', () {
      var state = const NewMessageState(seeded: true, emails: ['e1']);
      state = NewMessageTracker.advance(
        state,
        emailIds: [],
        chatKeys: [],
      ).state;
      final r = NewMessageTracker.advance(
        state,
        emailIds: ['e1'],
        chatKeys: [],
      );
      expect(r.newEmailIds, isEmpty);
    });

    test('a failed channel leaves its ledger untouched', () {
      const seeded = NewMessageState(
        seeded: true,
        emails: ['e1'],
        chats: ['c1'],
      );
      final r = NewMessageTracker.advance(
        seeded,
        emailIds: null,
        chatKeys: ['c1', 'c2'],
      );
      expect(r.state.emails, ['e1']);
      expect(r.newEmailIds, isEmpty);
      expect(r.newChatKeys, ['c2']);
    });

    test('duplicate ids in one refresh report once', () {
      const seeded = NewMessageState(seeded: true);
      final r = NewMessageTracker.advance(
        seeded,
        emailIds: ['e1', 'e1'],
        chatKeys: [],
      );
      expect(r.newEmailIds, ['e1']);
      expect(r.state.emails, ['e1']);
    });

    test('the cap drops the oldest first', () {
      final old = [for (var i = 0; i < NewMessageTracker.cap; i++) 'old$i'];
      final seeded = NewMessageState(seeded: true, emails: old);
      final r = NewMessageTracker.advance(
        seeded,
        emailIds: ['fresh'],
        chatKeys: [],
      );
      expect(r.state.emails.length, NewMessageTracker.cap);
      expect(r.state.emails.last, 'fresh');
      expect(r.state.emails, isNot(contains('old0')));
      expect(r.state.emails, contains('old1'));
    });
  });

  test('NewMessageTracker persists across instances and resets', () async {
    final store = MemoryKeyValueStore();

    await NewMessageTracker(store).record(emailIds: ['e1'], chatKeys: []);
    final second = await NewMessageTracker(
      store,
    ).record(emailIds: ['e1', 'e2'], chatKeys: ['c1']);
    expect(second.newEmailIds, ['e2']);
    expect(second.newChatKeys, ['c1']);

    await NewMessageTracker(store).reset();
    final afterReset = await NewMessageTracker(
      store,
    ).record(emailIds: ['e9'], chatKeys: []);
    expect(afterReset.newEmailIds, isEmpty);
  });

  group('StarredSender', () {
    test('normalises the address and trims the name', () {
      final sender = StarredSender(
        displayName: '  Ada Lovelace ',
        address: ' Ada@Example.COM ',
      );
      expect(sender.address, 'ada@example.com');
      expect(sender.displayName, 'Ada Lovelace');
      expect(sender.id, 'ada@example.com');
    });

    test('a blank name falls back to the address', () {
      final sender = StarredSender(
        displayName: '   ',
        address: 'ada@example.com',
      );
      expect(sender.displayName, 'ada@example.com');
    });
  });

  group('StarredSenderStore', () {
    late StarredSenderStore store;

    setUp(() => store = StarredSenderStore(MemoryKeyValueStore()));

    test('starts empty', () {
      expect(store.all(), isEmpty);
      expect(store.isAddressStarred('ada@example.com'), isFalse);
    });

    test('star then unstar', () async {
      await store.star(
        StarredSender(displayName: 'Ada Lovelace', address: 'ada@example.com'),
      );
      expect(store.isAddressStarred('ada@example.com'), isTrue);
      expect(store.all().length, 1);

      await store.unstar('ada@example.com');
      expect(store.isAddressStarred('ada@example.com'), isFalse);
      expect(store.all(), isEmpty);
    });

    test('matches the address regardless of case and whitespace', () async {
      await store.star(
        StarredSender(displayName: 'Ada', address: 'ada@example.com'),
      );
      expect(store.isAddressStarred('ADA@Example.com'), isTrue);
      expect(store.isAddressStarred('  ada@example.com\n'), isTrue);
      await store.unstar('ADA@EXAMPLE.COM');
      expect(store.all(), isEmpty);
    });

    test('matches the display name ignoring case', () async {
      await store.star(
        StarredSender(displayName: 'Ada Lovelace', address: 'ada@example.com'),
      );
      expect(store.isNameStarred('ada lovelace'), isTrue);
      expect(store.isNameStarred(' Ada Lovelace '), isTrue);
      expect(store.isNameStarred('Ada'), isFalse);
      expect(store.isNameStarred(''), isFalse);
    });

    test('restarring replaces the display name without duplicating', () async {
      await store.star(
        StarredSender(displayName: 'A. Lovelace', address: 'ada@example.com'),
      );
      await store.star(
        StarredSender(displayName: 'Ada Lovelace', address: 'Ada@Example.com'),
      );
      final all = store.all();
      expect(all.length, 1);
      expect(all.first.displayName, 'Ada Lovelace');
    });

    test('ignores an empty address', () async {
      await store.star(StarredSender(displayName: 'Nobody', address: '  '));
      expect(store.all(), isEmpty);
      expect(store.isAddressStarred(''), isFalse);
    });

    test('orders by name then address', () async {
      await store.star(
        StarredSender(displayName: 'grace', address: 'grace@example.com'),
      );
      await store.star(
        StarredSender(displayName: 'Ada', address: 'ada@example.com'),
      );
      await store.star(
        StarredSender(displayName: 'Ada', address: 'ada@another.example'),
      );
      expect(store.all().map((s) => s.address), [
        'ada@another.example',
        'ada@example.com',
        'grace@example.com',
      ]);
    });

    test('unstarring an unknown address is harmless', () async {
      await store.star(
        StarredSender(displayName: 'Ada', address: 'ada@example.com'),
      );
      await store.unstar('nobody@example.com');
      expect(store.all().length, 1);
    });
  });

  group('AutomaticPresence', () {
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      1800000000 * 1000,
      isUtc: true,
    );
    final otherExpiry = expiry.add(const Duration(hours: 1));

    test('applies when nothing is pinned', () {
      expect(
        AutomaticPresence.decide(
          desired: Presence.doNotDisturb,
          pin: null,
          automaticExpiry: null,
        ),
        const ApplyPresence(Presence.doNotDisturb),
      );
    });

    test('a manual pin wins', () {
      expect(
        AutomaticPresence.decide(
          desired: Presence.doNotDisturb,
          pin: (presence: Presence.busy, expiry: expiry),
          automaticExpiry: otherExpiry,
        ),
        isA<LeavePresence>(),
      );
      expect(
        AutomaticPresence.decide(
          desired: null,
          pin: (presence: Presence.busy, expiry: expiry),
          automaticExpiry: null,
        ),
        isA<LeavePresence>(),
      );
    });

    test('an automatic pin follows the new desire', () {
      expect(
        AutomaticPresence.decide(
          desired: Presence.offline,
          pin: (presence: Presence.doNotDisturb, expiry: expiry),
          automaticExpiry: expiry,
        ),
        const ApplyPresence(Presence.offline),
      );
    });

    test('an automatic pin already right is left', () {
      expect(
        AutomaticPresence.decide(
          desired: Presence.doNotDisturb,
          pin: (presence: Presence.doNotDisturb, expiry: expiry),
          automaticExpiry: expiry,
        ),
        isA<LeavePresence>(),
      );
    });

    test('an automatic pin is released when nothing is desired', () {
      expect(
        AutomaticPresence.decide(
          desired: null,
          pin: (presence: Presence.doNotDisturb, expiry: expiry),
          automaticExpiry: expiry,
        ),
        isA<ReleasePresence>(),
      );
    });

    test('nothing to do when nothing is pinned or desired', () {
      expect(
        AutomaticPresence.decide(
          desired: null,
          pin: null,
          automaticExpiry: expiry,
        ),
        isA<LeavePresence>(),
      );
    });

    test('the store keeps the focus presence and automatic expiry', () async {
      final store = AutomaticPresenceStore(MemoryKeyValueStore());
      expect(store.focusPresence, isNull);
      await store.setFocusPresence(Presence.doNotDisturb);
      await store.setAutomaticExpiry(expiry);
      expect(store.focusPresence, Presence.doNotDisturb);
      expect(store.automaticExpiry!.isAtSameMomentAs(expiry), isTrue);
      await store.setFocusPresence(null);
      await store.setAutomaticExpiry(null);
      expect(store.focusPresence, isNull);
      expect(store.automaticExpiry, isNull);
    });
  });

  group('PreferredPresenceStore', () {
    final now = DateTime.utc(2026, 11, 26, 9);

    test('holds a pin until it lapses, then clears it', () async {
      final backing = MemoryKeyValueStore();
      final store = PreferredPresenceStore(backing);
      expect(store.current(now: now), isNull);

      await store.pin(Presence.busy, now: now);
      final pin = store.current(now: now.add(const Duration(hours: 23)))!;
      expect(pin.presence, Presence.busy);
      expect(
        pin.expiry.isAtSameMomentAs(
          now.add(PreferredPresenceStore.pinDuration),
        ),
        isTrue,
      );

      expect(store.current(now: now.add(const Duration(hours: 24))), isNull);
      expect(backing.getString('preferredPresence'), isNull);
    });

    test('clear drops the pin', () async {
      final store = PreferredPresenceStore(MemoryKeyValueStore());
      await store.pin(Presence.away, now: now);
      await store.clear();
      expect(store.current(now: now), isNull);
    });
  });

  group('SolarClock', () {
    test('round-trips through JSON', () {
      final clock = SolarClock.create(
        enabled: true,
        latitude: 29.76,
        longitude: -95.37,
        scale: 'kiloseconds',
        precision: 2,
        hidesCivilTime: true,
      )!;
      expect(SolarClock.fromJson(clock.toJson()), clock);
    });

    test('round-trips through a store', () async {
      final store = MemoryKeyValueStore();
      expect(SolarClock.load(store), isNull);
      const clock = SolarClock(
        latitude: 29.76,
        longitude: -95.37,
        scale: Scale.spans,
        precision: Precision.high,
        hidesCivilTime: false,
      );
      await SolarClock.save(clock, store);
      expect(SolarClock.load(store), clock);
      await SolarClock.save(null, store);
      expect(SolarClock.load(store), isNull);
    });

    test('a disabled or unlocated clock is null', () {
      expect(
        SolarClock.create(
          enabled: false,
          latitude: 1,
          longitude: 1,
          scale: 'spans',
          precision: 1,
          hidesCivilTime: false,
        ),
        isNull,
      );
      expect(
        SolarClock.create(
          enabled: true,
          latitude: null,
          longitude: 1,
          scale: 'spans',
          precision: 1,
          hidesCivilTime: false,
        ),
        isNull,
      );
    });

    test('countdown falls back to civil without a clock', () {
      final now = DateTime.fromMillisecondsSinceEpoch(
        1800000000 * 1000,
        isUtc: true,
      );
      expect(
        meetingCountdown(
          now.add(const Duration(minutes: 10)),
          referenceDate: now,
          clock: null,
        ),
        'in 10 min',
      );
    });

    test('countdown, elapsed and speech use the solar scale', () {
      const clock = SolarClock(
        latitude: 29.76,
        longitude: -95.37,
        scale: Scale.kiloseconds,
        precision: Precision.medium,
        hidesCivilTime: false,
      );
      final now = DateTime.utc(2026, 11, 1, 17, 8);
      final later = DateTime.utc(2026, 11, 1, 18, 5, 6);
      expect(
        meetingCountdown(later, referenceDate: now, clock: clock),
        'in 3.5 ks',
      );
      expect(
        spokenCountdown(later, referenceDate: now, clock: clock),
        'in 3.5 kiloseconds',
      );
      expect(clock.elapsed(since: now, now: later), '3.4 ks ago');
      expect(clock.elapsed(since: now, now: now), 'just now');
      expect(
        clock.spoken(clock.position(DateTime.utc(2026, 11, 1, 17, 8))),
        '3.43 kiloseconds before solar noon',
      );
    });
  });
}
