// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:typed_data';

import 'package:timezone/timezone.dart' as tz;

import '../graph/graph_api.dart';
import '../logic/preferred_presence_store.dart';
import '../logic/presence.dart';
import '../logic/recipient_suggest.dart';
import '../logic/wall_clock.dart';
import '../logic/working_hours.dart';
import '../model/chat.dart';
import '../model/email.dart';
import '../model/email_content.dart';
import '../model/mail_folder.dart';
import '../model/meeting.dart';
import '../model/outgoing_attachment.dart';
import '../model/recipient.dart';

/// A believable sample workday held in memory, staged around the time it is
/// created, for running the app without an account. Every call succeeds and
/// mutations change what later reads return. No network.
class DemoGraphApi implements GraphApi {
  DemoGraphApi({
    DateTime Function()? now,
    String domain = 'northwind.example',
    bool second = false,
  }) : _now = now ?? DateTime.now,
       _domain = domain,
       _second = second {
    _meetings = _seedMeetings();
    _messages = _seedMessages();
    _chats = _seedChats();
  }

  final DateTime Function() _now;
  final String _domain;
  final bool _second;
  late final List<Meeting> _meetings;
  late final List<_DemoMessage> _messages;
  late final List<_DemoChat> _chats;
  var _presence = Presence.available;
  var _statusMessage = 'Heads-down until noon';
  var _outOfOffice = false;
  var _nextId = 1;
  var _userLoaded = false;

  static const _me = 'Alex Morgan';

  String _newId(String prefix) => 'demo-$prefix-${_nextId++}';

  DateTime _fromNow(int minutes) => _now().add(Duration(minutes: minutes));

  DateTime _ago(int minutes) => _now().subtract(Duration(minutes: minutes));

  DateTime _onDay(int offset, int hour) {
    final today = startOfDay(_now());
    return wallClockAt(
      today,
      today.year,
      today.month,
      today.day + offset,
      hour,
    );
  }

  // Identity

  @override
  Future<void> fetchUserId() async => _userLoaded = true;

  @override
  void clearUser() => _userLoaded = false;

  @override
  String get currentUserId => _userLoaded ? 'demo-user' : '';

  @override
  String get currentUserMail => _userLoaded ? 'alex.morgan@$_domain' : '';

  @override
  String get currentTenantId => _userLoaded ? 'demo-tenant' : '';

  @override
  String get userMailDomain => _userLoaded ? _domain : '';

  // Calendar

  @override
  Future<({Meeting? next, List<Meeting> laterToday})> todaysMeetings() async {
    final now = _now();
    final tomorrow = _onDay(1, 0);
    final today = _sortedMeetings()
        .where(
          (m) =>
              m.end.isAfter(now) &&
              m.start.isBefore(tomorrow) &&
              m.responseStatus != MeetingResponse.declined,
        )
        .toList();
    return (next: today.firstOrNull, laterToday: today.skip(1).toList());
  }

  @override
  Future<List<Meeting>> eventsInRange(DateTime start, DateTime end) async =>
      _sortedMeetings()
          .where((m) => m.start.isBefore(end) && m.end.isAfter(start))
          .toList();

  @override
  Future<void> deleteEvent(String id) async =>
      _meetings.removeWhere((m) => m.id == id);

  @override
  Future<WorkingHours?> workingHours() async => WorkingHours(
    weekdays: const {2, 3, 4, 5, 6},
    startMinute: 9 * 60,
    endMinute: 17 * 60,
    timeZone: tz.local,
  );

  @override
  Future<String> createMeeting({
    required String subject,
    required String notes,
    required DateTime start,
    required DateTime end,
    required List<String> attendees,
    required bool teams,
  }) async {
    final id = _newId('mtg');
    _meetings.add(
      Meeting(
        id: id,
        subject: subject,
        organizer: _me,
        organizerEmail: 'alex.morgan@$_domain',
        start: start,
        end: end,
        joinUrl: teams ? 'https://teams.microsoft.com/l/meetup-join/$id' : null,
        responseStatus: MeetingResponse.organizer,
        hasConflict: false,
      ),
    );
    return id;
  }

