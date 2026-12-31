// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

class Settings extends ChangeNotifier {
  Settings(this._store);

  final KeyValueStore _store;

  bool get meetingReminders => _bool('meetingReminders', false);
  set meetingReminders(bool value) => _set('meetingReminders', value);

  NudgeScope get newEmailNudge =>
      _choice('newEmailNudge', NudgeScope.values, NudgeScope.starred);
  set newEmailNudge(NudgeScope value) => _set('newEmailNudge', value.name);

  NudgeScope get newChatNudge =>
      _choice('newChatNudge', NudgeScope.values, NudgeScope.starred);
  set newChatNudge(NudgeScope value) => _set('newChatNudge', value.name);

  bool get morningBrief => _bool('morningBrief', false);
  set morningBrief(bool value) => _set('morningBrief', value);

  /// Minutes after midnight.
  int get morningBriefTime =>
      int.tryParse(_string('morningBriefTime', '')) ?? 450;
  set morningBriefTime(int value) => _set('morningBriefTime', value);

  bool get morningBriefWeekdaysOnly => _bool('morningBriefWeekdaysOnly', true);
  set morningBriefWeekdaysOnly(bool value) =>
      _set('morningBriefWeekdaysOnly', value);

  bool get wantsNotifications =>
      meetingReminders ||
      morningBrief ||
      newEmailNudge != NudgeScope.off ||
      newChatNudge != NudgeScope.off;

  bool get combinedInbox => _bool('combinedInbox', false);
  set combinedInbox(bool value) => _set('combinedInbox', value);

  bool get offlineOutsideWorkingHours =>
      _bool('offlineOutsideWorkingHours', false);
  set offlineOutsideWorkingHours(bool value) =>
      _set('offlineOutsideWorkingHours', value);

  bool get useBogenzeit => _bool('useBogenzeit', false);
  set useBogenzeit(bool value) => _set('useBogenzeit', value);

  double? get bogenzeitLatitude => _double('bogenzeitLatitude');
  set bogenzeitLatitude(double? value) => _set('bogenzeitLatitude', value);

  double? get bogenzeitLongitude => _double('bogenzeitLongitude');
  set bogenzeitLongitude(double? value) => _set('bogenzeitLongitude', value);

  Scale get bogenzeitScale =>
      _choice('bogenzeitScale', Scale.values, Scale.standard);
  set bogenzeitScale(Scale value) => _set('bogenzeitScale', value.name);

  Precision get bogenzeitPrecision =>
      _choice('bogenzeitPrecision', Precision.values, Precision.standard);
  set bogenzeitPrecision(Precision value) =>
      _set('bogenzeitPrecision', value.name);

  bool get bogenzeitHidesCivilTime => _bool('bogenzeitHidesCivilTime', false);
  set bogenzeitHidesCivilTime(bool value) =>
      _set('bogenzeitHidesCivilTime', value);

  bool get showAllEmails => _bool('showAllEmails', false);
  set showAllEmails(bool value) => _set('showAllEmails', value);

  /// The account the last new message or meeting went from.
  String? get lastSenderAccount => _store.getString(_key('lastSenderAccount'));
  set lastSenderAccount(String? value) => _set('lastSenderAccount', value);

  String _key(String name) => 'blick.$name';

  String _string(String name, String fallback) =>
      _store.getString(_key(name)) ?? fallback;

  bool _bool(String name, bool fallback) =>
      switch (_store.getString(_key(name))) {
        'true' => true,
        'false' => false,
        _ => fallback,
      };

  double? _double(String name) => double.tryParse(_string(name, ''));

  T _choice<T extends Enum>(String name, List<T> values, T fallback) =>
      values.asNameMap()[_store.getString(_key(name))] ?? fallback;

  void _set(String name, Object? value) {
    unawaited(
      value == null
          ? _store.remove(_key(name))
          : _store.setString(_key(name), '$value'),
    );
    notifyListeners();
  }
}
