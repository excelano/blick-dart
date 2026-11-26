// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import 'session.dart';
import 'settings.dart';

/// Holds the signed-in workday: opens an [Inbox] while the session is signed
/// in (always, in demo mode), keeps it refreshed, hands it the settings, and
/// routes every action through [run] or [guard], so a [SignInRequired] from
/// anywhere returns the app to sign-in.
class AppController extends ChangeNotifier {
  AppController({
    required this.session,
    required this.settings,
    required this.l10n,
    required this._notifier,
    required this._store,
    required this._makeGraph,
    this.demo = false,
    DateTime Function()? now,
    this._refreshInterval = const Duration(minutes: 5),
    this._tickInterval = const Duration(seconds: 30),
  }) : _now = now ?? DateTime.now,
       clock = ValueNotifier(now?.call() ?? DateTime.now());

  final Session session;
  final Settings settings;
  final AppLocalizations l10n;
  final bool demo;
  final Notifier _notifier;
  final KeyValueStore _store;
  final GraphApi Function() _makeGraph;
  final DateTime Function() _now;
  final Duration _refreshInterval;
  final Duration _tickInterval;

  /// The time the countdowns read, advanced every 30 seconds.
  final ValueNotifier<DateTime> clock;

  /// A notification the user clicked, for the summary to open.
  final ValueNotifier<LocalNotification?> notificationToOpen = ValueNotifier(
    null,
  );

  /// Whether the window has focus; new-message nudges stay quiet while it
  /// does.
  bool windowFocused = true;

  Inbox? _inbox;
  Inbox? get inbox => _inbox;

  Timer? _refreshTimer;
  Timer? _tickTimer;

  SolarClock? get solarClock => _inbox?.preferences.solarClock;

  void start() {
    session.addListener(_sessionChanged);
    settings.addListener(_settingsChanged);
    _sessionChanged();
  }

  @override
  void dispose() {
    session.removeListener(_sessionChanged);
    settings.removeListener(_settingsChanged);
    _close();
    clock.dispose();
    notificationToOpen.dispose();
    super.dispose();
  }

  /// Runs an inbox action. A [SignInRequired] goes back to sign-in; any other
  /// failure shows the transient banner. Returns null when it did not finish.
  Future<T?> run<T>(Future<T> Function(Inbox inbox) action) async {
    final inbox = _inbox;
    if (inbox == null) return null;
    try {
      return await action(inbox);
    } on SignInRequired {
      await _signInRequired();
    } on Object {
      if (identical(inbox, _inbox)) {
        inbox.showTransientMessage(l10n.actionFailed, TransientKind.error);
      }
    }
    return null;
  }

  /// Like [run] for a caller that shows its own failure: the error is
  /// rethrown after a [SignInRequired] has been handled.
  Future<T> guard<T>(Future<T> Function(Inbox inbox) action) async {
    final inbox = _inbox;
    if (inbox == null) throw const SignInRequired();
    try {
      return await action(inbox);
    } on SignInRequired {
      await _signInRequired();
      rethrow;
    }
  }

  Future<void> refresh() => run((inbox) => inbox.refresh());

  void windowFocusGained() {
    windowFocused = true;
    unawaited(run((inbox) => inbox.refreshIfStale()));
  }

  void windowFocusLost() => windowFocused = false;

  Future<void> signOut() => session.signOut();

  bool get _signedIn => demo || session.state == SessionState.signedIn;

  void _sessionChanged() {
    if (_signedIn && _inbox == null) {
      _open();
    } else if (!_signedIn && _inbox != null) {
      final inbox = _inbox!;
      _close();
      unawaited(_resetQuietly(inbox));
    }
  }

  void _open() {
    final inbox = _inbox = Inbox(
      graph: _makeGraph(),
      notifier: _notifier,
      store: _store,
      now: _now,
      isWindowFocused: () => windowFocused,
    );
    inbox.addListener(notifyListeners);
    _refreshTimer = Timer.periodic(_refreshInterval, (_) => refresh());
    _tickTimer = Timer.periodic(_tickInterval, (_) => clock.value = _now());
    notifyListeners();
    unawaited(_firstLoad(inbox));
  }

  Future<void> _firstLoad(Inbox inbox) async {
    await _applySettings(inbox);
    await run((inbox) => inbox.refresh());
  }

  void _close() {
    _refreshTimer?.cancel();
    _tickTimer?.cancel();
    _refreshTimer = _tickTimer = null;
    _inbox?.removeListener(notifyListeners);
    _inbox = null;
    notifyListeners();
  }

  Future<void> _resetQuietly(Inbox inbox) async {
    try {
      await inbox.reset();
    } on Object {
      return;
    }
  }

  Future<void> _signInRequired() async {
    if (demo || _inbox == null) return;
    session.signInRequired();
  }

  void _settingsChanged() {
    final inbox = _inbox;
    if (inbox != null) unawaited(_applySettings(inbox));
  }

  InboxPreferences get _preferences => InboxPreferences(
    meetingReminders: settings.meetingReminders,
    newEmailNudge: settings.newEmailNudge,
    newChatNudge: settings.newChatNudge,
    morningBrief: settings.morningBrief,
    morningBriefMinutes: settings.morningBriefTime,
    morningBriefWeekdaysOnly: settings.morningBriefWeekdaysOnly,
    combinedInbox: settings.combinedInbox,
    offlineOutsideWorkingHours: settings.offlineOutsideWorkingHours,
    solarClock: SolarClock.create(
      enabled: settings.useBogenzeit,
      latitude: settings.bogenzeitLatitude,
      longitude: settings.bogenzeitLongitude,
      scale: Scale.standard.name,
      precision: Precision.standard.index,
      hidesCivilTime: false,
    ),
  );

  Future<void> _applySettings(Inbox inbox) async {
    final next = _preferences;
    final offlineChanged =
        next.offlineOutsideWorkingHours !=
        inbox.preferences.offlineOutsideWorkingHours;
    await run((inbox) => inbox.applyPreferences(next));
    if (offlineChanged && inbox.summary != null) {
      await run((inbox) => inbox.reconcileAutomaticPresence());
    }
    if (inbox.showingAllEmails != settings.showAllEmails) {
      await run((inbox) => inbox.setShowingAllEmails(settings.showAllEmails));
    }
  }
}
