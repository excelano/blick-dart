// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/compose/composer.dart';
import 'package:blick_desktop/ui/compose/composer_attachments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../summary/summary_test_support.dart';

void main() {
  late List<ComposerResult> sent;
  Future<void> Function(ComposerResult) onSend = (_) async {};

  setUp(() {
    sent = [];
    onSend = (result) async => sent.add(result);
  });

  Widget composer({
    ComposerIntent intent = const NewMessage(),
    ComposerContext context = const ComposerContext(),
    List<AddressBookEntry> suggestions = const [],
    String? userDomain = 'example.com',
    AttachmentPicker? picker,
    List<({String id, String label})>? senders,
    ValueChanged<String>? onSenderChanged,
  }) => SizedBox(
    height: 700,
    child: Composer(
      intent: intent,
      context: context,
      suggestions: suggestions,
      userDomain: userDomain,
      senders: senders,
      initialSender: senders?.first.id,
      onSenderChanged: onSenderChanged,
      onSend: (result) => onSend(result),
      onClose: () {},
      attachmentPicker: picker,
    ),
  );

  Finder field(String label) => find.descendant(
    of: find.byKey(ValueKey(label)),
    matching: find.byType(TextField),
  );

  Future<void> type(WidgetTester tester, Finder finder, String text) async {
    await tester.enterText(finder, text);
    await tester.pump();
  }

  Future<void> tapSend(WidgetTester tester) async {
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
  }

  final body = find.byKey(const ValueKey('body'));

  const twoSenders = [
    (id: 'northwind', label: 'Northwind'),
    (id: 'tailspin', label: 'Tailspin'),
  ];

  group('sender', () {
    testWidgets('the composer offers a sender only in the merged view', (
      tester,
    ) async {
      await pumpWidget(tester, composer());
      expect(find.text('From'), findsNothing);

      await pumpWidget(tester, composer(senders: [twoSenders.first]));
      expect(find.text('From'), findsNothing);

      await pumpWidget(
        tester,
        composer(intent: const ReplyEmail('e1'), senders: twoSenders),
      );
      expect(find.text('From'), findsNothing);

      await pumpWidget(tester, composer(senders: twoSenders));
      expect(find.text('From'), findsOneWidget);
      expect(find.text('Northwind'), findsOneWidget);
    });

    testWidgets('the chosen sender is announced and sent with the result', (
      tester,
    ) async {
      final chosen = <String>[];
      await pumpWidget(
        tester,
        composer(senders: twoSenders, onSenderChanged: chosen.add),
      );
      await tester.tap(find.text('Northwind'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tailspin').last);
      await tester.pumpAndSettle();
      expect(chosen, ['tailspin']);

      await type(tester, field('To'), 'ada@example.com');
      await type(tester, body, 'hello');
      await tapSend(tester);
      expect(sent.single.sender, 'tailspin');
    });

    testWidgets('without a choice the result carries the given sender', (
      tester,
    ) async {
      await pumpWidget(tester, composer(senders: [twoSenders.last]));
      await type(tester, field('To'), 'ada@example.com');
      await type(tester, body, 'hello');
      await tapSend(tester);
      expect(sent.single.sender, 'tailspin');
    });
  });

  group('new message', () {
    testWidgets('opens in chat mode without subject, cc or attachments', (
      tester,
    ) async {
      await pumpWidget(tester, composer());
      expect(find.text('New Chat'), findsOneWidget);
      expect(find.text('Subject'), findsNothing);
      expect(find.byTooltip('Show Cc and Bcc'), findsNothing);
      expect(find.byTooltip('Attach'), findsNothing);
    });

    testWidgets('email mode shows subject, cc and bcc, and attachments', (
      tester,
    ) async {
      await pumpWidget(tester, composer());
      await tester.tap(find.text('Email'));
      await tester.pumpAndSettle();
      expect(find.text('New Message'), findsOneWidget);
      expect(find.text('Subject'), findsOneWidget);
      expect(find.byTooltip('Attach'), findsOneWidget);

      await tester.tap(find.byTooltip('Show Cc and Bcc'));
      await tester.pumpAndSettle();
      expect(field('Cc'), findsOneWidget);
      expect(field('Bcc'), findsOneWidget);
    });

    testWidgets('empty To shows an inline error and sends nothing', (
      tester,
    ) async {
      await pumpWidget(tester, composer());
      await type(tester, body, 'hello');
      await tapSend(tester);
      expect(find.text('Add at least one recipient.'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('an invalid address is named and the input is kept', (
      tester,
    ) async {
      await pumpWidget(tester, composer());
      await type(tester, field('To'), 'ada@example.com, nobody');
      await type(tester, body, 'hello');
      await tapSend(tester);
      expect(find.text('Not a valid address: nobody'), findsOneWidget);
      expect(find.text('ada@example.com, nobody'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('an empty chat message is refused', (tester) async {
      await pumpWidget(tester, composer());
      await type(tester, field('To'), 'ada@example.com');
      await tapSend(tester);
      expect(find.text('Add a message to send.'), findsOneWidget);
    });

    testWidgets('warns about off-organization chat recipients', (tester) async {
      await pumpWidget(tester, composer());
      await type(tester, field('To'), 'ada@example.com, guest@other.org');
      expect(
        find.text(
          "guest@other.org isn't in your organization and may not be "
          'reachable on Teams.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Email'));
      await tester.pumpAndSettle();
      expect(find.textContaining('reachable on Teams'), findsNothing);
    });

    testWidgets('sends a chat with the right result', (tester) async {
      await pumpWidget(tester, composer());
      await type(tester, field('To'), 'ada@example.com; bob@example.com');
      await type(tester, body, 'hello');
      await tapSend(tester);
      final result = sent.single;
      expect(result.mode, ComposerMode.chat);
      expect(result.intent, isA<NewMessage>());
      expect(result.to, ['ada@example.com', 'bob@example.com']);
      expect(result.cc, isEmpty);
      expect(result.subject, '');
      expect(result.body, 'hello');
    });

    testWidgets('sends an email with cc, bcc, subject and attachment', (
      tester,
    ) async {
      final file = OutgoingAttachment(
        name: 'notes.txt',
        contentType: 'text/plain',
        bytes: Uint8List(1500),
      );
      await pumpWidget(
        tester,
        composer(picker: () async => (added: [file], failed: <String>[])),
      );
      await tester.tap(find.text('Email'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show Cc and Bcc'));
      await tester.pumpAndSettle();
      await type(tester, field('To'), 'ada@example.com');
      await type(tester, field('Cc'), 'cy@example.com');
      await type(tester, field('Bcc'), 'di@example.com');
      await type(tester, field('Subject'), ' Numbers ');
      await type(tester, body, 'see attached');
      await tester.tap(find.byTooltip('Attach'));
      await tester.pumpAndSettle();
      expect(find.textContaining('notes.txt'), findsOneWidget);
      expect(find.textContaining('1.5 KB'), findsNothing);
      expect(find.textContaining('2 KB'), findsOneWidget);

      await tapSend(tester);
      final result = sent.single;
      expect(result.mode, ComposerMode.email);
      expect(result.to, ['ada@example.com']);
      expect(result.cc, ['cy@example.com']);
      expect(result.bcc, ['di@example.com']);
      expect(result.subject, 'Numbers');
      expect(result.attachments, [file]);
    });

    testWidgets('chat mode names the fields it will not send', (tester) async {
      await pumpWidget(tester, composer());
      await tester.tap(find.text('Email'));
      await tester.pumpAndSettle();
      await type(tester, field('Subject'), 'Hi');
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      expect(
        find.text("Subject won't be sent in a Teams chat."),
        findsOneWidget,
      );
      await tester.tap(find.text('Email'));
      await tester.pumpAndSettle();
      expect(find.text('Hi'), findsOneWidget);
    });

    testWidgets('type-ahead completes the active token', (tester) async {
      await pumpWidget(
        tester,
        composer(
          suggestions: const [
            AddressBookEntry(name: 'Ada Lovelace', address: 'ada@example.com'),
            AddressBookEntry(name: 'Bob Byte', address: 'bob@example.com'),
          ],
        ),
      );
      await tester.tap(field('To'));
      await type(tester, field('To'), 'cy@example.com, ad');
      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('Bob Byte'), findsNothing);

      await tester.tap(find.text('Ada Lovelace'));
      await tester.pump();
      expect(
        tester.widget<TextField>(field('To')).controller!.text,
        'cy@example.com, ada@example.com, ',
      );
    });

    testWidgets('a failed send keeps the input and shows the error', (
      tester,
    ) async {
      onSend = (_) async => throw StateError('boom');
      await pumpWidget(tester, composer());
      await type(tester, field('To'), 'ada@example.com');
      await type(tester, body, 'hello');
      await tapSend(tester);
      expect(find.textContaining("Couldn't send"), findsOneWidget);
      expect(find.text('ada@example.com'), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
    });

    GraphError graphError(int status, [String? code]) => GraphError(
      status: status,
      method: 'POST',
      path: '/v1.0/me/sendMail',
      code: code,
    );
    for (final (error, message) in [
      (
        const SocketException('Failed host lookup'),
        "Couldn't send. Check your internet connection.",
      ),
      (
        http.ClientException('Connection closed'),
        "Couldn't send. Check your internet connection.",
      ),
      (
        TimeoutException('no answer'),
        "Couldn't send. Check your internet connection.",
      ),
      (
        graphError(429),
        "Couldn't send. Microsoft 365 is busy, so try again in a minute.",
      ),
      (
        graphError(503),
        "Couldn't send. Microsoft 365 is busy, so try again in a minute.",
      ),
      (
        graphError(403, 'ErrorAccessDenied'),
        "Couldn't send. Your organization doesn't allow it.",
      ),
      (
        graphError(403, 'ErrorQuotaExceeded'),
        "Couldn't send. Your mailbox is full.",
      ),
      (
        graphError(400, 'ErrorInvalidRecipients'),
        "Couldn't send: ${graphError(400, 'ErrorInvalidRecipients')}",
      ),
    ]) {
      testWidgets('a send that fails with $error reads "$message"', (
        tester,
      ) async {
        onSend = (_) async => throw error;
        await pumpWidget(tester, composer());
        await type(tester, field('To'), 'ada@example.com');
        await type(tester, body, 'hello');
        await tapSend(tester);
        expect(find.text(message), findsOneWidget);
      });
    }

    testWidgets('shows a spinner while sending', (tester) async {
      final done = Completer<void>();
      onSend = (_) => done.future;
      await pumpWidget(tester, composer());
      await type(tester, field('To'), 'ada@example.com');
      await type(tester, body, 'hello');
      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Send'), findsNothing);
      done.complete();
      await tester.pumpAndSettle();
      expect(find.text('Send'), findsOneWidget);
    });
  });

  group('replies and forwards', () {
    const context = ComposerContext(
      senderName: 'Ada Lovelace',
      senderAddress: 'ada@example.com',
      subject: 'Numbers',
      othersCount: 2,
    );

    testWidgets('an email reply opens in email mode with reply-all wording', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        composer(intent: const ReplyEmail('e1'), context: context),
      );
      expect(
        find.text('Replying to Ada Lovelace and 2 others'),
        findsOneWidget,
      );
      expect(field('To'), findsNothing);

      await type(tester, body, 'thanks');
      await tapSend(tester);
      final result = sent.single;
      expect(result.mode, ComposerMode.email);
      expect(result.to, isEmpty);
      expect((result.intent as ReplyEmail).emailId, 'e1');
    });

    testWidgets('an email reply switched to chat goes to the sender', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        composer(intent: const ReplyEmail('e1'), context: context),
      );
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      expect(find.text('New Teams chat with Ada Lovelace'), findsOneWidget);
      await type(tester, body, 'thanks');
      await tapSend(tester);
      final result = sent.single;
      expect(result.mode, ComposerMode.chat);
      expect((result.intent as EmailToChat).emailId, 'e1');
      expect(result.to, ['ada@example.com']);
      expect(result.body, 'Re: Numbers\n\nthanks');
    });

    testWidgets('a reply needs a message', (tester) async {
      await pumpWidget(
        tester,
        composer(intent: const ReplyEmail('e1'), context: context),
      );
      await tapSend(tester);
      expect(find.text('Add a message to send.'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('a chat reply has no channel switch and sends to the chat', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        composer(
          intent: const ReplyChat('c1'),
          context: const ComposerContext(senderName: 'Ada'),
        ),
      );
      expect(find.text('Email'), findsNothing);
      expect(find.text('Replying in chat with Ada'), findsOneWidget);
      await type(tester, body, 'ok');
      await tapSend(tester);
      expect((sent.single.intent as ReplyChat).chatId, 'c1');
      expect(sent.single.mode, ComposerMode.chat);
    });

    testWidgets('a forward is email-only with To and an optional note', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        composer(intent: const Forward('e1'), context: context),
      );
      expect(find.text('Forwarding: Numbers'), findsOneWidget);
      expect(find.text('Chat'), findsNothing);
      expect(find.byTooltip('Attach'), findsOneWidget);
      await type(tester, field('To'), 'cy@example.com');
      await tapSend(tester);
      final result = sent.single;
      expect(result.mode, ComposerMode.email);
      expect((result.intent as Forward).emailId, 'e1');
      expect(result.to, ['cy@example.com']);
      expect(result.body, '');
    });
  });
}
