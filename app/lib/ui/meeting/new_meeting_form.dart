// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import '../compose/composer.dart' show SenderAccount;
import '../summary/summary_theme.dart';
import 'availability_list.dart';

const _lookAheadDays = 14;
const _workdayStartHour = 8;
const _workdayEndHour = 18;
const _availabilityDebounce = Duration(milliseconds: 500);
const _defaultLength = Duration(minutes: 30);

/// A meeting to create, from the account [sender]. It always carries a
/// Teams link.
class NewMeetingRequest {
  const NewMeetingRequest({
    required this.subject,
    required this.notes,
    required this.start,
    required this.end,
    required this.attendees,
    this.sender,
  });

  final String subject;
  final String notes;
  final DateTime start;
  final DateTime end;
  final List<String> attendees;
  final String? sender;
}

/// The first half-hour boundary at or after [time].
DateTime nextHalfHour(DateTime instant) {
  final time = wallClockOf(instant);
  final floor = DateTime(
    time.year,
    time.month,
    time.day,
    time.hour,
    time.minute < 30 ? 0 : 30,
  );
  return floor.isAtSameMomentAs(instant) ? floor : floor.add(_defaultLength);
}

class NewMeetingForm extends StatefulWidget {
  const NewMeetingForm({
    super.key,
    required this.now,
    required this.currentUserMail,
    required this.suggestions,
    required this.loadAvailability,
    required this.onCreate,
    required this.onClose,
    this.senders,
    this.initialSender,
    this.onSenderChanged,
  });

  final DateTime now;
  final String currentUserMail;
  final List<AddressBookEntry> suggestions;

  /// Free/busy for the user and the attendees over the look-ahead window,
  /// keyed by lowercased address. The form reads the chosen time from it.
  final Future<Map<String, FreeBusy>> Function(
    List<String> attendees,
    DateTime start,
    DateTime end,
  )
  loadAvailability;
  final Future<void> Function(NewMeetingRequest request) onCreate;
  final VoidCallback onClose;

  /// The accounts the meeting can go from; with two or more the form offers
  /// a choice, starting at [initialSender].
  final List<SenderAccount>? senders;
  final String? initialSender;

  /// Called on a new choice before the form reloads free/busy, so that
  /// [loadAvailability] answers for the new sender.
  final ValueChanged<String>? onSenderChanged;

  @override
  State<NewMeetingForm> createState() => _NewMeetingFormState();
}

class _NewMeetingFormState extends State<NewMeetingForm> {
  final _subject = TextEditingController();
  final _attendees = TextEditingController();
  final _notes = TextEditingController();
  final _attendeesFocus = FocusNode();

  late final _now = wallClockOf(widget.now);
  late DateTime _start = nextHalfHour(_now);
  late DateTime _end = _start.add(_defaultLength);
  late String? _sender = widget.initialSender;
  Map<String, FreeBusy> _schedules = {};
  List<String> _loadedFor = [];
  Timer? _availabilityTimer;
  int _availabilityGeneration = 0;
  bool _loadingSchedules = false;
  bool _schedulesFailed = false;
  bool _noOpening = false;
  bool _sending = false;
  bool _sendFailed = false;

  @override
  void initState() {
    super.initState();
    _subject.addListener(() => setState(() {}));
    _attendees.addListener(_attendeesChanged);
  }

  @override
  void dispose() {
    _availabilityTimer?.cancel();
    _subject.dispose();
    _attendees.dispose();
    _notes.dispose();
    _attendeesFocus.dispose();
    super.dispose();
  }

  ({List<String> valid, List<String> invalid}) get _parsed =>
      EmailAddressValidation.parseList(_attendees.text);

  bool get _offersSender => (widget.senders?.length ?? 0) > 1;

  bool get _canSend =>
      !_sending &&
      _subject.text.trim().isNotEmpty &&
      _parsed.invalid.isEmpty &&
      _end.isAfter(_start) &&
      _end.isAfter(widget.now);

