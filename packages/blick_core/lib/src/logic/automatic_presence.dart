// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'key_value_store.dart';
import 'presence.dart';

sealed class AutomaticPresenceDecision {
  const AutomaticPresenceDecision();
}

/// Pin [presence].
final class ApplyPresence extends AutomaticPresenceDecision {
  final Presence presence;

  const ApplyPresence(this.presence);

  @override
  bool operator ==(Object other) =>
      other is ApplyPresence && other.presence == presence;

  @override
  int get hashCode => presence.hashCode;
}

/// Drop the pin the app set automatically.
final class ReleasePresence extends AutomaticPresenceDecision {
  const ReleasePresence();
}

final class LeavePresence extends AutomaticPresenceDecision {
  const LeavePresence();
}

abstract final class AutomaticPresence {
  /// What to do about the presence pin given the presence a focus or meeting
  /// calls for ([desired], null for none), the current [pin], and the expiry of
  /// the pin the app itself set last ([automaticExpiry]). A pin the user set
  /// by hand is never touched.
  static AutomaticPresenceDecision decide({
    required Presence? desired,
    required ({Presence presence, DateTime expiry})? pin,
    required DateTime? automaticExpiry,
  }) {
    final pinIsAutomatic =
        pin != null &&
        automaticExpiry != null &&
        pin.expiry.isAtSameMomentAs(automaticExpiry);
    if (pin != null && !pinIsAutomatic) return const LeavePresence();
    if (desired != null) {
      return pin?.presence == desired
          ? const LeavePresence()
          : ApplyPresence(desired);
    }
    return pinIsAutomatic ? const ReleasePresence() : const LeavePresence();
  }
}

class AutomaticPresenceStore {
  static const _focusKey = 'focusPresence';
  static const _automaticExpiryKey = 'automaticPresenceExpiry';

  final KeyValueStore _store;

  const AutomaticPresenceStore(this._store);

  Presence? get focusPresence {
    final name = _store.getString(_focusKey);
    return name == null ? null : Presence.fromName(name);
  }

  Future<void> setFocusPresence(Presence? presence) => presence == null
      ? _store.remove(_focusKey)
      : _store.setString(_focusKey, presence.name);

  DateTime? get automaticExpiry {
    final text = _store.getString(_automaticExpiryKey);
    return text == null ? null : DateTime.tryParse(text);
  }

  Future<void> setAutomaticExpiry(DateTime? expiry) => expiry == null
      ? _store.remove(_automaticExpiryKey)
      : _store.setString(_automaticExpiryKey, expiry.toUtc().toIso8601String());
}
