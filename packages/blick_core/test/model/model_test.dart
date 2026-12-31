// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

Email email({
  String id = 'e1',
  String subject = 'Standup',
  String fromAddress = 'ada@contoso.com',
  String? type,
  DateTime? meetingStart,
  DateTime? received,
}) => Email(
  id: id,
  subject: subject,
  from: 'Ada',
  fromAddress: fromAddress,
  preview: '',
  received: received ?? DateTime.utc(2026, 11, 26, 12),
  meetingMessageType: type,
  meetingStart: meetingStart,
);

Meeting meeting({String subject = 'Standup', String? organizerEmail}) =>
    Meeting(
      id: 'ev1',
      subject: subject,
      organizer: 'Ada',
      organizerEmail: organizerEmail,
      start: DateTime.utc(2026, 11, 27, 15),
      end: DateTime.utc(2026, 11, 27, 16),
      responseStatus: MeetingResponse.accepted,
      hasConflict: false,
    );

void main() {
  setUpAll(tz.initializeTimeZones);

  group('Email', () {
    test('copyWith changes only the named fields', () {
      final original = email(type: 'meetingRequest');
      final copy = original.copyWith(id: 'e2', isRead: true, isFlagged: true);
      expect([copy.id, copy.isRead, copy.isFlagged], ['e2', true, true]);
      expect(copy.subject, original.subject);
      expect(copy.meetingMessageType, 'meetingRequest');
    });

    test('meeting notices and invites', () {
      expect(email(type: 'meetingCancelled').isMeetingNotice, isTrue);
      expect(email(type: 'meetingDeclined').isMeetingNotice, isTrue);
      expect(email(type: 'meetingRequest').isMeetingNotice, isFalse);
      expect(email(type: 'meetingRequest').isInvite, isTrue);
      expect(email().isInvite, isFalse);
      expect(email().isMeetingNotice, isFalse);
    });
  });

  group('Recipient', () {
    test('displayName falls back to the address', () {
      expect(const Recipient(name: '', address: 'a@b.c').displayName, 'a@b.c');
      expect(const Recipient(name: 'A', address: 'a@b.c').displayName, 'A');
    });

    test('value equality', () {
      expect(
        const Recipient(name: 'A', address: 'a@b.c'),
        const Recipient(name: 'A', address: 'a@b.c'),
      );
    });
  });

  group('MeetingResponse', () {
    test('fromGraph reads Graph names and defaults to none', () {
      expect(
        MeetingResponse.fromGraph('tentativelyAccepted'),
        MeetingResponse.tentativelyAccepted,
      );
      expect(
        MeetingResponse.fromGraph('notResponded'),
        MeetingResponse.notResponded,
      );
      expect(MeetingResponse.fromGraph(null), MeetingResponse.none);
      expect(MeetingResponse.fromGraph('bogus'), MeetingResponse.none);
    });

    test('canRsvp and displayLabel', () {
      expect(MeetingResponse.organizer.canRsvp, isFalse);
      expect(MeetingResponse.none.canRsvp, isFalse);
      expect(MeetingResponse.notResponded.canRsvp, isTrue);
      expect(MeetingResponse.accepted.displayLabel, 'Accepted');
      expect(MeetingResponse.tentativelyAccepted.displayLabel, 'Tentative');
      expect(MeetingResponse.declined.displayLabel, 'Declined');
      expect(MeetingResponse.notResponded.displayLabel, isNull);
    });
  });

  group('Meeting.matches', () {
    for (final zone in ['America/Chicago', 'Asia/Tokyo']) {
      test('an all-day event matches its invitation by date in $zone', () {
        final location = tz.getLocation(zone);
        final holiday = Meeting(
          id: 'ev1',
          subject: 'Holiday',
          organizer: 'Ada',
          start: tz.TZDateTime(location, 2026, 11, 26),
          end: tz.TZDateTime(location, 2026, 11, 27),
          responseStatus: MeetingResponse.accepted,
          hasConflict: false,
          isAllDay: true,
        );
        Email sent(int day) => email(
          subject: 'Holiday',
          meetingStart: DateTime.utc(2026, 11, day),
        );
        expect(holiday.matches(sent(26)), isTrue);
        expect(holiday.matches(sent(27)), isFalse);
      });
    }

    test(
      'same normalized subject matches, with update and cancel prefixes',
      () {
        final standup = meeting();
        expect(standup.matches(email(subject: 'Standup')), isTrue);
        expect(standup.matches(email(subject: 'Re: STANDUP')), isTrue);
        expect(standup.matches(email(subject: 'Updated: Standup')), isTrue);
        expect(standup.matches(email(subject: 'Cancelled: Standup')), isTrue);
        expect(standup.matches(email(subject: 'Lunch')), isFalse);
      },
    );

    test('organizer fallback needs a meeting message from the organizer', () {
      final standup = meeting(organizerEmail: ' Ada@Contoso.com ');
      final prefixed = email(
        subject: 'Invitation: Standup',
        type: 'meetingRequest',
      );
      expect(standup.matches(prefixed), isTrue);
      expect(standup.matches(email(subject: 'Invitation: Standup')), isFalse);
      expect(
        standup.matches(
          email(
            subject: 'Invitation: Standup',
            type: 'meetingRequest',
            fromAddress: 'eve@contoso.com',
          ),
        ),
        isFalse,
      );
    });

    test('an empty subject never matches', () {
      expect(meeting(subject: '').matches(email(subject: '')), isFalse);
    });

    test('an email start must be within a minute of the meeting start', () {
      final standup = meeting();
      expect(
        standup.matches(
          email(meetingStart: DateTime.utc(2026, 11, 27, 15, 0, 30)),
        ),
        isTrue,
      );
      expect(
        standup.matches(email(meetingStart: DateTime.utc(2026, 11, 27, 15, 1))),
        isFalse,
      );
      expect(
        standup.matches(email(meetingStart: DateTime.utc(2026, 12, 4, 15))),
        isFalse,
      );
    });

    test('copyWith keeps the rest', () {
      final changed = meeting().copyWith(
        responseStatus: MeetingResponse.declined,
        hasConflict: true,
      );
      expect(changed.responseStatus, MeetingResponse.declined);
      expect(changed.hasConflict, isTrue);
      expect(changed.subject, 'Standup');
    });
  });

  group('ChatMessage', () {
    ChatMessage chat(DateTime sent) => ChatMessage(
      chatId: 'c1',
      topic: '',
      from: 'Ann',
      preview: 'hi',
      sent: sent,
      otherParticipants: const [],
      webUrl: null,
    );

    test('rows get distinct ids, and copyWith keeps the id', () {
      final a = chat(DateTime.utc(2026));
      final b = chat(DateTime.utc(2026));
      expect(a.id, isNot(b.id));
      final read = a.copyWith(isRead: true);
      expect(read.id, a.id);
      expect(read.isRead, isTrue);
    });

    test('InboxItem.merged sorts newest first with prefixed ids', () {
      final older = chat(DateTime.utc(2026, 11, 26, 9));
      final newer = chat(DateTime.utc(2026, 11, 26, 11));
      final middle = email(received: DateTime.utc(2026, 11, 26, 10));
      final merged = InboxItem.merged(emails: [middle], chats: [older, newer]);
      expect(merged.map((item) => item.id), [
        'chat-${newer.id}',
        'email-e1',
        'chat-${older.id}',
      ]);
    });
  });

  group('EmailContent.parsed', () {
    test('reads the body and maps parts without their bytes', () {
      final content = EmailContent(
        html: '<p>Hi</p><img src="cid:logo@x">',
        parts: [
          EmailPart(
            filename: 'logo.png',
            mimeType: 'image/png',
            contentId: 'logo@x',
            disposition: Disposition.inline,
            data: Uint8List.fromList([1, 2, 3]),
            sourceId: 'a1',
          ),
          const EmailPart(
            filename: 'r.pdf',
            mimeType: 'application/pdf',
            disposition: Disposition.attachment,
            sourceId: 'a2',
          ),
        ],
      );
      final parsed = content.parsed();
      expect(parsed.visible, 'Hi');
      final logo = parsed.attachments.firstWhere((a) => a.sourceId == 'a1');
      expect(logo.size, 3);
      expect(logo.isTrulyInline, isTrue);
      expect(parsed.attachments.userFacing.map((a) => a.sourceId), ['a2']);
    });

    test('plain text content parses too', () {
      expect(const EmailContent(plainText: 'Hello').parsed().visible, 'Hello');
    });
  });

  test('MailFolder equality and well-known names', () {
    expect(
      const MailFolder(id: 'a', displayName: 'A', depth: 0),
      const MailFolder(id: 'a', displayName: 'A', depth: 0),
    );
    expect(
      [
        WellKnownFolder.inbox,
        WellKnownFolder.archive,
        WellKnownFolder.deletedItems,
      ],
      ['inbox', 'archive', 'deleteditems'],
    );
  });
}
