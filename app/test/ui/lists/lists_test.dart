// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/dialogs/move_to_folder_dialog.dart';
import 'package:blick_desktop/ui/lists/chat_list_view.dart';
import 'package:blick_desktop/ui/lists/email_list_view.dart';
import 'package:blick_desktop/ui/summary/chat_menu.dart';
import 'package:blick_desktop/ui/summary/email_menu.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../screen_test_support.dart';

final _now = DateTime(2026, 11, 26, 10);

Email _email(String id, {DateTime? received}) => Email(
  id: id,
  subject: 'Subject $id',
  from: 'Sender $id',
  fromAddress: '$id@example.com',
  preview: 'preview',
  received: received ?? _now.subtract(const Duration(hours: 1)),
);

EmailListView _emailList({
  required Future<List<Email>> Function(String) search,
  Future<List<Email>> Function(DateTime?)? loadPage,
  int pageSize = 50,
  Future<void> Function(Email, EmailAction)? onEmailAction,
}) => EmailListView(
  now: _now,
  pageSize: pageSize,
  search: search,
  loadPage: loadPage ?? (_) async => [_email('inbox')],
  loadFolders: (_) async => [],
  isStarred: (_) => false,
  hasStarredSenders: false,
  reminders: const {},
  meetingFor: (_) => null,
  onOpen: (_) async {},
  onEmailAction: onEmailAction ?? (_, _) async {},
  onMoveEmail: (_, _) async {},
  onRemind: (_, _, _) {},
  onRsvp: (_, _) {},
  onClose: () {},
);

void main() {
  group('EmailListView', () {
    testWidgets('ignores a search result that a newer query has outrun', (
      tester,
    ) async {
      final pending = <String, Completer<List<Email>>>{};
      await pumpScreen(
        tester,
        _emailList(search: (query) => (pending[query] = Completer()).future),
      );
      await tester.pump();
      expect(find.text('Subject inbox'), findsOneWidget);

      final field = find.byType(TextField);
      await tester.enterText(field, 'old');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(field, 'newer');
      await tester.pump(const Duration(milliseconds: 300));
      expect(pending.keys, containsAll(['old', 'newer']));

      pending['newer']!.complete([_email('fresh')]);
      await tester.pump();
      pending['old']!.complete([_email('stale')]);
      await tester.pump();

      expect(find.text('Subject fresh'), findsOneWidget);
      expect(find.text('Subject stale'), findsNothing);
    });

    testWidgets('waits out a burst of typing before searching', (tester) async {
      final queries = <String>[];
      await pumpScreen(
        tester,
        _emailList(
          search: (query) async {
            queries.add(query);
            return [];
          },
        ),
      );
      final field = find.byType(TextField);
      await tester.enterText(field, 'a');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(field, 'ab');
      await tester.pump(const Duration(milliseconds: 299));
      expect(queries, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(queries, ['ab']);
    });

    testWidgets('offers Show older only while the last page was full', (
      tester,
    ) async {
      final befores = <DateTime?>[];
      await pumpScreen(
        tester,
        _emailList(
          pageSize: 2,
          search: (_) async => [],
          loadPage: (before) async {
            befores.add(before);
            return before == null
                ? [
                    _email('a'),
                    _email(
                      'b',
                      received: _now.subtract(const Duration(hours: 2)),
                    ),
                  ]
                : [_email('c')];
          },
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Show older'));
      await tester.pump();
      await tester.pump();
      expect(befores, [null, _now.subtract(const Duration(hours: 2))]);
      expect(find.text('Subject c'), findsOneWidget);
      expect(find.text('Show older'), findsNothing);
    });

    testWidgets('undoes a local change when the action fails', (tester) async {
      await pumpScreen(
        tester,
        _emailList(
          search: (_) async => [],
          onEmailAction: (_, _) async => throw StateError('offline'),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Subject inbox'));
      await tester.pump();
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Subject inbox'), findsOneWidget);
    });
  });

  group('ChatListView', () {
    testWidgets('shows older chats from the next link', (tester) async {
      ChatMessage chat(String id, int minutesAgo) => ChatMessage(
        chatId: id,
        topic: 'Topic $id',
        from: 'Ada',
        preview: 'hi',
        sent: _now.subtract(Duration(minutes: minutesAgo)),
        otherParticipants: const [],
        webUrl: null,
      );
      final links = <Uri?>[];
      await pumpScreen(
        tester,
        ChatListView(
          now: _now,
          loadPage: (after) async {
            links.add(after);
            return after == null
                ? (chats: [chat('a', 5)], nextLink: Uri.parse('https://g/next'))
                : (chats: [chat('b', 60)], nextLink: null);
          },
          isStarred: (_) => false,
          hasStarredSenders: false,
          onOpen: (_) async {},
          onChatAction: (_, ChatAction _) async {},
          onClose: () {},
        ),
      );
      await tester.pump();
      expect(find.text('Topic a'), findsOneWidget);
      await tester.tap(find.text('Show older'));
      await tester.pump();
      await tester.pump();
      expect(links, [null, Uri.parse('https://g/next')]);
      expect(find.text('Topic b'), findsOneWidget);
      expect(find.text('Show older'), findsNothing);
    });
  });

  group('MoveToFolderDialog', () {
    testWidgets('indents children and returns the chosen folder', (
      tester,
    ) async {
      MailFolder? chosen;
      await pumpScreen(
        tester,
        MoveToFolderDialog(
          loadFolders: () async => [
            const MailFolder(id: 'p', displayName: 'Projects', depth: 0),
            const MailFolder(id: 'c', displayName: 'Atlas', depth: 1),
          ],
          onChosen: (folder) => chosen = folder,
          onCancel: () {},
        ),
      );
      await tester.pump();
      final parentX = tester.getTopLeft(find.text('Projects')).dx;
      final childX = tester.getTopLeft(find.text('Atlas')).dx;
      expect(childX - parentX, 20);

      await tester.tap(find.text('Atlas'));
      expect(chosen?.id, 'c');
    });
  });
}
