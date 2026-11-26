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
  bool windowFocused = false;

  /// Exits the app; the desktop shell supplies it.
  VoidCallback? onQuit;

  /// How long after the window last had focus, or the user last acted, they
  /// still count as present.
  static const presenceWindow = Duration(minutes: 15);

  DateTime? _lastSeen;

  /// Whether the user is at the desk, as far as Blick can tell: the window
  /// has focus, or had it or saw an action within [presenceWindow]. Only then
  /// does a refresh renew the presence session that shows them Available.
  bool get userPresent {
    if (windowFocused) return true;
    final lastSeen = _lastSeen;
    return lastSeen != null && _now().difference(lastSeen) < presenceWindow;
  }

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

  /// Runs an inbox action the user asked for. A [SignInRequired] goes back to
  /// sign-in; any other failure shows the transient banner. Returns null when
  /// it did not finish. [byUser] is false for work the app starts on its own,
  /// which does not count as the user being present.
  Future<T?> run<T>(
    Future<T> Function(Inbox inbox) action, {
    bool byUser = true,
  }) {
    if (byUser) _userActed();
    return _attempt(action);
  }

  Future<T?> _attempt<T>(Future<T> Function(Inbox inbox) action) async {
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
  Future<T> guard<T>(
    Future<T> Function(Inbox inbox) action, {
    bool byUser = true,
  }) async {
    if (byUser) _userActed();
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
    unawaited(_attempt((inbox) => inbox.refreshIfStale()));
  }

  void windowFocusLost() {
    windowFocused = false;
    _userActed();
  }

  /// Ends Blick's presence session while the tokens still work, then signs
  /// out; a sign-out the keyring refuses shows the banner.
  Future<void> signOut() async {
    final inbox = _inbox;
    await inbox?.endPresenceSession();
    try {
      await session.signOut();
    } on Object {
      if (identical(inbox, _inbox)) {
        inbox?.showTransientMessage(l10n.signOutFailed, TransientKind.error);
      }
    }
  }

  void _userActed() => _lastSeen = _now();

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
    _userActed();
    final inbox = _inbox = Inbox(
      graph: _makeGraph(),
      notifier: _notifier,
      store: _store,
      now: _now,
      isWindowFocused: () => windowFocused,
      isUserPresent: () => userPresent,
    );
    inbox.addListener(notifyListeners);
    clock.value = _now();
    _refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => unawaited(_attempt((inbox) => inbox.refresh())),
    );
    _tickTimer = Timer.periodic(_tickInterval, (_) => _tick());
    notifyListeners();
    unawaited(_firstLoad(inbox));
  }

  Future<void> _firstLoad(Inbox inbox) async {
    await _applySettings(inbox);
    await _attempt((inbox) => inbox.refresh());
  }

  /// Advances the countdowns. Timers do not run while the machine sleeps, so
  /// a tick far later on the wall clock than its interval follows a resume:
  /// the notifications are timed again and the workday reloaded.
  void _tick() {
    final now = _now();
    final resumed = now.difference(clock.value) > _tickInterval * 4;
    clock.value = now;
    if (resumed) unawaited(_resumed());
  }

  Future<void> _resumed() async {
    await _notifier.rearm().catchError((Object _) {});
    await _attempt((inbox) => inbox.refresh());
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
    await _attempt((inbox) => inbox.applyPreferences(next));
    if (offlineChanged && inbox.summary != null) {
      await _attempt((inbox) => inbox.reconcileAutomaticPresence());
    }
    if (inbox.showingAllEmails != settings.showAllEmails) {
      await _attempt(
        (inbox) => inbox.setShowingAllEmails(settings.showAllEmails),
      );
    }
  }
}