  /// The user's slots follow the demo calendar; everyone else is busy for
  /// the first hour of every third one.
  @override
  Future<List<ScheduleInformation>> schedules(
    List<String> addresses, {
    required DateTime start,
    required DateTime end,
    required int interval,
  }) async {
    final slot = Duration(minutes: interval);
    final count = end.difference(start).inMinutes ~/ interval;
    return [
      for (final (index, address) in addresses.indexed)
        ScheduleInformation(
          scheduleId: address,
          availabilityView: [
            for (var i = 0; i < count; i++)
              address.toLowerCase() == currentUserMail.toLowerCase()
                  ? _myAvailability(start.add(slot * i), slot)
                  : ((i + index) % 6 < 2 ? '2' : '0'),
          ].join(),
        ),
    ];
  }

  String _myAvailability(DateTime slotStart, Duration slot) {
    final slotEnd = slotStart.add(slot);
    final busy = _meetings.any(
      (m) =>
          m.responseStatus != MeetingResponse.declined &&
          m.start.isBefore(slotEnd) &&
          m.end.isAfter(slotStart),
    );
    return busy ? '2' : '0';
  }

  @override
  Future<void> respondToMeeting(String id, MeetingResponse response) async {
    final index = _meetings.indexWhere((m) => m.id == id);
    if (index >= 0) {
      _meetings[index] = _meetings[index].copyWith(responseStatus: response);
    }
  }

  @override
  Future<String?> fetchInviteICalUId(String messageId) async => null;

  List<Meeting> _sortedMeetings() =>
      [..._meetings]..sort((a, b) => a.start.compareTo(b.start));

  // Mail

  @override
  Future<({List<Email> emails, int totalCount})> unreadEmails({
    int top = 20,
  }) async {
    final unread = _inbox().where((e) => !e.isRead).toList();
    return (emails: unread.take(top).toList(), totalCount: unread.length);
  }

  @override
  Future<List<Email>> searchEmails(String query, {int top = 25}) async {
    final needle = query.toLowerCase();
    return _newestFirst(_messages)
        .map((m) => m.email)
        .where(
          (e) =>
              e.subject.toLowerCase().contains(needle) ||
              e.from.toLowerCase().contains(needle) ||
              e.preview.toLowerCase().contains(needle),
        )
        .take(top)
        .toList();
  }

  @override
  Future<List<Email>> recentInbox({DateTime? before, int top = 50}) async =>
      _inbox()
          .where((e) => before == null || e.received.isBefore(before))
          .take(top)
          .toList();

  @override
  Future<String> moveMessage(String id, String toFolder) async {
    final message = _message(id);
    if (message == null) throw StateError('No demo message $id');
    final movedId = _newId('mail');
    message
      ..email = message.email.copyWith(id: movedId)
      ..folder = toFolder;
    return movedId;
  }

  @override
  Future<List<MailFolder>> fetchMailFolders() async => const [
    MailFolder(id: WellKnownFolder.inbox, displayName: 'Inbox', depth: 0),
    MailFolder(id: WellKnownFolder.archive, displayName: 'Archive', depth: 0),
    MailFolder(id: 'demo-folder-projects', displayName: 'Projects', depth: 0),
    MailFolder(id: 'demo-folder-vendors', displayName: 'Vendors', depth: 1),
    MailFolder(
      id: WellKnownFolder.deletedItems,
      displayName: 'Deleted Items',
      depth: 0,
    ),
  ];

  @override
  Future<void> markEmailRead(String id) async => _update(id, isRead: true);

  @override
  Future<void> markEmailUnread(String id) async => _update(id, isRead: false);

  @override
  Future<void> flagEmail(String id) async => _update(id, isFlagged: true);

  @override
  Future<void> unflagEmail(String id) async => _update(id, isFlagged: false);

