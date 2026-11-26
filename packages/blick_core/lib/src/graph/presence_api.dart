// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'graph_api.dart';

const _sessionExpiration = 'PT1H';
const _presenceSettleDelay = Duration(milliseconds: 800);

/// The outcome of [GraphApi.applyPreferredPresence]: what Graph reports after
/// the write, and whether Microsoft honored the request. A caller must not
/// report success when [honored] is false.
class PresenceApplyResult {
  const PresenceApplyResult({
    required this.effective,
    required this.statusMessage,
    required this.honored,
  });

  final Presence effective;
  final String statusMessage;
  final bool honored;
}

mixin _PresenceApi on _GraphApiBase {
  Timer? _heartbeat;

  /// Current presence and the Teams status message, empty when none is set.
  Future<({Presence presence, String statusMessage})> fetchPresence() async {
    final data = await _http.get('/me/presence');
    final message = (data['statusMessage'] as Map?)?['message'] as Map?;
    return (
      presence: Presence.fromGraphAvailability(
        data['availability'] as String? ?? '',
      ),
      statusMessage: message?['content'] as String? ?? '',
    );
  }

  /// Pins the preferred presence for a day, overriding Teams' automatic
  /// detection. It shows only while a presence session exists. Does nothing
  /// for [Presence.unknown].
  Future<void> setUserPreferredPresence(Presence presence) async {
    final availability = presence.graphAvailability;
    final activity = presence.graphActivity;
    if (availability == null || activity == null) return;
    await _http.post('/me/presence/setUserPreferredPresence', {
      'availability': availability,
      'activity': activity,
      'expirationDuration': PreferredPresenceStore.pinExpirationIso8601,
    });
  }

  /// Drops the preferred presence so Teams resumes automatic detection.
  Future<void> clearUserPreferredPresence() =>
      _http.post('/me/presence/clearUserPreferredPresence', null);

  /// Registers this app as a presence session for an hour, so the preferred
  /// presence keeps applying when no Teams client holds a session. Offline is
  /// not a valid session state and is skipped, as is [Presence.unknown].
  Future<void> setSessionPresence(Presence presence) async {
    final availability = presence.graphAvailability;
    final activity = presence.graphActivity;
    if (availability == null ||
        activity == null ||
        presence == Presence.offline) {
      return;
    }
    await _http.post('/me/presence/setPresence', {
      'sessionId': _clientId,
      'availability': availability,
      'activity': activity,
      'expirationDuration': _sessionExpiration,
    });
  }

  /// Ends this app's presence session immediately instead of letting it lapse.
  Future<void> clearSessionPresence() =>
      _http.post('/me/presence/clearPresence', {'sessionId': _clientId});

  /// Sets the Teams status message; an empty string clears it.
  Future<void> setStatusMessage(String content) async {
    await _http.post('/me/presence/setStatusMessage', {
      'statusMessage': {
        'message': {'content': content, 'contentType': 'text'},
      },
    });
  }

  /// Applies a preferred presence end to end and reads back what Graph
  /// reports.
  ///
  /// [Presence.unknown] clears the pin and keeps the session at Available.
  /// [Presence.offline] ends the session and pins Offline, so the user shows
  /// Offline rather than the heartbeat's Available. Any other state renews
  /// the session at Available and pins that state.
  ///
  /// `honored` compares the read-back with the request, not the HTTP status.
  /// Presence is eventually consistent, so a first mismatch waits briefly and
  /// reads once more. A pin is recorded in [store] only for a state Graph
  /// applied.
  Future<PresenceApplyResult> applyPreferredPresence(
    Presence presence, {
    required PreferredPresenceStore store,
  }) async {
    final now = _now();
    switch (presence) {
      case Presence.offline:
        try {
          await clearSessionPresence();
        } on Exception {
          // The session lapses on its own otherwise.
        }
        await setUserPreferredPresence(Presence.offline);
        await store.pin(Presence.offline, now: now);
      case Presence.unknown:
        await _renewSession();
        await clearUserPreferredPresence();
        await store.clear();
      default:
        await _renewSession();
        await setUserPreferredPresence(presence);
    }

    var read = await fetchPresence();
    if (presence == Presence.unknown) {
      return PresenceApplyResult(
        effective: read.presence,
        statusMessage: read.statusMessage,
        honored: true,
      );
    }
    if (read.presence != presence) {
      await _sleep(_presenceSettleDelay);
      read = await fetchPresence();
    }
    final honored = read.presence == presence;
    if (honored) {
      await store.pin(presence, now: now);
    } else if (presence == Presence.offline) {
      await store.clear();
    }
    return PresenceApplyResult(
      effective: read.presence,
      statusMessage: read.statusMessage,
      honored: honored,
    );
  }

  /// Renews the presence session at Available, unless the user is pinned
  /// Offline, where any session would make them visible again. A failure is
  /// swallowed: the session is a heartbeat, not a result.
  Future<void> refreshPresenceSession({
    required PreferredPresenceStore store,
  }) async {
    if (store.current(now: _now())?.presence == Presence.offline) return;
    await _renewSession();
  }

  /// Renews the presence session every [interval] until [stopPresenceHeartbeat].
  /// Starting again replaces the running heartbeat.
  void startPresenceHeartbeat({
    required PreferredPresenceStore store,
    Duration interval = const Duration(minutes: 30),
  }) {
    stopPresenceHeartbeat();
    _heartbeat = _timerFactory(
      interval,
      (_) => unawaited(refreshPresenceSession(store: store)),
    );
  }

  void stopPresenceHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  /// Whether Outlook automatic replies are on, in any mode other than
  /// disabled.
  Future<bool> fetchOutOfOfficeEnabled() async =>
      (await _automaticReplies())['status'] != 'disabled';

  /// Turns automatic replies on, keeping existing reply text and filling an
  /// empty one with [defaultMessage].
  Future<void> enableAutomaticReplies(String defaultMessage) async {
    final current = await _automaticReplies();
    String textOr(Object? value) =>
        value is String && value.isNotEmpty ? value : defaultMessage;
    await _http.patch('/me/mailboxSettings', {
      'automaticRepliesSetting': {
        'status': 'alwaysEnabled',
        'externalAudience': current['externalAudience'] ?? 'all',
        'internalReplyMessage': textOr(current['internalReplyMessage']),
        'externalReplyMessage': textOr(current['externalReplyMessage']),
      },
    });
  }

  /// Turns automatic replies off, keeping the reply text for next time.
  Future<void> disableAutomaticReplies() => _http.patch('/me/mailboxSettings', {
    'automaticRepliesSetting': {'status': 'disabled'},
  });

  Future<Map<String, dynamic>> _automaticReplies() =>
      _http.get('/me/mailboxSettings/automaticRepliesSetting');

  Future<void> _renewSession() async {
    try {
      await setSessionPresence(Presence.available);
    } on Exception {
      // The honored check reports the visible consequence.
    }
  }
}
