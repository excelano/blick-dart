// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/src/inbox/meetings_store.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final base = DateTime.utc(2026, 11, 26, 15);
  DateTime at(int minutes) => base.add(Duration(minutes: minutes));

  test('reloading today keeps a meeting the agenda still lists', () {
    final store = MeetingsStore()
      ..loadToday(
        next: meeting('m1', start: at(0), end: at(30)),
        laterToday: [meeting('m2', start: at(60), end: at(90))],
      )
      ..loadAgenda([meeting('m2', start: at(60), end: at(90))]);

    store.loadToday(laterToday: []);

    expect(store.nextMeeting, isNull);
    expect(store.meetingWithId('m1'), isNull);
    expect([for (final m in store.agendaMeetings) m.id], ['m2']);
  });

  test('reloading the invites keeps today and the agenda', () {
    final store = MeetingsStore()
      ..loadToday(
        next: meeting('m1', start: at(0), end: at(30)),
        laterToday: [],
      )
      ..loadAgenda([meeting('a1', start: at(2000), end: at(2030))])
      ..loadInvites(
        matched: {'e1': meeting('m1', start: at(0), end: at(30))},
        reference: [
          meeting('a1', start: at(2000), end: at(2030)),
          meeting('r1', start: at(3000), end: at(3030)),
        ],
      );

    store.loadInvites(matched: {}, reference: []);

    expect(store.meetingWithId('m1'), isNotNull);
    expect(store.meetingWithId('a1'), isNotNull);
    expect(store.meetingWithId('r1'), isNull);
    expect(store.inviteMeetings, isEmpty);
  });

  test('remove returns a restore that puts every index back', () {
    final store = MeetingsStore()
      ..loadToday(
        next: meeting('m1', start: at(0), end: at(30)),
        laterToday: [meeting('m2', start: at(60), end: at(90))],
      )
      ..loadInvites(
        matched: {'e1': meeting('m1', start: at(0), end: at(30))},
        reference: [],
      );

    final restore = store.remove('m1');
    expect(store.nextMeeting?.id, 'm2');
    expect(store.inviteMeetings, isEmpty);

    restore();
    expect(store.nextMeeting?.id, 'm1');
    expect(store.inviteMeetings.keys, ['e1']);
  });
}