  @override
  Future<List<String>> idsOfReadEmailsReceivedToday() async {
    final today = startOfDay(_now());
    return [
      for (final email in _inbox())
        if (email.isRead && !email.received.isBefore(today)) email.id,
    ];
  }

  @override
  Future<List<String>> idsOfReadFlaggedEmails() async => [
    for (final email in _inbox())
      if (email.isRead && email.isFlagged) email.id,
  ];

  @override
  Future<Set<String>> batchMarkRead(List<String> ids) async {
    for (final id in ids) {
      _update(id, isRead: true);
    }
    return {};
  }

  @override
  Future<Set<String>> batchMarkUnread(List<String> ids) async {
    for (final id in ids) {
      _update(id, isRead: false);
    }
    return {};
  }

  @override
  Future<Set<String>> batchSetFlagged(
    List<String> ids, {
    required bool flagged,
  }) async {
    for (final id in ids) {
      _update(id, isFlagged: flagged);
    }
    return {};
  }

  @override
  Future<EmailContent> fetchEmailContent(String id) async =>
      EmailContent(plainText: _message(id)?.body ?? _defaultBody);

  @override
  Future<Uint8List> downloadAttachment(
    String messageId,
    String attachmentId,
  ) async => Uint8List.fromList(utf8.encode('This is a demo attachment.'));

  @override
  Future<void> replyAllToEmail(
    String id,
    String comment, {
    List<OutgoingAttachment> attachments = const [],
  }) async => _update(id, isRead: true);

  @override
  Future<void> sendMail({
    required String subject,
    required String body,
    required List<String> to,
    required List<String> cc,
    required List<String> bcc,
    List<OutgoingAttachment> attachments = const [],
  }) async {}

  @override
  Future<void> forwardEmail(
    String id,
    String comment,
    List<String> to, {
    List<OutgoingAttachment> attachments = const [],
  }) async {}

  List<Email> _inbox() => [
    for (final message in _newestFirst(_messages))
      if (message.folder == WellKnownFolder.inbox) message.email,
  ];

  _DemoMessage? _message(String id) =>
      _messages.where((m) => m.email.id == id).firstOrNull;

  void _update(String id, {bool? isRead, bool? isFlagged}) {
    final message = _message(id);
    if (message == null) return;
    message.email = message.email.copyWith(
      isRead: isRead,
      isFlagged: isFlagged,
    );
  }

  static List<_DemoMessage> _newestFirst(List<_DemoMessage> messages) =>
      [...messages]
        ..sort((a, b) => b.email.received.compareTo(a.email.received));

  // Chat

  @override
  Future<void> sendChatMessage(String chatId, String content) async {
    final chat = _chat(chatId);
    if (chat == null) return;
    chat.thread.add(
      ChatThreadMessage(
        id: _newId('chatmsg'),
        from: _me,
        isFromMe: true,
        body: content,
        sent: _now(),
        hasImage: false,
        hasFile: false,
      ),
    );
    chat.isRead = true;
  }

  @override
  Future<String> createChat(List<String> memberIdentities) async {
    final chatId = _newId('chat');
    final others = memberIdentities.where((m) => m != currentUserId).toList();
    _chats.add(
      _DemoChat(
        chatId: chatId,
        topic: '',
        otherParticipants: others.skip(1).toList(),
        isRead: true,
        thread: [],
        fallbackFrom: others.firstOrNull ?? _me,
        createdAt: _now(),
      ),
    );
    return chatId;
  }

  @override
  Future<void> markChatRead(String chatId) async =>
      _chat(chatId)?.isRead = true;

  @override
  Future<void> markChatUnread(String chatId) async =>
      _chat(chatId)?.isRead = false;

  @override
  Future<List<String>> idsOfReadChatsToday() async {
    final today = startOfDay(_now());
    return [
      for (final chat in _chats)
        if (chat.isRead && !chat.lastSent.isBefore(today)) chat.chatId,
    ];
  }

  @override
  Future<List<ChatMessage>> unreadChats() async => [
    for (final chat in _chatsNewestFirst())
      if (!chat.isRead) chat.message,
  ];