  void _attendeesChanged() {
    setState(() {});
    final attendees = _parsed.valid;
    if (_sameAddresses(attendees, _loadedFor)) return;
    _loadedFor = attendees;
    _availabilityTimer?.cancel();
    final generation = ++_availabilityGeneration;
    if (attendees.isEmpty) {
      setState(() {
        _schedules = {};
        _loadingSchedules = false;
        _schedulesFailed = false;
      });
      return;
    }
    _availabilityTimer = Timer(
      _availabilityDebounce,
      () => _loadAvailability(attendees, generation),
    );
  }

  void _chooseSender(String? id) {
    if (id == null || id == _sender) return;
    setState(() {
      _sender = id;
      _schedules = {};
    });
    widget.onSenderChanged?.call(id);
    final attendees = _parsed.valid;
    if (attendees.isEmpty) return;
    _availabilityTimer?.cancel();
    unawaited(_loadAvailability(attendees, ++_availabilityGeneration));
  }

  bool _sameAddresses(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (final x in a) x.toLowerCase()].join(',') ==
          [for (final x in b) x.toLowerCase()].join(',');

  Future<void> _loadAvailability(List<String> attendees, int generation) async {
    final windowStart = DateTime(_now.year, _now.month, _now.day);
    final windowEnd = DateTime(
      windowStart.year,
      windowStart.month,
      windowStart.day + _lookAheadDays + 1,
    );
    setState(() {
      _loadingSchedules = true;
      _schedulesFailed = false;
    });
    try {
      final found = await widget.loadAvailability(
        attendees,
        windowStart,
        windowEnd,
      );
      if (!mounted || generation != _availabilityGeneration) return;
      setState(() {
        _schedules = found;
        _loadingSchedules = false;
      });
    } on Object {
      if (!mounted || generation != _availabilityGeneration) return;
      setState(() {
        _schedulesFailed = true;
        _loadingSchedules = false;
      });
    }
  }

  void _moveStart(DateTime start) => setState(() {
    final length = _end.difference(_start);
    _start = start;
    _end = start.add(length);
    _noOpening = false;
  });

