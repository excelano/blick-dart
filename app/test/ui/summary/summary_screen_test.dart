// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/ui/accounts/account_tag.dart';
import 'package:blick_desktop/ui/app_root.dart';
import 'package:blick_desktop/ui/compose/composer.dart';
import 'package:blick_desktop/ui/lists/chat_list_view.dart';
import 'package:blick_desktop/ui/lists/email_list_view.dart';
import 'package:blick_desktop/ui/format.dart';
import 'package:blick_desktop/ui/preview/chat_preview.dart';
import 'package:blick_desktop/ui/preview/email_preview.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:blick_desktop/ui/summary/chat_row.dart';
import 'package:blick_desktop/ui/summary/detail_pane.dart';
import 'package:blick_desktop/ui/summary/email_menu.dart';
import 'package:blick_desktop/ui/summary/email_row.dart';
import 'package:blick_desktop/ui/summary/later_meeting_row.dart';
import 'package:blick_desktop/ui/summary/selection.dart';
import 'package:blick_desktop/ui/summary/summary_actions.dart';
import 'package:blick_desktop/ui/summary/summary_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/accounts.dart';

/// A demo account whose session has expired for bulk mark-read.
class ExpiringGraph extends DemoGraphApi {
  ExpiringGraph({super.now});

  @override
  Future<Set<String>> batchMarkRead(List<String> ids) =>
      Future.error(const SignInRequired());
}

/// A demo account that records the emails it marks read and moves, and the
/// chat threads it fetches, as `<account>:<call> <id>`.
class RecordingGraph extends DemoGraphApi {
  RecordingGraph(
    this.accountId,
    this.calls, {
    super.now,
    super.domain,
    super.second,
  });

  final String accountId;
  final List<String> calls;

  @override
  Future<void> markEmailRead(String id) {
    calls.add('$accountId:markRead $id');
    return super.markEmailRead(id);
  }

  @override
  Future<String> moveMessage(String id, String toFolder) {
    calls.add('$accountId:move $id');
    return super.moveMessage(id, toFolder);
  }

  @override
  Future<ChatThread> fetchChatThread(String chatId, {int cap = 20}) {
    calls.add('$accountId:thread $chatId');
    return super.fetchChatThread(chatId, cap: cap);
  }
}