  @override
  Future<List<AddressBookEntry>> sentRecipients({int top = 100}) async => [
    for (final message in _newestFirst(_messages).take(top))
      AddressBookEntry(
        name: message.email.from,
        address: message.email.fromAddress,
      ),
  ];

  @override
  Future<List<AddressBookEntry>> chatPartners() async => const [];

  @override
  Future<List<ChatMessage>> recentChats() async => [
    for (final chat in _chatsNewestFirst()) chat.message,
  ];

  @override
  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChatsPage(
    Uri? nextLink,
  ) async => (chats: await recentChats(), nextLink: null);

  @override
  Future<ChatThread> fetchChatThread(String chatId, {int cap = 20}) async {
    final messages = _chat(chatId)?.thread ?? const <ChatThreadMessage>[];
    return ChatThread(
      messages: messages.length > cap
          ? messages.sublist(messages.length - cap)
          : [...messages],
      hasMore: messages.length > cap,
    );
  }

  _DemoChat? _chat(String chatId) =>
      _chats.where((c) => c.chatId == chatId).firstOrNull;

  List<_DemoChat> _chatsNewestFirst() =>
      [..._chats]..sort((a, b) => b.lastSent.compareTo(a.lastSent));

  // Presence and out of office

  @override
  Future<({Presence presence, String statusMessage})> fetchPresence() async =>
      (presence: _presence, statusMessage: _statusMessage);

  @override
  Future<void> setUserPreferredPresence(Presence presence) async =>
      _presence = presence;

  @override
  Future<void> clearUserPreferredPresence() async =>
      _presence = Presence.available;

  @override
  Future<void> setSessionPresence(Presence presence) async {}

  @override
  Future<void> clearSessionPresence() async {}

  @override
  Future<void> setStatusMessage(String content) async =>
      _statusMessage = content;

  @override
  Future<PresenceApplyResult> applyPreferredPresence(
    Presence presence, {
    required PreferredPresenceStore store,
  }) async {
    if (presence == Presence.unknown) {
      _presence = Presence.available;
      await store.clear();
    } else {
      _presence = presence;
      await store.pin(presence, now: _now());
    }
    return PresenceApplyResult(
      effective: _presence,
      statusMessage: _statusMessage,
      honored: true,
    );
  }

  @override
  Future<void> refreshPresenceSession({
    required PreferredPresenceStore store,
  }) async {}

  @override
  Future<bool> fetchOutOfOfficeEnabled() async => _outOfOffice;

  @override
  Future<void> enableAutomaticReplies(String defaultMessage) async =>
      _outOfOffice = true;

  @override
  Future<void> disableAutomaticReplies() async => _outOfOffice = false;

  // The sample day

  Meeting _meeting(
    String id,
    String subject,
    String organizer,
    DateTime start,
    DateTime end, {
    MeetingResponse response = MeetingResponse.accepted,
    bool teams = true,
  }) => Meeting(
    id: id,
    subject: subject,
    organizer: organizer,
    organizerEmail: _address(organizer),
    start: start,
    end: end,
    joinUrl: teams ? 'https://teams.microsoft.com/l/meetup-join/$id' : null,
    responseStatus: response,
    hasConflict: false,
  );

  String _address(String name) =>
      '${name.toLowerCase().replaceAll(' ', '.')}@$_domain';

  List<Meeting> _seedMeetings() =>
      _second ? _secondMeetings() : _firstMeetings();

  List<Meeting> _secondMeetings() => [
    _meeting(
      'demo-mtg-21',
      'Store Layout Planning',
      'Hannah Brooks',
      _fromNow(40),
      _fromNow(70),
    ),
    _meeting(
      'demo-mtg-22',
      'Supplier Onboarding Call',
      'Luis Ortega',
      _fromNow(240),
      _fromNow(270),
      response: MeetingResponse.tentativelyAccepted,
    ),
  ];

