// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

typedef MeetingTimeText = ({String primary, String? secondary});

/// A meeting's time as one or two lines: the Bogenzeit reading with the clock
/// time beneath it, the reading alone when [SolarClock.hidesCivilTime] is set,
/// or the clock time alone without a [clock].
MeetingTimeText meetingTimeText(
  DateTime start,
  DateTime end, {
  required SolarClock? clock,
  bool includePeriod = true,
}) {
  final civil = meetingTimeRange(start, end, includePeriod: includePeriod);
  if (clock == null) return (primary: civil, secondary: null);
  final solar =
      '${_solarPositionText(clock.position(start))} – '
      '${_solarPositionText(clock.position(end))}';
  return (primary: solar, secondary: clock.hidesCivilTime ? null : civil);
}

String _solarPositionText(DisplayedPosition position) {
  final number = position.number;
  final glyph = position.glyph.character;
  if (number == null) return glyph;
  final value = position.unit == null ? number : '$number ${position.unit}';
  return position.side == PositionSide.before
      ? '$value $glyph'
      : '$glyph $value';
}

String countdownText(
  DateTime start, {
  required DateTime now,
  required SolarClock? clock,
}) => meetingCountdown(start, referenceDate: now, clock: clock);

String agoText(
  DateTime date, {
  required DateTime now,
  required SolarClock? clock,
}) => relativeTime(date, now: now, clock: clock);

String spokenMeetingCountdown(
  DateTime start, {
  required DateTime now,
  required SolarClock? clock,
}) => spokenCountdown(start, referenceDate: now, clock: clock);

String meetingWhenText(DateTime start, DateTime end, {required DateTime now}) =>
    formatMeetingTimeRange(start, end, now: now);

String reminderTimeText(DateTime date) =>
    DateFormat.E().add_jm().format(wallClock(date));

String? responseLabel(AppLocalizations l10n, MeetingResponse response) =>
    switch (response) {
      MeetingResponse.accepted => l10n.responseAccepted,
      MeetingResponse.tentativelyAccepted => l10n.responseTentative,
      MeetingResponse.declined => l10n.responseDeclined,
      MeetingResponse.none ||
      MeetingResponse.notResponded ||
      MeetingResponse.organizer => null,
    };

String presenceLabel(AppLocalizations l10n, Presence presence) =>
    switch (presence) {
      Presence.available => l10n.presenceAvailable,
      Presence.busy => l10n.presenceBusy,
      Presence.doNotDisturb => l10n.presenceDoNotDisturb,
      Presence.beRightBack => l10n.presenceBeRightBack,
      Presence.away => l10n.presenceAway,
      Presence.offline => l10n.presenceOffline,
      Presence.unknown => l10n.presenceUnknown,
    };

String reminderPresetTitle(AppLocalizations l10n, ReminderPreset preset) =>
    switch (preset) {
      ReminderPreset.inOneHour => l10n.reminderInOneHour,
      ReminderPreset.thisEvening => l10n.reminderThisEvening,
      ReminderPreset.tomorrowMorning => l10n.reminderTomorrowMorning,
      ReminderPreset.nextWeek => l10n.reminderNextWeek,
    };

String spokenMeetingTime(
  DateTime start,
  DateTime end, {
  required SolarClock? clock,
}) => meetingTimeSpeech(start, end, clock: clock);

/// The instant as wall-clock fields: a UTC value in the local zone, any other
/// value as it is.
DateTime wallClock(DateTime instant) =>
    instant.isUtc ? instant.toLocal() : instant;
