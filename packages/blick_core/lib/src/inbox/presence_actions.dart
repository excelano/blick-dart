// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'inbox.dart';

mixin _PresenceActions on _InboxCore {
  /// Best effort: a failure shows unknown and does not count as a refresh
  /// failure.
  Future<({Presence presence, String statusMessage})> _fetchPresence() async {
    try {
      return await _graph.fetchPresence();
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return (presence: Presence.unknown, statusMessage: '');
    }
  }

  Future<bool> _fetchOutOfOffice() async {
    try {
      return await _graph.fetchOutOfOfficeEnabled();
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return false;
    }
  }

  /// Pins [presence], or returns to automatic presence for
  /// [Presence.unknown]. Picking a status means "I'm back", so Out of Office
  /// is turned off first. Shows what Graph reports afterwards, and returns
  /// false when Graph failed or did not apply the status.
  Future<bool> setPresence(Presence presence) async {
    final previous = _currentPresence;
    _currentPresence = presence;
    _changed();
    if (_isOutOfOffice && !await setOutOfOffice(false)) {
      _currentPresence = previous;
      _changed();
      return false;
    }
    try {
      final result = await _graph.applyPreferredPresence(
        presence,
        store: _preferredStore,
      );
      _currentPresence = result.effective;
      _customStatusMessage = result.statusMessage;
      _changed();
      if (!result.honored) {
        showTransientMessage(
          "Microsoft didn't apply that status.",
          TransientKind.info,
        );
        return false;
      }
      return true;
    } catch (error, stack) {
      _currentPresence = previous;
      _changed();
      _rethrowSignIn(error, stack);
      return false;
    }
  }

  Future<void> loadWorkingHours() async {
    try {
      _workingHours = await _graph.workingHours();
      _changed();
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
    }
  }

  Presence? get _workingHoursPresence {
    final hours = _workingHours;
    if (!_preferences.offlineOutsideWorkingHours || hours == null) return null;
    return hours.contains(_now()) ? null : Presence.offline;
  }

  /// Pins Offline outside working hours when that setting is on, and
  /// releases the pin Blick set itself once back inside them. A pin the user
  /// chose is left alone, and nothing changes while Out of Office is on.
  Future<void> reconcileAutomaticPresence() async {
    if (_isOutOfOffice) return;
    if (_preferences.offlineOutsideWorkingHours) await loadWorkingHours();
    final decision = AutomaticPresence.decide(
      desired: _workingHoursPresence,
      pin: _preferredStore.current(now: _now()),
      automaticExpiry: _automaticStore.automaticExpiry,
    );
    switch (decision) {
      case LeavePresence():
        return;
      case ApplyPresence(:final presence):
        if (await setPresence(presence)) {
          await _automaticStore.setAutomaticExpiry(
            _preferredStore.current(now: _now())?.expiry,
          );
        }
      case ReleasePresence():
        await _automaticStore.setAutomaticExpiry(null);
        await setPresence(Presence.unknown);
    }
  }

  /// Turns automatic replies on or off, optimistically. Returns false, with
  /// a banner, when Graph refuses.
  Future<bool> setOutOfOffice(bool on) async {
    final previous = _isOutOfOffice;
    _isOutOfOffice = on;
    _changed();
    try {
      if (on) {
        await _graph.enableAutomaticReplies(Inbox.defaultOutOfOfficeMessage);
      } else {
        await _graph.disableAutomaticReplies();
      }
      return true;
    } catch (error, stack) {
      _isOutOfOffice = previous;
      _changed();
      _rethrowSignIn(error, stack);
      showTransientMessage(
        "Couldn't update Out of Office. Try again.",
        TransientKind.error,
      );
      return false;
    }
  }

  /// Sets or clears the Teams status message, optimistically. Returns false
  /// when Graph failed.
  Future<bool> setCustomStatusMessage(String message) async {
    final trimmed = message.trim();
    final previous = _customStatusMessage;
    _customStatusMessage = trimmed;
    _changed();
    try {
      await _graph.setStatusMessage(trimmed);
      return true;
    } catch (error, stack) {
      _customStatusMessage = previous;
      _changed();
      _rethrowSignIn(error, stack);
      showTransientMessage(
        "Couldn't update your status. Try again.",
        TransientKind.error,
      );
      return false;
    }
  }
}
