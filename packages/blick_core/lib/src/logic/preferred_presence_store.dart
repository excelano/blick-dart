// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'key_value_store.dart';
import 'presence.dart';

/// Records the preferred presence Blick last pinned through Graph's
/// `setUserPreferredPresence`, with when that pin lapses. Graph exposes no
/// read for the preferred override or its expiry, so this is the only way to
/// know whether the app's own pin is still in effect.
class PreferredPresenceStore {
  /// The ISO 8601 expiration sent to Graph; [pinDuration] is its duration
  /// form and the two must agree.
  static const pinExpirationIso8601 = 'P1D';

  static const pinDuration = Duration(hours: 24);

  static const _presenceKey = 'preferredPresence';
  static const _expiryKey = 'preferredPresenceExpiry';

  final KeyValueStore _store;

  const PreferredPresenceStore(this._store);

  /// The presence pinned and when it lapses, or null when nothing is pinned or
  /// the pin has expired. Reading an expired pin clears it.
  ({Presence presence, DateTime expiry})? current({required DateTime now}) {
    final name = _store.getString(_presenceKey);
    final presence = name == null ? null : Presence.fromName(name);
    final expiryText = _store.getString(_expiryKey);
    final expiry = expiryText == null ? null : DateTime.tryParse(expiryText);
    if (presence == null || expiry == null) return null;
    if (!expiry.isAfter(now)) {
      unawaited(clear());
      return null;
    }
    return (presence: presence, expiry: expiry);
  }

  /// Records a freshly set pin, expiring [pinDuration] after [now].
  Future<void> pin(Presence presence, {required DateTime now}) async {
    await _store.setString(_presenceKey, presence.name);
    await _store.setString(
      _expiryKey,
      now.add(pinDuration).toUtc().toIso8601String(),
    );
  }

  Future<void> clear() async {
    await _store.remove(_presenceKey);
    await _store.remove(_expiryKey);
  }
}