  Future<void> _pickDate() async {
    final today = DateTime(_now.year, _now.month, _now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _start.isBefore(today) ? today : _start,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365 * 2)),
    );
    if (picked == null) return;
    _moveStart(
      DateTime(
        picked.year,
        picked.month,
        picked.day,
        _start.hour,
        _start.minute,
      ),
    );
  }

  Future<void> _pickStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (picked == null) return;
    _moveStart(
      DateTime(
        _start.year,
        _start.month,
        _start.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  Future<void> _pickEnd() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_end),
    );
    if (picked == null) return;
    setState(
      () => _end = DateTime(
        _start.year,
        _start.month,
        _start.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  void _findOpening() {
    final length = _end.difference(_start);
    final schedules = _schedules.values.toList();
    final day = DateTime(_now.year, _now.month, _now.day);
    for (var i = 0; i <= _lookAheadDays; i++) {
      final date = DateTime(day.year, day.month, day.day + i);
      if (date.weekday >= DateTime.saturday) continue;
      final open = DateTime(date.year, date.month, date.day, _workdayStartHour);
      final close = DateTime(date.year, date.month, date.day, _workdayEndHour);
      final found = FreeBusy.firstCommonOpening(
        schedules,
        duration: length,
        notBefore: open.isAfter(widget.now) ? open : widget.now,
        notAfter: close,
      );
      if (found != null) {
        _moveStart(found);
        return;
      }
    }
    setState(() => _noOpening = true);
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _sendFailed = false;
    });
    try {
      await widget.onCreate(
        NewMeetingRequest(
          subject: _subject.text.trim(),
          notes: _notes.text,
          start: _start,
          end: _end,
          attendees: _parsed.valid,
          sender: _sender,
        ),
      );
      widget.onClose();
    } on Object {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sendFailed = true;
      });
    }
  }

  List<AddressBookEntry> _suggestions() {
    if (!_attendeesFocus.hasFocus) return const [];
    final token = RecipientSuggest.activeToken(_attendees.text);
    if (token.isEmpty) return const [];
    final chosen = {for (final a in _parsed.valid) a.toLowerCase()};
    return [
      for (final entry in RecipientSuggest.matches(token, widget.suggestions))
        if (!chosen.contains(entry.address.toLowerCase())) entry,
    ];
  }

  void _complete(AddressBookEntry entry) {
    final text = RecipientSuggest.completing(
      _attendees.text,
      address: entry.address,
    );
    _attendees.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _attendeesFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final parsed = _parsed;
    final dateFormat = DateFormat.yMMMEd();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.newMeeting),
        leading: IconButton(
          tooltip: l10n.cancel,
          icon: const Icon(Icons.close),
          onPressed: widget.onClose,
        ),
        actions: [
          if (_sending)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TextButton(
              onPressed: _canSend ? _send : null,
              child: Text(parsed.valid.isEmpty ? l10n.save : l10n.send),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_offersSender) ...[
                DropdownButtonFormField<String>(
                  initialValue: _sender,
                  decoration: InputDecoration(labelText: l10n.fromAccount),
                  items: [
                    for (final sender in widget.senders!)
                      DropdownMenuItem(
                        value: sender.id,
                        child: Text(sender.label),
                      ),
                  ],
                  onChanged: _sending ? null : _chooseSender,
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _subject,
                enabled: !_sending,
                decoration: InputDecoration(labelText: l10n.meetingTitle),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _attendees,
                focusNode: _attendeesFocus,
                enabled: !_sending,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: l10n.attendees,
                  hintText: l10n.addPeopleByEmail,
                ),
              ),
              ListenableBuilder(
                listenable: _attendeesFocus,
                builder: (context, _) => Column(
                  children: [
                    for (final entry in _suggestions())
                      ListTile(
                        dense: true,
                        title: Text(entry.name),
                        subtitle: entry.name == entry.address
                            ? null
                            : Text(entry.address),
                        onTap: () => _complete(entry),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  parsed.invalid.isNotEmpty
                      ? l10n.notAnEmailAddress(parsed.invalid.join(', '))
                      : parsed.valid.isEmpty
                      ? l10n.noAttendeesHint
                      : l10n.attendeesInviteHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: parsed.invalid.isNotEmpty
                        ? Brand.warning
                        : context.mutedColor,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(dateFormat.format(_start)),
                    onPressed: _sending ? null : _pickDate,
                  ),
                  OutlinedButton(
                    onPressed: _sending ? null : _pickStart,
                    child: Text(TimeOfDay.fromDateTime(_start).format(context)),
                  ),
                  Text(l10n.timeRangeTo),
                  OutlinedButton(
                    onPressed: _sending ? null : _pickEnd,
                    child: Text(TimeOfDay.fromDateTime(_end).format(context)),
                  ),
                ],
              ),
              if (!_end.isAfter(_start))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l10n.endBeforeStart,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Brand.warning,
                    ),
                  ),
                ),
              if (parsed.valid.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(l10n.availability, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                AvailabilityList(
                  currentUserMail: widget.currentUserMail,
                  attendees: parsed.valid,
                  schedules: _schedules,
                  start: _start,
                  end: _end,
                  isLoading: _loadingSchedules,
                  failed: _schedulesFailed,
                  noOpening: _noOpening,
                  onFindTime: _findOpening,
                ),
                Text(
                  l10n.availabilityFooter,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.mutedColor,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _notes,
                enabled: !_sending,
                minLines: 4,
                maxLines: 10,
                decoration: InputDecoration(
                  labelText: l10n.notes,
                  alignLabelWithHint: true,
                ),
              ),
              if (_sendFailed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    l10n.meetingCreateFailed,
                    style: const TextStyle(color: Brand.warning),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