final _now = DateTime(2026, 11, 24, 10);
final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  Future<AppController> pumpApp(
    WidgetTester tester, {
    double width = 1100,
    double height = 2400,
    GraphApi Function()? graph,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = startController(
      await loadAccounts([testAccount(northwind)]),
      now: _now,
      graph: graph == null ? null : (_) => graph(),
    );
    await tester.pumpWidget(BlickApp(home: AppRoot(controller: controller)));
    await tester.pumpAndSettle();
    return controller;
  }

  /// The app over northwind and tailspin, viewing all accounts unless
  /// [viewAll] is false, which views northwind.
  Future<AppController> pumpTwoAccounts(
    WidgetTester tester, {
    bool viewAll = true,
    List<String>? calls,
    double width = 1100,
  }) async {
    tester.view.physicalSize = Size(width, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = startController(
      await loadAccounts([
        testAccount(northwind),
        testAccount(tailspin),
      ], viewAll: viewAll),
      now: _now,
      graph: (session) => RecordingGraph(
        session.account.id,
        calls ?? [],
        now: () => _now,
        domain: session.account.id,
        second: session.account.id == tailspin,
      ),
    );
    await tester.pumpWidget(BlickApp(home: AppRoot(controller: controller)));
    await tester.pumpAndSettle();
    return controller;
  }

  List<Email> shownEmails(WidgetTester tester) => [
    for (final row in tester.widgetList<EmailRow>(find.byType(EmailRow)))
      row.email,
  ];

  Finder rowOf(Email email) => find.byWidgetPredicate(
    (widget) => widget is EmailRow && widget.email.id == email.id,
  );

  final starredSendersEntry = find.byWidgetPredicate(
    (widget) =>
        widget is ListTile &&
        widget.title is Text &&
        (widget.title! as Text).data == _l10n.starredSenders,
  );

  /// The message the detail shows, as its selection key.
  String? openKey(WidgetTester tester) {
    final email = find.byType(EmailPreview);
    if (email.evaluate().isNotEmpty) {
      return EmailSelection(tester.widget<EmailPreview>(email).email).key;
    }
    final chat = find.byType(ChatPreview);
    if (chat.evaluate().isNotEmpty) {
      return ChatSelection(tester.widget<ChatPreview>(chat).chat).key;
    }
    return null;
  }

  /// The message rows of the summary, top to bottom, as selection keys.
  List<String> rowKeys(WidgetTester tester) => [
    for (final row in tester.widgetList(
      find.byWidgetPredicate(
        (widget) => widget is EmailRow || widget is ChatRow,
      ),
    ))
      switch (row) {
        EmailRow(:final email) => EmailSelection(email).key,
        ChatRow(:final chat) => ChatSelection(chat).key,
        _ => throw StateError('not a message row'),
      },
  ];

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester, AppController controller) async {
    await tester.pump(const Duration(seconds: 10));
    controller.dispose();
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('on a phone the header fits, with the status message on a '
      'line of its own', (tester) async {
    final controller = await pumpTwoAccounts(tester, width: 411);
    expect(tester.takeException(), isNull);
    final message = controller.workday!.customStatusMessage;
    final status = find.text(
      message.isEmpty ? _l10n.setStatusMessage : message,
    );
    final settings = find.byTooltip(_l10n.settings);
    expect(tester.getSize(status).width, greaterThan(100));
    expect(
      tester.getRect(status).top,
      greaterThanOrEqualTo(tester.getRect(settings).bottom),
    );
    expect(find.text(_l10n.allAccounts), findsOneWidget);
    await finish(tester, controller);
  });

  testWidgets('on a phone the header fits with one account', (tester) async {
    final controller = await pumpApp(tester, width: 411);
    expect(tester.takeException(), isNull);
    await finish(tester, controller);
  });

  testWidgets('the summary shows the day in its sections', (tester) async {
    final controller = await pumpApp(tester);

    expect(find.text('Portfolio Review — Steering Committee'), findsOneWidget);
    expect(find.text(_l10n.laterToday.toUpperCase()), findsOneWidget);
    expect(find.text(_l10n.chats.toUpperCase()), findsOneWidget);
    expect(find.text(_l10n.email.toUpperCase()), findsOneWidget);
    expect(find.text('Licensing Model Check-in'), findsOneWidget);
    expect(find.text('Steering committee deck (v3)'), findsOneWidget);
    expect(find.text(_l10n.selectMessage), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('an RSVP from the detail pane replaces the needs-reply pill', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    expect(find.text(_l10n.needsReply), findsOneWidget);

    await tester.tap(find.text('Licensing Model Check-in'));
    await tester.pumpAndSettle();
    final pane = find.byType(DetailPane);
    expect(
      find.descendant(of: pane, matching: find.text('1:1 with Marcus Reid')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: pane, matching: find.text(_l10n.rsvpAccept)),
    );
    await tester.pumpAndSettle();

    expect(find.text(_l10n.needsReply), findsNothing);
    expect(
      find.descendant(of: pane, matching: find.text(_l10n.responseAccepted)),
      findsWidgets,
    );

    await finish(tester, controller);
  });

  testWidgets('a bulk mark-read offers an undo for 8 seconds', (tester) async {
    final controller = await pumpApp(tester);
    final visible = controller.inbox!.summary!.emails.length;

    await tester.tap(find.byTooltip(_l10n.bulkActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.bulkMarkReadVisible(visible)));
    await tester.pumpAndSettle();

    expect(controller.inbox!.summary!.emails, isEmpty);
    expect(find.text(_l10n.undo), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.text(_l10n.undo), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('a wide window reads the selected email in the pane', (
    tester,
  ) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(DetailPane),
        matching: find.byType(EmailPreview),
      ),
      findsOneWidget,
    );
    expect(find.byType(PreviewScreen), findsNothing);

    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(EmailPreview), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('an opened email stays in the list, read, until another opens', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    final opened = shownEmails(tester)
        .firstWhere((e) => e.subject == 'Steering committee deck (v3)');
    final next = shownEmails(tester).firstWhere((e) => e.id != opened.id);
    final order = shownEmails(tester).map((e) => e.id).toList();

    await tester.tap(rowOf(opened));
    await tester.pumpAndSettle();
    expect(
      controller.workday!.summary!.emails.map((e) => e.id),
      isNot(contains(opened.id)),
    );
    final kept = tester.widget<EmailRow>(rowOf(opened));
    expect(kept.email.isRead, isTrue);
    expect(shownEmails(tester).map((e) => e.id), order);

    await controller.refresh();
    await tester.pumpAndSettle();
    expect(rowOf(opened), findsOneWidget);

    await tester.tap(rowOf(next));
    await tester.pumpAndSettle();
    expect(rowOf(opened), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(rowOf(next), findsNothing);

    await finish(tester, controller);
  });

  Future<void> deleteFromRow(WidgetTester tester, Email email) async {
    await tester.tap(
      find.descendant(
        of: rowOf(email),
        matching: find.byTooltip(_l10n.moreActions),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.emailDelete));
    await tester.pumpAndSettle();
  }

  testWidgets("deleting the open email from its row's menu opens the next", (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    final emails = shownEmails(tester);
    await tester.tap(rowOf(emails[0]));
    await tester.pumpAndSettle();

    await deleteFromRow(tester, emails[0]);

    expect(rowOf(emails[0]), findsNothing);
    expect(openKey(tester), EmailSelection(emails[1]).key);
    await finish(tester, controller);
  });

  testWidgets("deleting another email from its row's menu keeps the open one", (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    final emails = shownEmails(tester);
    await tester.tap(rowOf(emails[0]));
    await tester.pumpAndSettle();

    await deleteFromRow(tester, emails[2]);

    expect(rowOf(emails[2]), findsNothing);
    expect(openKey(tester), EmailSelection(emails[0]).key);
    await finish(tester, controller);
  });

  testWidgets('an opened chat stays in the list, read, until the pane clears', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    final chat = tester.widgetList<ChatRow>(find.byType(ChatRow)).first.chat;
    Finder chatRow() => find.byWidgetPredicate(
      (widget) => widget is ChatRow && widget.chat.chatId == chat.chatId,
    );

    await tester.tap(chatRow());
    await tester.pumpAndSettle();
    expect(
      controller.workday!.summary!.chats.map((c) => c.chatId),
      isNot(contains(chat.chatId)),
    );
    expect(tester.widget<ChatRow>(chatRow()).chat.isRead, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(chatRow(), findsNothing);

    await finish(tester, controller);
  });

  group('the keyboard', () {
    testWidgets('Down and J step through the messages, each read and gone '
        'once left', (tester) async {
      final controller = await pumpApp(tester);
      final order = rowKeys(tester);

      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(openKey(tester), order[0]);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(openKey(tester), order[1]);
      await press(tester, LogicalKeyboardKey.keyJ);
      expect(openKey(tester), order[2]);
      expect(rowKeys(tester), isNot(contains(order[0])));
      expect(rowKeys(tester), isNot(contains(order[1])));

      await finish(tester, controller);
    });

    testWidgets('Down past the last message closes it, leaving none listed', (
      tester,
    ) async {
      final controller = await pumpApp(tester);
      var steps = 0;
      do {
        await press(tester, LogicalKeyboardKey.arrowDown);
      } while (openKey(tester) != null && ++steps < 100);

      expect(rowKeys(tester), isEmpty);
      expect(controller.workday!.summary!.emails, isEmpty);
      expect(find.text(_l10n.selectMessage), findsOneWidget);
      expect(find.text(_l10n.keyboardHint), findsOneWidget);

      await finish(tester, controller);
    });

    testWidgets('U keeps a message unread and moves on; Up and K go back to '
        'it', (tester) async {
      final controller = await pumpApp(tester);
      final order = rowKeys(tester);

      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.keyU);
      expect(openKey(tester), order[1]);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(openKey(tester), order[2]);
      expect(rowKeys(tester), contains(order[0]));

      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(openKey(tester), order[0]);
      await press(tester, LogicalKeyboardKey.keyK);
      expect(openKey(tester), order[0]);

      await finish(tester, controller);
    });

    testWidgets('E and Backspace archive the open email and Delete deletes '
        'it, each opening the next', (tester) async {
      final controller = await pumpApp(tester);
      final emails = shownEmails(tester);

      await tester.tap(rowOf(emails[0]));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.keyE);
      expect(controller.workday!.pendingUndo?.summary, startsWith('Archived'));
      expect(openKey(tester), EmailSelection(emails[1]).key);

      await press(tester, LogicalKeyboardKey.backspace);
      expect(controller.workday!.pendingUndo?.summary, startsWith('Archived'));
      expect(openKey(tester), EmailSelection(emails[2]).key);

      await press(tester, LogicalKeyboardKey.delete);
      expect(controller.workday!.pendingUndo?.summary, startsWith('Deleted'));
      expect(openKey(tester), EmailSelection(emails[3]).key);
      expect(rowKeys(tester), isNot(contains(EmailSelection(emails[0]).key)));

      await finish(tester, controller);
    });

    testWidgets('R replies to the open email, and the composer keeps its '
        'letters', (tester) async {
      final controller = await pumpApp(tester);
      await tester.tap(rowOf(shownEmails(tester).first));
      await tester.pumpAndSettle();

      await press(tester, LogicalKeyboardKey.keyR);
      expect(
        tester.widget<Composer>(find.byType(Composer)).intent,
        isA<ReplyEmail>(),
      );
      await press(tester, LogicalKeyboardKey.keyE);
      expect(controller.workday!.pendingUndo, isNull);

      await finish(tester, controller);
    });

    testWidgets('F forwards the open email', (tester) async {
      final controller = await pumpApp(tester);
      await tester.tap(rowOf(shownEmails(tester).first));
      await tester.pumpAndSettle();

      await press(tester, LogicalKeyboardKey.keyF);
      expect(
        tester.widget<Composer>(find.byType(Composer)).intent,
        isA<Forward>(),
      );

      await finish(tester, controller);
    });

    testWidgets('the list scrolls to keep the open message in view', (
      tester,
    ) async {
      final controller = await pumpApp(tester, height: 700);
      final list = tester.getRect(find.byType(ListView));

      await press(tester, LogicalKeyboardKey.arrowDown);
      for (var i = 0; i < 12; i++) {
        await press(tester, LogicalKeyboardKey.keyU);
        final open = openKey(tester)!;
        final row = find.byWidgetPredicate(
          (widget) =>
              (widget is EmailRow &&
                  EmailSelection(widget.email).key == open) ||
              (widget is ChatRow && ChatSelection(widget.chat).key == open),
        );
        final rect = tester.getRect(row);
        expect(rect.top, greaterThanOrEqualTo(list.top));
        expect(rect.bottom, lessThanOrEqualTo(list.bottom));
      }

      await finish(tester, controller);
    });

    testWidgets('in a narrow window the arrows step the preview', (
      tester,
    ) async {
      final controller = await pumpApp(tester, width: 600);
      final order = rowKeys(tester);

      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(find.byType(PreviewScreen), findsOneWidget);
      expect(openKey(tester), order[0]);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(find.byType(PreviewScreen), findsOneWidget);
      expect(openKey(tester), order[1]);

      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(PreviewScreen), findsNothing);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(openKey(tester), order[2]);

      await finish(tester, controller);
    });
  });

  testWidgets('the close button clears the pane, and the last read email '
      'with it', (tester) async {
    final controller = await pumpApp(tester);
    final email = shownEmails(tester).first;
    await tester.tap(rowOf(email));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(DetailPane),
        matching: find.byTooltip(_l10n.close),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_l10n.selectMessage), findsOneWidget);
    expect(rowOf(email), findsNothing);
    await finish(tester, controller);
  });

  testWidgets('Escape clears the selection and Ctrl+N composes', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();
    expect(find.byType(EmailPreview), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EmailPreview), findsNothing);
    expect(find.text(_l10n.selectMessage), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('a narrow window opens the email over the summary', (
    tester,
  ) async {
    final controller = await pumpApp(tester, width: 600);
    expect(find.byType(DetailPane), findsNothing);

    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();

    expect(find.byType(PreviewScreen), findsOneWidget);
    expect(find.byType(EmailPreview), findsOneWidget);

    await tester.tap(find.byTooltip(_l10n.close));
    await tester.pumpAndSettle();
    expect(find.byType(PreviewScreen), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('SignInRequired from an action returns to sign-in', (
    tester,
  ) async {
    final controller = await pumpApp(
      tester,
      graph: () => ExpiringGraph(now: () => _now),
    );
    expect(find.byType(SummaryScreen), findsOneWidget);
    final visible = controller.inbox!.summary!.emails.length;

    await tester.tap(find.byTooltip(_l10n.bulkActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.bulkMarkReadVisible(visible)));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(_l10n.problemSessionExpired), findsOneWidget);
    expect(controller.inbox, isNull);

    await finish(tester, controller);
  });

  testWidgets("all accounts shows both accounts' mail interleaved with tags", (
    tester,
  ) async {
    final controller = await pumpTwoAccounts(tester);
    final workday = controller.workday!;
    final shown = shownEmails(tester);

    expect(
      [for (final email in shown) email.id],
      [for (final email in workday.summary!.emails) email.id],
    );
    final owners = {
      for (final email in shown) workday.accountIdOfEmail(email.id),
    };
    expect(owners, {northwind, tailspin});
    for (final email in shown) {
      final label = controller.accounts.labelFor(
        workday.accountIdOfEmail(email.id)!,
      )!;
      expect(
        find.descendant(
          of: rowOf(email),
          matching: find.widgetWithText(AccountTag, label),
        ),
        findsOneWidget,
      );
    }
    expect(find.widgetWithText(AccountTag, 'northwind'), findsWidgets);
    expect(find.widgetWithText(AccountTag, 'tailspin'), findsWidgets);

    await finish(tester, controller);
  });

  testWidgets('one account chosen shows no tags', (tester) async {
    final controller = await pumpTwoAccounts(tester, viewAll: false);

    expect(find.byType(EmailRow), findsWidgets);
    expect(find.byType(AccountTag), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('acting on a row in the merged view reaches its account', (
    tester,
  ) async {
    final calls = <String>[];
    final controller = await pumpTwoAccounts(tester, calls: calls);
    final workday = controller.workday!;
    final email = shownEmails(tester)
        .firstWhere((email) => workday.accountIdOfEmail(email.id) == tailspin);

    tester.widget<EmailRow>(rowOf(email)).onAction(EmailAction.markRead);
    await tester.pumpAndSettle();

    expect(calls, ['$tailspin:markRead ${email.id}']);

    await finish(tester, controller);
  });

  testWidgets('switching from all to one account clears a selection from the '
      'other account', (tester) async {
    final controller = await pumpTwoAccounts(tester);
    final workday = controller.workday!;
    final fromTailspin = shownEmails(tester)
        .firstWhere((email) => workday.accountIdOfEmail(email.id) == tailspin);
    final pane = find.byType(DetailPane);
    Finder paneShows(String text) =>
        find.descendant(of: pane, matching: find.text(text));

    await tester.tap(
      find.descendant(
        of: rowOf(fromTailspin),
        matching: find.text(fromTailspin.subject),
      ),
    );
    await tester.pumpAndSettle();
    expect(paneShows(fromTailspin.subject), findsWidgets);

    await controller.accounts.view(northwind);
    await tester.pumpAndSettle();
    expect(paneShows(fromTailspin.subject), findsNothing);
    expect(find.text(_l10n.selectMessage), findsOneWidget);

    await controller.accounts.viewAll();
    await tester.pumpAndSettle();
    final fromNorthwind = shownEmails(tester).firstWhere(
      (email) => controller.workday!.accountIdOfEmail(email.id) == northwind,
    );
    await tester.tap(
      find.descendant(
        of: rowOf(fromNorthwind),
        matching: find.text(fromNorthwind.subject),
      ),
    );
    await tester.pumpAndSettle();
    expect(paneShows(fromNorthwind.subject), findsWidgets);

    await controller.accounts.view(northwind);
    await tester.pumpAndSettle();
    expect(paneShows(fromNorthwind.subject), findsWidgets);

    await finish(tester, controller);
  });

  testWidgets('in the All view an opened email is archived in its own '
      'account', (tester) async {
    final calls = <String>[];
    final controller = await pumpTwoAccounts(tester, calls: calls);
    final workday = controller.workday!;
    final email = shownEmails(tester)
        .firstWhere((email) => workday.accountIdOfEmail(email.id) == tailspin);

    await tester.tap(
      find.descendant(of: rowOf(email), matching: find.text(email.subject)),
    );
    await tester.pumpAndSettle();
    expect(calls, ['$tailspin:markRead ${email.id}']);
    expect(shownEmails(tester).map((e) => e.id), contains(email.id));

    tester.widget<EmailPreview>(find.byType(EmailPreview)).onArchive();
    await tester.pumpAndSettle();
    expect(shownEmails(tester).map((e) => e.id), isNot(contains(email.id)));

    expect(calls.take(2), [
      '$tailspin:markRead ${email.id}',
      '$tailspin:move ${email.id}',
    ]);
    expect(find.text(_l10n.actionFailed), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('in the All view an unread chat loads its transcript from its '
      'own account', (tester) async {
    final calls = <String>[];
    final controller = await pumpTwoAccounts(tester, calls: calls);
    final workday = controller.workday!;
    final chat = workday.summary!.chats.firstWhere(
      (chat) => !chat.isRead && workday.accountIdOfChat(chat) == tailspin,
    );

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is ChatRow && widget.chat.id == chat.id,
      ),
    );
    await tester.pumpAndSettle();

    expect(calls, ['$tailspin:thread ${chat.chatId}']);
    expect(find.text(_l10n.actionFailed), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ChatPreview),
        matching: find.text(_l10n.chatLoadingEarlier),
      ),
      findsNothing,
    );
    expect(controller.workday!.accountIdOfChat(chat), tailspin);

    await finish(tester, controller);
  });

  testWidgets('switching views keeps a selection that belongs to the new '
      'workday', (tester) async {
    final controller = await pumpTwoAccounts(tester);
    final meeting = controller.workday!
        .remainingLaterToday(_now)
        .firstWhere(
          (meeting) =>
              controller.workday!.accountIdOfMeeting(meeting.id) == northwind,
        );
    final pane = find.byType(DetailPane);
    Finder paneShows(String text) =>
        find.descendant(of: pane, matching: find.text(text));

    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is LaterMeetingRow && widget.meeting.id == meeting.id,
        ),
        matching: find.text(meeting.subject),
      ),
    );
    await tester.pumpAndSettle();
    expect(paneShows(meeting.subject), findsOneWidget);

    await controller.accounts.view(northwind);
    await tester.pumpAndSettle();
    expect(paneShows(meeting.subject), findsOneWidget);

    await controller.accounts.viewAll();
    await tester.pumpAndSettle();
    expect(paneShows(meeting.subject), findsOneWidget);

    await controller.accounts.view(tailspin);
    await tester.pumpAndSettle();
    expect(paneShows(meeting.subject), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('presence reads Mixed when accounts disagree and lists each', (
    tester,
  ) async {
    final controller = await pumpTwoAccounts(tester);
    Inbox inboxOf(String id) => controller.inboxFor(id)!;
    String presenceTooltip(Presence presence) =>
        _l10n.presenceTooltip(presenceLabel(_l10n, presence));

    await inboxOf(tailspin).setPresence(Presence.busy);
    await tester.pumpAndSettle();

    expect(
      find.byTooltip(_l10n.presenceTooltip(_l10n.presenceMixed)),
      findsOneWidget,
    );
    await tester.tap(
      find.byTooltip(_l10n.presenceTooltip(_l10n.presenceMixed)),
    );
    await tester.pumpAndSettle();
    expect(find.text(_l10n.presenceMixed), findsOneWidget);
    expect(
      find.text(_l10n.presenceForAccount('northwind', _l10n.presenceAvailable)),
      findsOneWidget,
    );
    expect(
      find.text(_l10n.presenceForAccount('tailspin', _l10n.presenceBusy)),
      findsOneWidget,
    );
    await tester.tap(find.text(_l10n.presenceDoNotDisturb));
    await tester.pumpAndSettle();

    expect(inboxOf(northwind).currentPresence, Presence.doNotDisturb);
    expect(inboxOf(tailspin).currentPresence, Presence.doNotDisturb);
    expect(
      find.byTooltip(presenceTooltip(Presence.doNotDisturb)),
      findsOneWidget,
    );

    await controller.accounts.view(northwind);
    await inboxOf(tailspin).setPresence(Presence.busy);
    await tester.pumpAndSettle();
    expect(
      find.byTooltip(presenceTooltip(Presence.doNotDisturb)),
      findsOneWidget,
    );

    await finish(tester, controller);
  });

  testWidgets('Settings while viewing all lists every starred sender tagged '
      'and leaves out working hours', (tester) async {
    final controller = await pumpTwoAccounts(tester);
    await controller
        .inboxFor(northwind)!
        .starSender(displayName: 'Grace', address: 'grace@example.com');
    await controller
        .inboxFor(tailspin)!
        .starSender(displayName: 'Grace', address: 'grace@example.com');
    await controller
        .inboxFor(tailspin)!
        .starSender(displayName: 'Ada', address: 'ada@example.com');

    await tester.tap(find.byTooltip(_l10n.settings));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your Outlook working hours'), findsNothing);
    await tester.tap(starredSendersEntry);
    await tester.pumpAndSettle();

    Finder tileOf(String name) => find.widgetWithText(ListTile, name);
    Finder tagIn(String name, String label) => find.descendant(
      of: tileOf(name),
      matching: find.widgetWithText(AccountTag, label),
    );
    expect(tagIn('Grace', 'northwind'), findsOneWidget);
    expect(tagIn('Grace', 'tailspin'), findsOneWidget);
    expect(tagIn('Ada', 'northwind'), findsNothing);
    expect(tagIn('Ada', 'tailspin'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, _l10n.senderName),
      'Lin',
    );
    await tester.enterText(
      find.widgetWithText(TextField, _l10n.senderAddress),
      'lin@example.com',
    );
    await tester.tap(find.text(_l10n.add));
    await tester.pumpAndSettle();
    expect(tagIn('Lin', 'northwind'), findsOneWidget);
    expect(tagIn('Lin', 'tailspin'), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('Settings for one account shows its starred senders untagged', (
    tester,
  ) async {
    final controller = await pumpTwoAccounts(tester, viewAll: false);
    await controller
        .inboxFor(northwind)!
        .starSender(displayName: 'Grace', address: 'grace@example.com');

    await tester.tap(find.byTooltip(_l10n.settings));
    await tester.pumpAndSettle();
    await tester.tap(starredSendersEntry);
    await tester.pumpAndSettle();

    expect(find.text('Grace'), findsOneWidget);
    expect(find.byType(AccountTag), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('the full mail and chat lists tag every row in the All view', (
    tester,
  ) async {
    final controller = await pumpTwoAccounts(tester);
    Finder tagIn(Type list, String label) => find.descendant(
      of: find.byType(list),
      matching: find.widgetWithText(AccountTag, label),
    );

    await tester.tap(find.text(_l10n.email.toUpperCase()));
    await tester.pumpAndSettle();
    expect(tagIn(EmailListView, 'northwind'), findsWidgets);
    expect(tagIn(EmailListView, 'tailspin'), findsWidgets);
    await tester.tap(find.byTooltip(_l10n.close));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_l10n.chats.toUpperCase()));
    await tester.pumpAndSettle();
    expect(tagIn(ChatListView, 'northwind'), findsWidgets);
    expect(tagIn(ChatListView, 'tailspin'), findsWidgets);

    await finish(tester, controller);
  });

  testWidgets('a meeting in the detail pane carries its tag in the All view', (
    tester,
  ) async {
    final controller = await pumpTwoAccounts(tester);
    final meeting = controller.workday!
        .remainingLaterToday(_now)
        .firstWhere(
          (meeting) =>
              controller.workday!.accountIdOfMeeting(meeting.id) == tailspin,
        );

    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is LaterMeetingRow && widget.meeting.id == meeting.id,
        ),
        matching: find.text(meeting.subject),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(DetailPane),
        matching: find.widgetWithText(AccountTag, 'tailspin'),
      ),
      findsOneWidget,
    );

    await finish(tester, controller);
  });

  group('the narrow preview', () {
    Future<(AppController, Email)> openPreview(
      WidgetTester tester,
      String owner,
    ) async {
      final controller = await pumpTwoAccounts(tester, width: 600);
      final email = shownEmails(tester).firstWhere(
        (email) => controller.workday!.accountIdOfEmail(email.id) == owner,
      );
      await tester.tap(
        find.descendant(of: rowOf(email), matching: find.text(email.subject)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PreviewScreen), findsOneWidget);
      return (controller, email);
    }

    Future<void> signOut(WidgetTester tester, AppController controller) async {
      controller.accounts.sessions
          .firstWhere((session) => session.account.id == tailspin)
          .signInRequired();
      await tester.pumpAndSettle();
    }

    testWidgets('closes when the view switches away from its account', (
      tester,
    ) async {
      final (controller, _) = await openPreview(tester, tailspin);

      await controller.accounts.view(northwind);
      await tester.pumpAndSettle();

      expect(find.byType(PreviewScreen), findsNothing);
      await finish(tester, controller);
    });

    testWidgets('closes when its account signs out of the All view', (
      tester,
    ) async {
      final (controller, _) = await openPreview(tester, tailspin);

      await signOut(tester, controller);

      expect(controller.accounts.viewingAll, isTrue);
      expect(find.byType(PreviewScreen), findsNothing);
      await finish(tester, controller);
    });

    testWidgets('of a meeting closes when its account signs out, though '
        'nothing changed while it was open', (tester) async {
      final controller = await pumpTwoAccounts(tester, width: 600);
      final meeting = controller.workday!
          .remainingLaterToday(_now)
          .firstWhere(
            (meeting) =>
                controller.workday!.accountIdOfMeeting(meeting.id) == tailspin,
          );
      unawaited(
        SummaryActions(controller).pushPreview(
          tester.element(find.byType(SummaryScreen)),
          MeetingSelection(meeting),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PreviewScreen), findsOneWidget);

      await signOut(tester, controller);

      expect(controller.accounts.viewingAll, isTrue);
      expect(find.byType(PreviewScreen), findsNothing);
      await finish(tester, controller);
    });

    testWidgets('stays when another account signs out of the All view', (
      tester,
    ) async {
      final (controller, email) = await openPreview(tester, northwind);

      await signOut(tester, controller);

      expect(find.byType(PreviewScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PreviewScreen),
          matching: find.text(email.subject),
        ),
        findsWidgets,
      );
      await finish(tester, controller);
    });
  });
}