  List<Meeting> _firstMeetings() => [
    _meeting(
      'demo-mtg-1',
      'Portfolio Review — Steering Committee',
      'Elena Fischer',
      _fromNow(25),
      _fromNow(55),
    ),
    _meeting(
      'demo-mtg-2',
      '1:1 with Marcus Reid',
      'Marcus Reid',
      _fromNow(180),
      _fromNow(210),
    ),
    _meeting(
      'demo-mtg-8',
      'Licensing Model Check-in',
      'Daniel Okafor',
      _fromNow(195),
      _fromNow(225),
      response: MeetingResponse.notResponded,
    ),
    _meeting(
      'demo-mtg-3',
      'Vendor Risk Assessment Walkthrough',
      'Priya Nair',
      _fromNow(300),
      _fromNow(345),
      response: MeetingResponse.tentativelyAccepted,
    ),
    _meeting(
      'demo-mtg-4',
      'Application Rationalization Workshop',
      'Elena Fischer',
      _onDay(1, 9),
      _onDay(1, 11),
      teams: false,
    ),
    _meeting(
      'demo-mtg-5',
      'Quarterly Governance Board',
      'Tomas Lindqvist',
      _onDay(1, 14),
      _onDay(1, 15),
      response: MeetingResponse.notResponded,
    ),
    _meeting(
      'demo-mtg-6',
      'Integration Design Review',
      'Priya Nair',
      _onDay(3, 10),
      _onDay(3, 11),
    ),
    _meeting(
      'demo-mtg-7',
      'Roadmap Sync — Platform Team',
      'Marcus Reid',
      _onDay(4, 13),
      _onDay(4, 14),
    ),
    _meeting(
      'demo-mtg-9',
      'Architecture Office Hours',
      'Sofia Delgado',
      _onDay(6, 11),
      _onDay(6, 12),
    ),
  ];

  _DemoMessage _mail(
    String id,
    String from,
    String subject,
    String preview,
    int minutesAgo, {
    String? address,
    bool isFlagged = false,
    bool isRead = false,
    String classification = 'focused',
    bool isMailingList = false,
    String? meetingMessageType,
    Meeting? meeting,
    String? body,
  }) => _DemoMessage(
    Email(
      id: id,
      subject: subject,
      from: from,
      fromAddress: address ?? _address(from),
      preview: preview,
      received: _ago(minutesAgo),
      isRead: isRead,
      isFlagged: isFlagged,
      inferenceClassification: classification,
      meetingMessageType: meetingMessageType,
      meetingStart: meeting?.start,
      meetingEnd: meeting?.end,
      isMailingList: isMailingList,
      toRecipients: [Recipient(name: _me, address: 'alex.morgan@$_domain')],
      ccRecipients: [
        if (id == 'demo-mail-2')
          Recipient(name: 'Sofia Delgado', address: _address('Sofia Delgado')),
      ],
    ),
    body: body,
  );

  List<_DemoMessage> _seedMessages() =>
      _second ? _secondMessages() : _firstMessages();

  List<_DemoMessage> _secondMessages() => [
    _mail(
      'demo-mail-21',
      'Hannah Brooks',
      'Spring catalogue proofs',
      'The printer sent proofs for pages 12 to 40. Colour on the garden '
          'range looks off to me.',
      18,
    ),
    _mail(
      'demo-mail-22',
      'Luis Ortega',
      'Pallet shipment delayed to Friday',
      'The carrier missed the dock slot. I have asked for a revised '
          'delivery window.',
      75,
      isFlagged: true,
    ),
    _mail(
      'demo-mail-23',
      'Mei Tanaka',
      'Weekend rota swap',
      'Could you cover my Saturday shift? Happy to take your Sunday in '
          'return.',
      190,
    ),
  ];

