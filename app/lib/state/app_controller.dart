// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import 'account_presence.dart';
import 'accounts.dart';
import 'session.dart';
import 'settings.dart';

/// Holds every signed-in account's workday: opens an [Inbox] for each
/// signed-in session (always, in demo mode), keeps them refreshed, hands them
/// the settings, and schedules the one morning brief across them. [run] and
/// [guard] act on the [workday] shown; a [SignInRequired] from any inbox
/// returns only its account to sign-in.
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

  /// How long removing an account waits for Teams to drop its presence
  /// session, which lapses on its own anyway.
  static const _endPresenceWait = Duration(seconds: 2);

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
  MergedWorkday? _merged;
  List<Inbox> _mergedInboxes = const [];
  bool _disposed = false;

  /// The viewed account's inbox; null while that account is signed out or
  /// while viewing all accounts.
  Inbox? get inbox => _inboxes[accounts.viewed];

  /// The workday shown: the viewed account's inbox, or while viewing all
  /// accounts every open inbox merged; null when none is open.
  Workday? get workday => accounts.viewingAll ? _merged : inbox;

  /// The account's open inbox, for an action bound to the account that
  /// sends it.
  Inbox? inboxFor(String accountId) => _inboxes[_sessionOf(accountId)];

  /// Every open inbox, in account order.
  Iterable<({Session session, Inbox inbox})> get openInboxes => [
    for (final session in accounts.sessions)
      if (_inboxes[session] case final inbox?) (session: session, inbox: inbox),
  ];

  /// Every open account's presence while viewing all accounts and they
  /// disagree on it or on Out of Office; empty otherwise.
  List<AccountPresence> get mixedPresences {
    if (!accounts.viewingAll) return const [];
    final presences = [
      for (final (:session, :inbox) in openInboxes)
        if (accounts.labelFor(session.account.id) case final label?)
          (
            label: label,
            presence: inbox.currentPresence,
            isOutOfOffice: inbox.isOutOfOffice,
          ),
    ];
    final shown = {
      for (final account in presences)
        account.isOutOfOffice ? null : account.presence,
    };
    return shown.length > 1 ? presences : const [];
  }

  Timer? _refreshTimer;
  Timer? _tickTimer;
  Future<void> _brief = Future.value();
  Future<void> _rearmed = Future.value();

  SolarClock? get solarClock => _preferences.solarClock;

  void start() {
    accounts.addListener(_sync);
    settings.addListener(_settingsChanged);
    _sync();
  }

  @override
  void dispose() {
    _disposed = true;
    _syncMerged();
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

  /// Runs an action the user asked for on the [workday] shown. A
  /// [SignInRequired] returns its account to sign-in; any other failure
  /// shows the transient banner. Returns null when it did not finish.
  /// [byUser] is false for work the app starts on its own, which does not
  /// count as the user being present.
  Future<T?> run<T>(
    Future<T> Function(Workday workday) action, {
    bool byUser = true,
  }) async {
    if (byUser) _userActed();
    final workday = this.workday;
    if (workday == null) return null;
    return _attempt(workday, action);
  }

  /// Like [run] for a caller that shows its own failure: the error is
  /// rethrown after a [SignInRequired] has been handled.
  Future<T> guard<T>(
    Future<T> Function(Workday workday) action, {
    bool byUser = true,
  }) {
    if (byUser) _userActed();
    return _guard(workday, action);
  }

  /// Like [guard] on the open inbox of the account [accountId], for an
  /// action that sends from that account; with no account, or none open, it
  /// throws [SignInRequired].
  Future<T> guardInbox<T>(
    String? accountId,
    Future<T> Function(Inbox inbox) action,
  ) {
    _userActed();
    return _guard(accountId == null ? null : inboxFor(accountId), action);
  }

  /// Like [run] on the open inbox of the account [accountId]; does nothing
  /// when that account has none.
  Future<T?> runInbox<T>(
    String? accountId,
    Future<T> Function(Inbox inbox) action, {
    bool byUser = true,
  }) async {
    if (byUser) _userActed();
    final inbox = accountId == null ? null : inboxFor(accountId);
    if (inbox == null) return null;
    return _attempt(inbox, action);
  }

  /// Like [guardInbox] on the account that holds the email. An email no open
  /// account holds fails with a [StateError].
  Future<T> guardOwnerOfEmail<T>(
    String emailId,
    Future<T> Function(Inbox inbox) action,
  ) async {
    final owner = ownerOfEmail(emailId);
    if (owner == null && workday != null) {
      throw StateError('no account holds $emailId');
    }
    return guardInbox(owner, action);
  }

  /// The account that holds the email [emailId]: the viewed one, or while
  /// viewing all accounts the one the merged workday finds it in.
  String? ownerOfEmail(String emailId) => accounts.viewingAll
      ? _merged?.accountIdOfEmail(emailId)
      : accounts.viewed?.account.id;

  /// The account that holds [chat], as [ownerOfEmail] finds an email's.
  String? ownerOfChat(ChatMessage chat) => accounts.viewingAll
      ? _merged?.accountIdOfChat(chat)
      : accounts.viewed?.account.id;

  Future<T> _guard<W extends Workday, T>(
    W? workday,
    Future<T> Function(W workday) action,
  ) async {
    if (workday == null) throw const SignInRequired();
    try {
      return await action(workday);
    } on SignInRequired {
      _signInRequired(workday);
      rethrow;
    }
  }

  Future<void> refresh() {
    _userActed();
    return _refresh(_inboxes.keys);
  }

  Future<void> refreshInBackground() async {
    if (_inboxes.isNotEmpty) return _refresh(_inboxes.keys);
    final sessions = [
      for (final session in accounts.sessions)
        if (_signedIn(session)) session,
    ];
    sessions.forEach(_open);
    await _firstLoad(sessions);
  }

  void windowFocusGained() {
    windowFocused = true;
    unawaited(_refresh(_inboxes.keys, ifStale: true));
  }

  void windowFocusLost() {
    windowFocused = false;
    _userActed();
  }

  /// Views the account a clicked notification belongs to, unless viewing
  /// all accounts, where the merged workday learns that account owns the
  /// email or chat it names, and hands the notification to the summary; one
  /// whose account was removed opens nothing, and one whose account is
  /// signed out only views it.
  Future<void> openNotification(LocalNotification notification) async {
    final payload = notification.payload;
    final session = _sessionOf(payload['account']);
    if (session == null) return;
    if (accounts.viewingAll) {
      _merged?.rememberOwner(
        session.account.id,
        emailId: payload['emailId'],
        chatId: payload['chatId'],
      );
    } else {
      await accounts.view(session.account.id);
    }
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
    final session = _sessionOf(id);
    if (session == null || !_removing.add(session)) return;
    final closing = _inboxes[session];
    if (closing != null) {
      await closing.endPresenceSession().timeout(
        _endPresenceWait,
        onTimeout: () {},
      );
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
      workday?.showTransientMessage(
        l10n.removeAccountFailed,
        TransientKind.error,
      );
    }
    await _scheduleBrief();
  }

  /// Applies [change] to every open inbox at once. With two or more, the
  /// accounts it failed on are named in one banner on the [workday] shown.
  Future<void> _everyAccount(Future<bool> Function(Inbox inbox) change) async {
    _userActed();
    final open = openInboxes.toList();
    final results = await Future.wait([
      for (final (:inbox, session: _) in open) _attempt(inbox, change),
    ]);
    if (open.length < 2) return;
    final failed = [
      for (var i = 0; i < open.length; i++)
        if (results[i] != true) ?accounts.labelFor(open[i].session.account.id),
    ];
    if (failed.isEmpty) return;
    workday?.showTransientMessage(
      l10n.presenceFailedFor(failed.join(', ')),
      TransientKind.error,
    );
  }

  Future<T?> _attempt<W extends Workday, T>(
    W workday,
    Future<T> Function(W workday) action,
  ) async {
    try {
      return await action(workday);
    } on SignInRequired {
      _signInRequired(workday);
    } on Object {
      final shown = _isOpen(workday)
          ? workday
          : workday is MergedWorkday
          ? _merged
          : null;
      shown?.showTransientMessage(l10n.actionFailed, TransientKind.error);
    }
    return null;
  }

  bool _isOpen(Workday workday) =>
      identical(workday, _merged) ||
      _inboxes.values.any((inbox) => identical(inbox, workday));

  /// Refreshes the inboxes of [sessions] at once, then the brief. After a
  /// resume the notifications are timed again first, since a refresh replaces
  /// the ones still pending, overdue or not.
  Future<void> _refresh(
    Iterable<Session> sessions, {
    bool ifStale = false,
  }) async {
    final refreshed = sessions.toList();
    _noticeResume();
    await _rearmed;
    await Future.wait([
      for (final session in refreshed)
        if (_inboxes[session] case final inbox?)
          _attempt(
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

  Session? _sessionOf(String? accountId) => accounts.sessions
      .where((session) => session.account.id == accountId)
      .firstOrNull;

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
      _startTimers();
      unawaited(_firstLoad(opened));
    } else if (closed) {
      unawaited(_scheduleBrief());
    }
    final viewed = accounts.viewed;
    if (!identical(viewed, _viewed)) {
      _viewed = viewed;
      final shown = [
        for (final session in viewed == null ? _inboxes.keys : [viewed])
          if (!opened.contains(session)) session,
      ];
      if (shown.isNotEmpty) unawaited(_refresh(shown, ifStale: true));
    }
    _syncMerged();
    notifyListeners();
  }

  /// Merges the open inboxes while viewing all accounts, building a new
  /// merged workday, seeded with the owners the old one remembered, and
  /// disposing the old one whenever they change, and none once the
  /// controller is disposed.
  void _syncMerged() {
    final open = [if (accounts.viewingAll && !_disposed) ...openInboxes];
    final inboxes = [for (final (:inbox, session: _) in open) inbox];
    if (listEquals(inboxes, _mergedInboxes)) return;
    final memory = _merged?.memory;
    _merged
      ?..removeListener(notifyListeners)
      ..dispose();
    _mergedInboxes = inboxes;
    if (inboxes.isEmpty) {
      _merged = null;
      return;
    }
    final members = [
      for (final (:session, :inbox) in open)
        (accountId: session.account.id, inbox: inbox),
    ];
    _merged = MergedWorkday(
      members,
      memory: memory,
      onSignInRequired: (id) => _signInRequired(
        members.firstWhere((member) => member.accountId == id).inbox,
      ),
    )..addListener(notifyListeners);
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
  }

  void _startTimers() {
    if (_refreshTimer != null) return;
    _userActed();
    clock.value = _now();
    _refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => unawaited(_refresh(_inboxes.keys)),
    );
    _tickTimer = Timer.periodic(_tickInterval, (_) => _tick());
  }

  Future<void> _firstLoad(List<Session> sessions) async {
    await Future.wait(sessions.map(_applySettings));
    await _refresh(sessions);
  }

  /// Advances the countdowns, and reloads the workday after a resume.
  void _tick() {
    if (_noticeResume()) {
      unawaited(_refresh(_inboxes.keys));
    } else {
      clock.value = _now();
    }
  }

  /// Timers do not run while the machine sleeps, so a [clock] far behind the
  /// wall clock follows a resume: it is advanced and the notifications are
  /// timed again.
  bool _noticeResume() {
    final now = _now();
    if (_tickTimer == null ||
        now.difference(clock.value) <= _tickInterval * 4) {
      return false;
    }
    clock.value = now;
    _rearmed = _notifier.rearm().catchError((Object _) {});
    return true;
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
    _syncMerged();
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

  /// Returns the account whose open inbox is [workday] to sign-in. A late
  /// failure from an inbox already closed leaves its successor alone, and
  /// the merged workday has already reported each account through its
  /// `onSignInRequired`.
  void _signInRequired(Workday workday) {
    if (demo) return;
    for (final MapEntry(key: session, value: inbox) in _inboxes.entries) {
      if (identical(inbox, workday)) return session.signInRequired();
    }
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
      scale: settings.bogenzeitScale.name,
      precision: settings.bogenzeitPrecision.index,
      hidesCivilTime: settings.bogenzeitHidesCivilTime,
    ),
  );

  Future<void> _applySettings(Session session) async {
    final inbox = _inboxes[session];
    if (inbox == null) return;
    final next = _preferences;
    final offlineChanged =
        next.offlineOutsideWorkingHours !=
        inbox.preferences.offlineOutsideWorkingHours;
    await _attempt(inbox, (inbox) => inbox.applyPreferences(next));
    if (offlineChanged && inbox.summary != null) {
      await _attempt(inbox, (inbox) => inbox.reconcileAutomaticPresence());
    }
    if (inbox.showingAllEmails != settings.showAllEmails) {
      await _attempt(
        inbox,
        (inbox) => inbox.setShowingAllEmails(settings.showAllEmails),
      );
    }
  }
}
