// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'support.dart';

final _now = DateTime.utc(2026, 11, 26, 12);

class _Presence {
  _Presence({this.honors = true});

  final bool honors;
  var availability = 'Available';
  var message = '';
  var reads = 0;
  var failSession = false;

  Future<http.Response> call(http.Request request) async {
    final path = request.url.path;
    if (path == '/v1.0/me/presence') {
      reads++;
      return jsonResponse({
        'availability': availability,
        'statusMessage': {
          'message': {'content': message},
        },
      });
    }
    if (path.endsWith('/setUserPreferredPresence') && honors) {
      availability = bodyOf(request)['availability'] as String;
    }
    if (path.endsWith('/clearUserPreferredPresence')) {
      availability = 'Available';
    }
    if (path.endsWith('/setPresence') && failSession) {
      return http.Response('{}', 500);
    }
    return http.Response('', 200);
  }
}

void main() {
  final log = <http.Request>[];
  late PreferredPresenceStore store;
  setUp(() {
    log.clear();
    store = PreferredPresenceStore(MemoryKeyValueStore());
  });

  List<String> paths() =>
      log.map((r) => r.url.path.replaceFirst('/v1.0/me/presence', '')).toList();

  test(
    'fetchPresence maps the availability and reads the status message',
    () async {
      final fake = _Presence()
        ..availability = 'BusyIdle'
        ..message = 'Heads down';
      final api = apiFor(fake.call, log: log);
      final result = await api.fetchPresence();
      expect(result.presence, Presence.busy);
      expect(result.statusMessage, 'Heads down');
      expect(log.single.url.path, '/v1.0/me/presence');
    },
  );

  test('setUserPreferredPresence pins for a day', () async {
    final api = apiFor(_Presence().call, log: log);
    await api.setUserPreferredPresence(Presence.doNotDisturb);
    expect(log.single.url.path, '/v1.0/me/presence/setUserPreferredPresence');
    expect(bodyOf(log.single), {
      'availability': 'DoNotDisturb',
      'activity': 'DoNotDisturb',
      'expirationDuration': 'P1D',
    });
  });

  test(
    'offline pins with the OffWork activity; unknown sends nothing',
    () async {
      final api = apiFor(_Presence().call, log: log);
      await api.setUserPreferredPresence(Presence.offline);
      expect(bodyOf(log.single)['activity'], 'OffWork');
      log.clear();
      await api.setUserPreferredPresence(Presence.unknown);
      expect(log, isEmpty);
    },
  );

  test('clearUserPreferredPresence posts with no body', () async {
    final api = apiFor(_Presence().call, log: log);
    await api.clearUserPreferredPresence();
    expect(log.single.method, 'POST');
    expect(log.single.url.path, '/v1.0/me/presence/clearUserPreferredPresence');
    expect(log.single.body, isEmpty);
  });

  group('session', () {
    test('setSessionPresence uses the client id for an hour', () async {
      final api = apiFor(_Presence().call, log: log);
      await api.setSessionPresence(Presence.available);
      expect(log.single.url.path, '/v1.0/me/presence/setPresence');
      expect(bodyOf(log.single), {
        'sessionId': clientId,
        'availability': 'Available',
        'activity': 'Available',
        'expirationDuration': 'PT1H',
      });
    });

    test('offline and unknown are skipped', () async {
      final api = apiFor(_Presence().call, log: log);
      await api.setSessionPresence(Presence.offline);
      await api.setSessionPresence(Presence.unknown);
      expect(log, isEmpty);
    });

    test('clearSessionPresence names the session', () async {
      final api = apiFor(_Presence().call, log: log);
      await api.clearSessionPresence();
      expect(log.single.url.path, '/v1.0/me/presence/clearPresence');
      expect(bodyOf(log.single), {'sessionId': clientId});
    });
  });

  test('setStatusMessage posts a text message; empty clears', () async {
    final api = apiFor(_Presence().call, log: log);
    await api.setStatusMessage('Out to lunch');
    expect(log.single.url.path, '/v1.0/me/presence/setStatusMessage');
    expect(bodyOf(log.single), {
      'statusMessage': {
        'message': {'content': 'Out to lunch', 'contentType': 'text'},
      },
    });
  });

  group('applyPreferredPresence', () {
    test('a state renews the session, pins it and reads back', () async {
      final fake = _Presence();
      final api = apiFor(fake.call, log: log, now: _now);
      final result = await api.applyPreferredPresence(
        Presence.busy,
        store: store,
      );
      expect(paths(), ['/setPresence', '/setUserPreferredPresence', '']);
      expect(result.effective, Presence.busy);
      expect(result.honored, isTrue);
      expect(store.current(now: _now)?.presence, Presence.busy);
    });

    test(
      'unknown clears the pin and is honored whatever auto resolves to',
      () async {
        await store.pin(Presence.busy, now: _now);
        final api = apiFor(_Presence().call, log: log, now: _now);
        final result = await api.applyPreferredPresence(
          Presence.unknown,
          store: store,
        );
        expect(paths(), ['/setPresence', '/clearUserPreferredPresence', '']);
        expect(result.honored, isTrue);
        expect(store.current(now: _now), isNull);
      },
    );

    test('offline ends the session first and pins offline', () async {
      final api = apiFor(_Presence().call, log: log, now: _now);
      final result = await api.applyPreferredPresence(
        Presence.offline,
        store: store,
      );
      expect(paths(), ['/clearPresence', '/setUserPreferredPresence', '']);
      expect(result.honored, isTrue);
      expect(store.current(now: _now)?.presence, Presence.offline);
    });

    test(
      'a refused state reads twice after a settle delay and is not honored',
      () async {
        final fake = _Presence(honors: false);
        final sleeps = <Duration>[];
        final api = apiFor(
          fake.call,
          log: log,
          now: _now,
          sleep: (d) async => sleeps.add(d),
        );
        final result = await api.applyPreferredPresence(
          Presence.busy,
          store: store,
        );
        expect(result.honored, isFalse);
        expect(result.effective, Presence.available);
        expect(fake.reads, 2);
        expect(sleeps, [const Duration(milliseconds: 800)]);
        expect(store.current(now: _now), isNull);
      },
    );

    test('a refused offline releases the eager pin', () async {
      final fake = _Presence(honors: false);
      final api = apiFor(fake.call, now: _now);
      final result = await api.applyPreferredPresence(
        Presence.offline,
        store: store,
      );
      expect(result.honored, isFalse);
      expect(store.current(now: _now), isNull);
    });

    test('a failed session renewal does not stop the pin', () async {
      final fake = _Presence()..failSession = true;
      final api = apiFor(fake.call, now: _now);
      final result = await api.applyPreferredPresence(
        Presence.away,
        store: store,
      );
      expect(result.honored, isTrue);
      expect(store.current(now: _now)?.presence, Presence.away);
    });
  });

  group('heartbeat', () {
    late void Function(Timer) tick;
    late Duration period;
    late _FakeTimer timer;

    PeriodicTimerFactory factory() => (interval, callback) {
      period = interval;
      tick = callback;
      return timer = _FakeTimer();
    };

    test('renews the session on each tick until stopped', () async {
      final api = apiFor(
        _Presence().call,
        log: log,
        now: _now,
        timerFactory: factory(),
      );
      api.startPresenceHeartbeat(store: store);
      expect(period, const Duration(minutes: 30));
      expect(log, isEmpty);

      tick(timer);
      await pumpEventQueue();
      expect(paths(), ['/setPresence']);
      expect(bodyOf(log.single)['availability'], 'Available');

      api.stopPresenceHeartbeat();
      expect(timer.cancelled, isTrue);
    });

    test('stays silent while pinned offline', () async {
      await store.pin(Presence.offline, now: _now);
      final api = apiFor(
        _Presence().call,
        log: log,
        now: _now,
        timerFactory: factory(),
      );
      api.startPresenceHeartbeat(
        store: store,
        interval: const Duration(minutes: 5),
      );
      expect(period, const Duration(minutes: 5));
      tick(timer);
      await pumpEventQueue();
      expect(log, isEmpty);
    });

    test('a failed renewal does not escape', () async {
      final fake = _Presence()..failSession = true;
      final api = apiFor(fake.call, now: _now, timerFactory: factory());
      api.startPresenceHeartbeat(store: store);
      tick(timer);
      await pumpEventQueue();
    });

    test('starting again cancels the running timer', () {
      final api = apiFor(_Presence().call, timerFactory: factory());
      api.startPresenceHeartbeat(store: store);
      final first = timer;
      api.startPresenceHeartbeat(store: store);
      expect(first.cancelled, isTrue);
      expect(timer.cancelled, isFalse);
    });
  });

  group('automatic replies', () {
    test('enabled unless the status is disabled', () async {
      for (final (status, expected) in [
        ('disabled', false),
        ('alwaysEnabled', true),
        ('scheduled', true),
      ]) {
        final api = apiFor(
          (_) async => jsonResponse({'status': status}),
          log: log,
        );
        expect(await api.fetchOutOfOfficeEnabled(), expected);
        expect(
          log.last.url.path,
          '/v1.0/me/mailboxSettings/automaticRepliesSetting',
        );
      }
    });

    test('enabling keeps existing text and fills only the empty one', () async {
      final api = apiFor(
        (request) async => request.method == 'GET'
            ? jsonResponse({
                'status': 'disabled',
                'externalAudience': 'contactsOnly',
                'internalReplyMessage': 'Back Monday',
                'externalReplyMessage': '',
              })
            : http.Response('', 200),
        log: log,
      );
      await api.enableAutomaticReplies('Out of office');
      expect(log.last.method, 'PATCH');
      expect(log.last.url.path, '/v1.0/me/mailboxSettings');
      expect(bodyOf(log.last), {
        'automaticRepliesSetting': {
          'status': 'alwaysEnabled',
          'externalAudience': 'contactsOnly',
          'internalReplyMessage': 'Back Monday',
          'externalReplyMessage': 'Out of office',
        },
      });
    });

    test('enabling defaults the audience to all', () async {
      final api = apiFor(
        (request) async => request.method == 'GET'
            ? jsonResponse({'status': 'disabled'})
            : http.Response('', 200),
        log: log,
      );
      await api.enableAutomaticReplies('Away');
      final setting = bodyOf(log.last)['automaticRepliesSetting'] as Map;
      expect(setting['externalAudience'], 'all');
      expect(setting['internalReplyMessage'], 'Away');
    });

    test('disabling patches the status only', () async {
      final api = apiFor((_) async => http.Response('', 200), log: log);
      await api.disableAutomaticReplies();
      expect(bodyOf(log.single), {
        'automaticRepliesSetting': {'status': 'disabled'},
      });
    });
  });
}

class _FakeTimer implements Timer {
  var cancelled = false;

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;
}