  List<_DemoMessage> _firstMessages() {
    final governanceBoard = _meetings.firstWhere((m) => m.id == 'demo-mtg-5');
    return [
      _mail(
        'demo-mail-1',
        'Marcus Reid',
        'Re: FY26 budget scenarios',
        'I pushed the revised model to the shared drive — can you '
            'sanity-check the licensing line before Thursday?',
        14,
        isFlagged: true,
        body:
            'Hi,\n\nI pushed the revised FY26 model to the shared drive — the '
            "licensing line is the one I'd like a second pair of eyes on "
            "before Thursday's steering committee. I split the per-seat and "
            'enterprise tiers out so we can see where the CloudScale renewal '
            'actually lands.\n\nNo rush today, but it would be good to lock '
            'the number before Elena finalizes the deck.\n\nThanks,\nMarcus',
      ),
      _mail(
        'demo-mail-11',
        'Tomas Lindqvist',
        'Quarterly Governance Board',
        'Agenda: portfolio health, the retention policy attestation, and '
            'next quarter’s review calendar.',
        30,
        meetingMessageType: 'meetingRequest',
        meeting: governanceBoard,
      ),
      _mail(
        'demo-mail-2',
        'Elena Fischer',
        'Steering committee deck (v3)',
        'Latest slides attached. I tightened the roadmap section per your '
            'notes from Friday.',
        52,
        body:
            'Latest slides attached. I tightened the roadmap section per your '
            'notes from Friday and moved the risk register to an appendix so '
            'the main flow stays on outcomes.\n\nLet me know if the framing '
            'on slide 6 works for you.\n\nElena',
      ),
      _mail(
        'demo-mail-3',
        'Priya Nair',
        'Vendor risk: SOC 2 gaps',
        'Two findings need a response owner before we can sign off. Details '
            'and my suggested owners inside.',
        96,
        body:
            'Two findings from the SOC 2 review need a response owner before '
            'we can sign off:\n\n1. Access recertification cadence — '
            'currently annual, the control calls for quarterly.\n2. Vendor '
            'offboarding evidence — we have the process, not the artifacts.'
            '\n\nMy suggested owners are inside. Happy to walk through it at '
            'the vendor risk session.\n\nPriya',
      ),
      _mail(
        'demo-mail-12',
        'Northwind Engineering Digest',
        'This week: platform migration notes and the new on-call rota',
        'Five stories from across engineering, plus the dates for the next '
            'architecture forum.',
        120,
        address: 'digest@lists.$_domain',
        classification: 'other',
        isMailingList: true,
      ),
      _mail(
        'demo-mail-4',
        'IT Governance',
        'Action required: data retention policy sign-off',
        'Your review is the last one outstanding for the Q3 attestation. The '
            'window closes Friday.',
        140,
        address: 'governance@$_domain',
      ),
      _mail(
        'demo-mail-5',
        'Sofia Delgado',
        'Notes from the architecture review',
        'Summary and decisions from this morning, plus the three open '
            'questions we still owe the team.',
        205,
      ),
      _mail(
        'demo-mail-13',
        'CloudScale Account Team',
        'Your renewal options for next year',
        'Three plans side by side, with the multi-year discount we discussed '
            'on the call.',
        260,
        address: 'accounts@cloudscale.example',
        classification: 'other',
      ),
      _mail(
        'demo-mail-6',
        'Daniel Okafor',
        'Contract renewal — CloudScale',
        "They came back with a 9% increase. I think we have room to push "
            "back; here's what comparable teams pay.",
        320,
      ),
      _mail(
        'demo-mail-7',
        'Calendar',
        'Accepted: Architecture review',
        'Sofia Delgado has accepted your invitation.',
        400,
        address: 'calendar@$_domain',
        isRead: true,
        meetingMessageType: 'meetingAccepted',
      ),
      _mail(
        'demo-mail-8',
        'Elena Fischer',
        'Thanks for the quick turnaround',
        "That's exactly what I needed — appreciate it.",
        520,
        isRead: true,
      ),
      _mail(
        'demo-mail-9',
        'CloudScale Billing',
        'Your July invoice is ready',
        'Invoice #4471 is available in your account portal.',
        900,
        address: 'billing@cloudscale.example',
        isRead: true,
        classification: 'other',
      ),
      _mail(
        'demo-mail-10',
        'Priya Nair',
        'Notes from the vendor call',
        "Recap and next steps from this morning's call with the CloudScale "
            'team.',
        1500,
        isRead: true,
        isFlagged: true,
      ),
    ];
  }

