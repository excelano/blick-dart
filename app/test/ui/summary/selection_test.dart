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
}
