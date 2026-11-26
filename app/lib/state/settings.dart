// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/foundation.dart';

enum NudgeScope { off, starred, everyone }

class Settings extends ChangeNotifier {
  Settings(this._store);

  final KeyValueStore _store;

  String get customClientId => _string('customClientId', '');
  set customClientId(String value) => _set('customClientId', value);

  String get customTenantId => _string('customTenantId', '');
  set customTenantId(String value) => _set('customTenantId', value);

  bool get meetingReminders => _bool('meetingReminders', false);
  set meetingReminders(bool value) => _set('meetingReminders', value);

  NudgeScope get newEmailNudge => _nudge('newEmailNudge');
  set newEmailNudge(NudgeScope value) => _set('newEmailNudge', value.name);

  NudgeScope get newChatNudge => _nudge('newChatNudge');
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

  bool get showAllEmails => _bool('showAllEmails', false);
  set showAllEmails(bool value) => _set('showAllEmails', value);

  Registration get registration =>
      Registration.custom(clientId: customClientId, tenant: customTenantId);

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

  NudgeScope _nudge(String name) => NudgeScope.values.firstWhere(
    (scope) => scope.name == _store.getString(_key(name)),
    orElse: () => NudgeScope.starred,
  );

  void _set(String name, Object? value) {
    unawaited(
      value == null
          ? _store.remove(_key(name))
          : _store.setString(_key(name), '$value'),
    );
    notifyListeners();
  }
}
