// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import 'accounts.dart';
import 'session.dart';
import 'settings.dart';

/// Holds every signed-in account's workday: opens an [Inbox] for each
/// signed-in session (always, in demo mode), keeps them refreshed, hands them
/// the settings, and schedules the one morning brief across them. [run] and
/// [guard] act on the viewed account's inbox; a [SignInRequired] from any
/// inbox returns only its account to sign-in.
class AppController extends ChangeNotifier {
  AppController({
    required this.accounts,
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

  final Accounts accounts;
  final Settings settings;
  final AppLocalizations l10n;
  final bool demo;
  final Notifier _notifier;
  final KeyValueStore _store;
  final GraphApi Function(Session session) _makeGraph;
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

  final Map<Session, Inbox> _inboxes = {};
  final Set<Session> _watched = {};
  final Set<Session> _removing = {};
  Session? _viewed;

  /// The viewed account's inbox; null while that account is signed out.
  Inbox? get inbox => _inboxes[accounts.viewed];

  /// Every open inbox, in account order.
  Iterable<({Session session, Inbox inbox})> get openInboxes => [
    for (final session in accounts.sessions)
      if (_inboxes[session] case final inbox?) (session: session, inbox: inbox),
  ];

  Timer? _refreshTimer;
  Timer? _tickTimer;
  Future<void> _brief = Future.value();

  SolarClock? get solarClock => _preferences.solarClock;

  void start() {
    accounts.addListener(_sync);
    settings.addListener(_settingsChanged);
    _sync();
  }

  @override
  void dispose() {
    accounts.removeListener(_sync);
    for (final session in _watched) {
      session.removeListener(_sync);
    }
    settings.removeListener(_settingsChanged);
    for (final session in [..._inboxes.keys]) {
      _close(session);
    }
    clock.dispose();
    notificationToOpen.dispose();
    super.dispose();
  }

  /// Runs an inbox action the user asked for on the viewed inbox. A
  /// [SignInRequired] returns that account to sign-in; any other failure
  /// shows the transient banner. Returns null when it did not finish.
  /// [byUser] is false for work the app starts on its own, which does not
  /// count as the user being present.
  Future<T?> run<T>(
    Future<T> Function(Inbox inbox) action, {
    bool byUser = true,
  }) async {
    if (byUser) _userActed();
    final session = accounts.viewed;
    final inbox = _inboxes[session];
    if (session == null || inbox == null) return null;
    return _attempt(session, inbox, action);
  }

  /// Like [run] for a caller that shows its own failure: the error is
  /// rethrown after a [SignInRequired] has been handled.
  Future<T> guard<T>(
    Future<T> Function(Inbox inbox) action, {
    bool byUser = true,
  }) async {
    if (byUser) _userActed();
    final session = accounts.viewed;
    final inbox = _inboxes[session];
    if (session == null || inbox == null) throw const SignInRequired();
    try {
      return await action(inbox);
    } on SignInRequired {
      _signInRequired(session, inbox);
      rethrow;
    }
  }

  Future<void> refresh() {
    _userActed();
    return _refresh(_inboxes.keys);
  }

  void windowFocusGained() {
    windowFocused = true;
    unawaited(_refresh(_inboxes.keys, ifStale: true));
  }

  void windowFocusLost() {
    windowFocused = false;
    _userActed();
  }

  /// Views the account a clicked notification belongs to and hands the
  /// notification to the summary; one whose account was removed opens
  /// nothing, and one whose account is signed out only views it.
  Future<void> openNotification(LocalNotification notification) async {
    final id = notification.payload['account'];
    final session = accounts.sessions
        .where((session) => session.account.id == id)
        .firstOrNull;
    if (session == null) return;
    await accounts.view(session.account.id);
    if (_signedIn(session)) notificationToOpen.value = notification;
  }

  Future<void> setPresence(Presence presence) =>
      _everyAccount((inbox) => inbox.setPresence(presence));

  /// Turns Out of Office on every account to the opposite of the viewed
  /// account's, or of the first open inbox's while the viewed account is
  /// signed out.
  Future<void> toggleOutOfOffice() async {
    final shown = inbox ?? openInboxes.firstOrNull?.inbox;
    if (shown == null) return;
    final on = !shown.isOutOfOffice;
    await _everyAccount((inbox) => inbox.setOutOfOffice(on));
  }

  Future<void> setStatusMessage(String text) =>
      _everyAccount((inbox) => inbox.setCustomStatusMessage(text));

  /// Ends the account's presence session while its tokens still work,
  /// closes and resets its inbox, then removes the account and its stored
  /// data, and schedules the brief from the accounts that remain. A removal
  /// the keyring or store refuses reopens the account and shows the banner.
  Future<void> removeAccount(String id) async {
    final session = accounts.sessions
        .where((session) => session.account.id == id)
        .firstOrNull;
    if (session == null || !_removing.add(session)) return;
    final closing = _inboxes[session];
    if (closing != null) {
      await closing.endPresenceSession();
      _close(session);
      await _resetQuietly(closing);
    }
    var removed = true;
    try {
      await accounts.remove(id);
    } on Object {
      removed = false;
    }
    _removing.remove(session);
    if (!removed) {
      _sync();
      inbox?.showTransientMessage(
        l10n.removeAccountFailed,
        TransientKind.error,
      );
    }
    await _scheduleBrief();
  }

  /// Applies [change] to every open inbox at once. With two or more, the
  /// accounts it failed on are named in one banner on the viewed inbox.
  Future<void> _everyAccount(Future<bool> Function(Inbox inbox) change) async {
    _userActed();
    final open = openInboxes.toList();
    final results = await Future.wait([
      for (final (:session, :inbox) in open) _attempt(session, inbox, change),
    ]);
    if (open.length < 2) return;
    final failed = [
      for (var i = 0; i < open.length; i++)
        if (results[i] != true) ?accounts.labelFor(open[i].session.account.id),
    ];
    if (failed.isEmpty) return;
    inbox?.showTransientMessage(
      l10n.presenceFailedFor(failed.join(', ')),
      TransientKind.error,
    );
  }

  Future<T?> _attempt<T>(
    Session session,
    Inbox inbox,
    Future<T> Function(Inbox inbox) action,
  ) async {
    try {
      return await action(inbox);
    } on SignInRequired {
      _signInRequired(session, inbox);
    } on Object {
      if (identical(_inboxes[session], inbox)) {
        inbox.showTransientMessage(l10n.actionFailed, TransientKind.error);
      }
    }
    return null;
  }

  /// Refreshes the inboxes of [sessions] at once, then the brief.
  Future<void> _refresh(
    Iterable<Session> sessions, {
    bool ifStale = false,
  }) async {
    await Future.wait([
      for (final session in sessions.toList())
        if (_inboxes[session] case final inbox?)
          _attempt(
            session,
            inbox,
            (inbox) => ifStale ? inbox.refreshIfStale() : inbox.refresh(),
          ),
    ]);
    await _scheduleBrief();
  }

  /// Queues a brief run behind any running one, so the last scheduled
  /// reads the inboxes open when it starts.
  Future<void> _scheduleBrief() =>
      _brief = _brief.then((_) => _scheduleBriefNow());

  /// The brief is best effort: a notifier that cannot schedule it leaves the
  /// refresh alone.
  Future<void> _scheduleBriefNow() async {
    try {
      await scheduleDailyBrief(
        notifier: _notifier,
        preferences: _preferences,
        sources: [
          for (final (:session, :inbox) in openInboxes)
            (inbox: inbox, label: accounts.labelFor(session.account.id)),
        ],
        now: _now(),
      );
    } on Object {
      return;
    }
  }

  void _userActed() => _lastSeen = _now();

  bool _signedIn(Session session) =>
      demo || session.state == SessionState.signedIn;

  /// Opens and closes inboxes to match the sessions, and follows the view.
  void _sync() {
    final sessions = accounts.sessions;
    _watched.retainAll(sessions);
    for (final session in sessions) {
      if (_watched.add(session)) session.addListener(_sync);
    }
    var closed = false;
    for (final session in [..._inboxes.keys]) {
      if (!sessions.contains(session) || !_signedIn(session)) {
        unawaited(_resetQuietly(_close(session)));
        closed = true;
      }
    }
    final opened = [
      for (final session in sessions)
        if (_signedIn(session) &&
            !_inboxes.containsKey(session) &&
            !_removing.contains(session))
          session,
    ];
    for (final session in opened) {
      _open(session);
    }
    if (opened.isNotEmpty) {
      unawaited(_firstLoad(opened));
    } else if (closed) {
      unawaited(_scheduleBrief());
    }
    final viewed = accounts.viewed;
    if (!identical(viewed, _viewed)) {
      _viewed = viewed;
      if (viewed != null && !opened.contains(viewed)) {
        unawaited(_refresh([viewed], ifStale: true));
      }
    }
    notifyListeners();
  }

  void _open(Session session) {
    final id = session.account.id;
    final inbox = _inboxes[session] = Inbox(
      graph: _makeGraph(session),
      notifier: AccountNotifier(
        _notifier,
        accountId: id,
        label: () => accounts.labelFor(id),
      ),
      store: NamespacedStore(_store, id),
      now: _now,
      isWindowFocused: () => windowFocused,
      isUserPresent: () => userPresent,
    );
    inbox.addListener(notifyListeners);
    if (_refreshTimer == null) {
      _userActed();
      clock.value = _now();
      _refreshTimer = Timer.periodic(
        _refreshInterval,
        (_) => unawaited(_refresh(_inboxes.keys)),
      );
      _tickTimer = Timer.periodic(_tickInterval, (_) => _tick());
    }
  }

  Future<void> _firstLoad(List<Session> sessions) async {
    await Future.wait(sessions.map(_applySettings));
    await _refresh(sessions);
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
    await _refresh(_inboxes.keys);
  }

  /// Takes [session]'s inbox out of the controller, stopping the timers with
  /// the last one, and returns it for the caller to reset.
  Inbox _close(Session session) {
    final inbox = _inboxes.remove(session)!;
    inbox.removeListener(notifyListeners);
    if (_inboxes.isEmpty) {
      _refreshTimer?.cancel();
      _tickTimer?.cancel();
      _refreshTimer = _tickTimer = null;
    }
    notifyListeners();
    return inbox;
  }

  Future<void> _resetQuietly(Inbox inbox) async {
    try {
      await inbox.reset();
    } on Object {
      return;
    }
  }

  /// Returns [session] to sign-in, unless [inbox] is no longer its open one:
  /// a late failure from an inbox already closed leaves its successor alone.
  void _signInRequired(Session session, Inbox inbox) {
    if (demo || !identical(_inboxes[session], inbox)) return;
    session.signInRequired();
  }

  void _settingsChanged() => unawaited(_applySettingsEverywhere());

  Future<void> _applySettingsEverywhere() async {
    await Future.wait(_inboxes.keys.toList().map(_applySettings));
    await _scheduleBrief();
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

  Future<void> _applySettings(Session session) async {
    final inbox = _inboxes[session];
    if (inbox == null) return;
    final next = _preferences;
    final offlineChanged =
        next.offlineOutsideWorkingHours !=
        inbox.preferences.offlineOutsideWorkingHours;
    await _attempt(session, inbox, (inbox) => inbox.applyPreferences(next));
    if (offlineChanged && inbox.summary != null) {
      await _attempt(
        session,
        inbox,
        (inbox) => inbox.reconcileAutomaticPresence(),
      );
    }
    if (inbox.showingAllEmails != settings.showAllEmails) {
      await _attempt(
        session,
        inbox,
        (inbox) => inbox.setShowingAllEmails(settings.showAllEmails),
      );
    }
  }
}
