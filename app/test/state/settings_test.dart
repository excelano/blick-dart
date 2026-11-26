// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults', () {
    final s = Settings(MemoryKeyValueStore());
    expect(s.customClientId, '');
    expect(s.customTenantId, '');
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
    expect(s.showAllEmails, false);
    expect(s.registration.isPublished, true);
  });

  test('every key round-trips through a new Settings on the same store', () {
    final store = MemoryKeyValueStore();
    Settings(store)
      ..customClientId = 'client'
      ..customTenantId = 'tenant'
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
      ..showAllEmails = true;
    final s = Settings(store);
    expect(s.customClientId, 'client');
    expect(s.customTenantId, 'tenant');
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
    expect(s.showAllEmails, true);
    expect(store.getString('blick.customClientId'), 'client');
    expect(s.registration.clientId, 'client');
    expect(s.registration.tenant, 'tenant');
  });

  test('clearing a coordinate removes it', () {
    final s = Settings(MemoryKeyValueStore())..bogenzeitLatitude = 1;
    s.bogenzeitLatitude = null;
    expect(s.bogenzeitLatitude, isNull);
  });
}