  ChatThreadMessage _line(String from, String body, int minutesAgo) =>
      ChatThreadMessage(
        id: _newId('chatmsg'),
        from: from,
        isFromMe: from == _me,
        body: body,
        sent: _ago(minutesAgo),
        hasImage: false,
        hasFile: false,
      );

  List<_DemoChat> _seedChats() => _second ? _secondChats() : _firstChats();

  List<_DemoChat> _secondChats() => [
    _DemoChat(
      chatId: 'demo-chat-21',
      topic: '',
      otherParticipants: const [],
      thread: [
        _line('Hannah Brooks', 'Can you look at the proofs before lunch?', 12),
      ],
    ),
  ];

  List<_DemoChat> _firstChats() => [
    _DemoChat(
      chatId: 'demo-chat-1',
      topic: '',
      otherParticipants: const [],
      thread: [
        _line(_me, 'Budget model is on the drive.', 20),
        _line('Marcus Reid', 'Did the budget numbers land ok?', 6),
      ],
    ),
    _DemoChat(
      chatId: 'demo-chat-2',
      topic: 'Vendor Risk',
      otherParticipants: const ['Sofia Delgado'],
      thread: [
        _line('Priya Nair', 'Who owns the offboarding evidence?', 70),
        _line('Sofia Delgado', 'I can pull it from the ticket history.', 62),
        _line(_me, 'Sofia takes it; I will review on Thursday.', 45),
        _line('Priya Nair', 'Thanks — that unblocks the sign-off.', 38),
      ],
    ),
    _DemoChat(
      chatId: 'demo-chat-3',
      topic: '',
      otherParticipants: const [],
      thread: [_line('Elena Fischer', 'Sending the deck in five.', 72)],
    ),
    _DemoChat(
      chatId: 'demo-chat-4',
      topic: 'Platform Team',
      otherParticipants: const ['Marcus Reid', 'Priya Nair'],
      thread: [
        _line('Marcus Reid', 'Roadmap draft is in the channel files.', 150),
        _line('Sofia Delgado', 'Can we move the sync to Thursday?', 110),
      ],
    ),
    _DemoChat(
      chatId: 'demo-chat-5',
      topic: '',
      otherParticipants: const [],
      isRead: true,
      thread: [
        _line('Daniel Okafor', 'Got the comparables, sending over.', 240),
        _line(_me, 'Perfect, thanks.', 235),
      ],
    ),
  ];
}

class _DemoMessage {
  _DemoMessage(this.email, {this.body});

  Email email;
  String folder = WellKnownFolder.inbox;
  final String? body;
}

class _DemoChat {
  _DemoChat({
    required this.chatId,
    required this.topic,
    required this.otherParticipants,
    required this.thread,
    this.isRead = false,
    this.fallbackFrom = '',
    DateTime? createdAt,
  }) : _createdAt = createdAt;

  final String chatId;
  final String topic;
  final List<String> otherParticipants;
  final List<ChatThreadMessage> thread;
  bool isRead;
  final String fallbackFrom;
  final DateTime? _createdAt;

  DateTime get lastSent => thread.lastOrNull?.sent ?? _createdAt!;

  ChatMessage get message => ChatMessage(
    id: 'demo-row-$chatId',
    chatId: chatId,
    topic: topic,
    from: thread.lastOrNull?.from ?? fallbackFrom,
    preview: thread.lastOrNull?.body ?? '',
    sent: lastSent,
    otherParticipants: otherParticipants,
    webUrl: 'https://teams.microsoft.com/l/chat/$chatId',
    isRead: isRead,
  );
}

const _defaultBody =
    "Thanks for the note — I'll take a look and get back to you shortly.";
