// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults', () {
    final s = Settings(MemoryKeyValueStore());
    expect(s.meetingReminders, false);
    expect(s.newEmailNudge, NudgeScope.starred);
    expect(s.newChatNudge, NudgeScope.starred);
    expect(s.morningBrief, false);
    expect(s.morningBriefTime, 450);
    expect(s.morningBriefWeekdaysOnly, true);
    expect(s.combinedInbox, false);
    expect(s.offlineOutsideWorkingHours, false);
    expect(s.useBogenzeit, false);
    expect(s.bogenzeitLatitude, isNull);
    expect(s.bogenzeitLongitude, isNull);
    expect(s.bogenzeitScale, Scale.standard);
    expect(s.bogenzeitPrecision, Precision.standard);
    expect(s.bogenzeitHidesCivilTime, false);
    expect(s.showAllEmails, false);
    expect(s.lastSenderAccount, isNull);
  });

  test('every key round-trips through a new Settings on the same store', () {
    final store = MemoryKeyValueStore();
    Settings(store)
      ..meetingReminders = true
      ..newEmailNudge = NudgeScope.everyone
      ..newChatNudge = NudgeScope.off
      ..morningBrief = true
      ..morningBriefTime = 480
      ..morningBriefWeekdaysOnly = false
      ..combinedInbox = true
      ..offlineOutsideWorkingHours = true
      ..useBogenzeit = true
      ..bogenzeitLatitude = 52.5
      ..bogenzeitLongitude = -13.4
      ..bogenzeitScale = Scale.kiloseconds
      ..bogenzeitPrecision = Precision.high
      ..bogenzeitHidesCivilTime = true
      ..showAllEmails = true
      ..lastSenderAccount = 'tailspin.example';
    final s = Settings(store);
    expect(s.meetingReminders, true);
    expect(s.newEmailNudge, NudgeScope.everyone);
    expect(s.newChatNudge, NudgeScope.off);
    expect(s.morningBrief, true);
    expect(s.morningBriefTime, 480);
    expect(s.morningBriefWeekdaysOnly, false);
    expect(s.combinedInbox, true);
    expect(s.offlineOutsideWorkingHours, true);
    expect(s.useBogenzeit, true);
    expect(s.bogenzeitLatitude, 52.5);
    expect(s.bogenzeitLongitude, -13.4);
    expect(s.bogenzeitScale, Scale.kiloseconds);
    expect(s.bogenzeitPrecision, Precision.high);
    expect(s.bogenzeitHidesCivilTime, true);
    expect(s.showAllEmails, true);
    expect(s.lastSenderAccount, 'tailspin.example');
    expect(store.getString('blick.lastSenderAccount'), 'tailspin.example');
  });

  test('clearing a coordinate removes it', () {
    final s = Settings(MemoryKeyValueStore())..bogenzeitLatitude = 1;
    s.bogenzeitLatitude = null;
    expect(s.bogenzeitLatitude, isNull);
  });

  test('notifications are wanted while any of them is on', () {
    Settings quiet() => Settings(MemoryKeyValueStore())
      ..newEmailNudge = NudgeScope.off
      ..newChatNudge = NudgeScope.off;
    expect(quiet().wantsNotifications, isFalse);
    expect((quiet()..meetingReminders = true).wantsNotifications, isTrue);
    expect((quiet()..morningBrief = true).wantsNotifications, isTrue);
    expect(
      (quiet()..newEmailNudge = NudgeScope.starred).wantsNotifications,
      isTrue,
    );
    expect(
      (quiet()..newChatNudge = NudgeScope.everyone).wantsNotifications,
      isTrue,
    );
    expect(Settings(MemoryKeyValueStore()).wantsNotifications, isTrue);
  });
}
