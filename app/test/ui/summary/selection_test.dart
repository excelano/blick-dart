// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/summary/selection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Email> emails;
  late List<ChatMessage> chats;

  setUpAll(() async {
    final graph = DemoGraphApi(now: () => DateTime(2026, 11, 26, 10));
    emails = (await graph.unreadEmails()).emails;
    chats = await graph.unreadChats();
  });

  List<String> ids(List<Email> list) => [for (final e in list) e.id];

  test('an open email still listed is not added again', () {
    expect(withOpenEmail(emails, EmailSelection(emails[1])), same(emails));
  });

  test('an open email gone from the list returns read, in its place', () {
    final opened = emails[1];
    final rest = [...emails]..removeAt(1);

    final kept = withOpenEmail(rest, EmailSelection(opened));
    expect(ids(kept), ids(emails));
    expect(kept[1].isRead, isTrue);
  });

  test('the oldest open email returns at the end', () {
    final rest = emails.sublist(0, emails.length - 1);

    expect(ids(withOpenEmail(rest, EmailSelection(emails.last))), ids(emails));
  });

  test('a chat or meeting selection leaves the emails alone', () {
    expect(withOpenEmail(emails, ChatSelection(chats.first)), same(emails));
    expect(withOpenEmail(emails, null), same(emails));
  });

  test('an open chat gone from the list returns read, in its place', () {
    final opened = chats[1];
    final rest = [...chats]..removeAt(1);

    final kept = withOpenChat(rest, ChatSelection(opened));
    expect([for (final c in kept) c.id], [for (final c in chats) c.id]);
    expect(kept[1].isRead, isTrue);
    expect(withOpenChat(chats, ChatSelection(opened)), same(chats));
  });

  group('shownMessages', () {
    InboxSummary summaryOf({
      List<Email> emails = const [],
      List<ChatMessage> chats = const [],
    }) => InboxSummary(
      emails: emails,
      chats: chats,
      totalUnreadEmails: emails.length,
    );

    List<String> keys(List<Selection> list) => [for (final s in list) s.key];

    test('lists the chats, then the emails, in separate sections', () {
      final shown = shownMessages(
        summaryOf(emails: emails, chats: chats),
        null,
        combined: false,
      );
      expect(keys(shown), [
        for (final c in chats) ChatSelection(c).key,
        for (final e in emails) EmailSelection(e).key,
      ]);
    });

    test('lists them newest first in the combined inbox', () {
      final shown = shownMessages(
        summaryOf(emails: emails, chats: chats),
        null,
        combined: true,
      );
      expect(keys(shown), [
        for (final item in InboxItem.merged(emails: emails, chats: chats))
          switch (item) {
            EmailItem(:final email) => EmailSelection(email).key,
            ChatItem(:final chat) => ChatSelection(chat).key,
          },
      ]);
    });

    test('keeps the open email in its place', () {
      final rest = [...emails]..removeAt(1);
      final shown = shownMessages(
        summaryOf(emails: rest),
        EmailSelection(emails[1]),
        combined: false,
      );
      expect(keys(shown), [for (final e in emails) EmailSelection(e).key]);
    });
  });

  group('stepFrom', () {
    late List<Selection> messages;

    setUp(() => messages = [for (final e in emails.take(3)) EmailSelection(e)]);

    test('opens the first message when none is open', () {
      expect(stepFrom(messages, null, 1)?.key, messages.first.key);
      expect(stepFrom(messages, null, -1)?.key, messages.first.key);
    });

    test('opens the first message from a meeting', () {
      final meeting = MeetingSelection(
        Meeting(
          id: 'm',
          subject: 'Standup',
          organizer: 'Ana',
          start: DateTime(2026, 11, 26, 9),
          end: DateTime(2026, 11, 26, 10),
          responseStatus: MeetingResponse.accepted,
          hasConflict: false,
        ),
      );
      expect(stepFrom(messages, meeting, 1)?.key, messages.first.key);
    });

    test('moves to the next and the previous message', () {
      expect(stepFrom(messages, messages[1], 1)?.key, messages[2].key);
      expect(stepFrom(messages, messages[1], -1)?.key, messages[0].key);
    });

    test('closes past the last message and stays on the first', () {
      expect(stepFrom(messages, messages.last, 1), isNull);
      expect(stepFrom(messages, messages.first, -1)?.key, messages.first.key);
    });

    test('has nothing to open in an empty list', () {
      expect(stepFrom(const [], null, 1), isNull);
    });
  });
}
