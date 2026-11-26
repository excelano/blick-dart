// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/preview/chat_preview.dart';
import 'package:blick_desktop/ui/preview/email_body_view.dart';
import 'package:blick_desktop/ui/preview/email_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../summary/summary_test_support.dart';

const _quotedPlain =
    'Thanks, will do.\n\n'
    'On Mon, Nov 23, 2026 at 9:00 AM Ada Lovelace <ada@example.com> wrote:\n'
    '> Please review the numbers.\n> Ada';

const _html =
    '<p>Hello from HTML</p>'
    '<img src="https://tracker.example/logo.png" width="120" height="60">'
    '<img src="https://tracker.example/pixel.png" width="1" height="1">';

Email _email({List<Recipient> to = const [], List<Recipient> cc = const []}) =>
    Email(
      id: 'e1',
      subject: 'Quarterly numbers',
      from: 'Grace Hopper',
      fromAddress: 'grace@example.com',
      preview: '',
      received: testNow,
      toRecipients: to,
      ccRecipients: cc,
    );

Widget _emailPreview({
  required EmailContent content,
  Email? email,
  List<String>? log,
}) => SizedBox(
  height: 700,
  child: EmailPreview(
    email: email ?? _email(),
    loadContent: () async => content,
    userAddress: 'me@example.com',
    now: testNow,
    onMarkUnread: () => log?.add('unread'),
    onReply: () => log?.add('reply'),
    onForward: () => log?.add('forward'),
    onArchive: () {},
    onMove: () {},
    onDelete: () {},
    onRemind: (_) {},
    onCancelReminder: () {},
    onOpenAttachment: (_) async {},
    onSaveAttachment: (_) async {},
    onOpenLink: (_) {},
    onRsvp: (_) {},
  ),
);

List<DecorationImage> _decorationImages(WidgetTester tester) => [
  for (final box in tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)))
    if (box.decoration case BoxDecoration(:final image?)) image,
];

void main() {
  group('EmailPreview', () {
    testWidgets('shows cleaned text by default with quoted text collapsed', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        _emailPreview(content: const EmailContent(plainText: _quotedPlain)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thanks, will do.'), findsOneWidget);
      expect(find.textContaining('Please review the numbers'), findsNothing);

      await tester.tap(find.text('Show quoted text'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Please review the numbers'), findsOneWidget);
      expect(find.text('Hide quoted text'), findsOneWidget);
    });

    testWidgets('has no mode toggle for a message without HTML', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        _emailPreview(content: const EmailContent(plainText: 'Hi')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Web View'), findsNothing);
    });

    testWidgets('toggles to the HTML view and back', (tester) async {
      await pumpWidget(
        tester,
        _emailPreview(content: const EmailContent(html: _html)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Web View'), findsOneWidget);

      await tester.tap(find.text('Web View'));
      await tester.pumpAndSettle();
      expect(find.text('Text'), findsOneWidget);
      expect(find.text('Load images'), findsOneWidget);

      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      expect(find.text('Web View'), findsOneWidget);
    });

    testWidgets('blocks remote images until Load images, never pixels', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        _emailPreview(content: const EmailContent(html: _html)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Web View'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNothing);

      await tester.tap(find.text('Load images'));
      await tester.pumpAndSettle();
      expect(find.text('Images loaded'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });

    for (final (name, html) in [
      (
        'css background-image',
        '<div style="background-image:url(https://t.example/bg.png);'
            'width:50px;height:50px">x</div>',
      ),
      (
        'css background shorthand',
        '<div style="background: #fff url(\'https://t.example/bg.png\')">x</div>',
      ),
      (
        'protocol-relative src',
        '<img src="//t.example/p.png" width="50" height="50">',
      ),
      (
        'odd-case scheme',
        '<img src="HTTPS://t.example/p.png" width="50" height="50">',
      ),
    ]) {
      testWidgets('blocks $name until Load images', (tester) async {
        await pumpWidget(
          tester,
          _emailPreview(content: EmailContent(html: html)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Web View'));
        await tester.pumpAndSettle();
        expect(find.byType(Image), findsNothing);
        expect(_decorationImages(tester), isEmpty);
      });
    }

    testWidgets('after Load images a background and an https img load', (
      tester,
    ) async {
      final onError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exception is! NetworkImageLoadException) {
          onError?.call(details);
        }
      };
      addTearDown(() => FlutterError.onError = onError);
      await pumpWidget(
        tester,
        _emailPreview(
          content: const EmailContent(
            html:
                '<div style="background-image:url(https://t.example/bg.png);'
                'width:50px;height:50px">x</div>'
                '<img src="HTTPS://t.example/p.png" width="50" height="50">',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Web View'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load images'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(_decorationImages(tester), hasLength(1));
    });

    test('the factory yields a network provider only when allowed', () {
      expect(
        EmailImageFactory(allowRemoteImages: true)
            .imageProviderFromNetwork('HTTPS://t.example/p.png'),
        isA<NetworkImage>(),
      );
      final blocked = EmailImageFactory(allowRemoteImages: false);
      expect(
        blocked.imageProviderFromNetwork('https://t.example/p.png'),
        isNull,
      );
      expect(blocked.imageProviderFromFileUri('file:///tmp/x.png'), isNull);
    });

    testWidgets('renders cid images from the message parts', (tester) async {
      final png = Uint8List.fromList(_onePixelPng);
      await pumpWidget(
        tester,
        _emailPreview(
          content: EmailContent(
            html: '<p>Logo</p><img src="cid:logo@x" width="40" height="40">',
            parts: [
              EmailPart(
                filename: 'logo.png',
                mimeType: 'image/png',
                contentId: '<logo@x>',
                disposition: Disposition.inline,
                data: png,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Web View'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('also-to line leaves the signed-in user out', (tester) async {
      await pumpWidget(
        tester,
        _emailPreview(
          content: const EmailContent(plainText: 'Hi'),
          email: _email(
            to: const [
              Recipient(name: 'Me', address: 'ME@example.com'),
              Recipient(name: 'Alice', address: 'alice@example.com'),
              Recipient(name: 'Bob', address: 'bob@example.com'),
            ],
            cc: const [Recipient(name: 'Carol', address: 'carol@example.com')],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('also to: Alice, Bob +1'), findsOneWidget);

      await tester.tap(find.text('also to: Alice, Bob +1'));
      await tester.pumpAndSettle();
      expect(find.text('to: Alice, Bob'), findsOneWidget);
      expect(find.text('cc: Carol'), findsOneWidget);
    });

    testWidgets('hides the also-to line when only the user is on it', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        _emailPreview(
          content: const EmailContent(plainText: 'Hi'),
          email: _email(
            to: const [Recipient(name: 'Me', address: 'me@example.com')],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('also to'), findsNothing);
    });

    testWidgets('lists real attachments and reports a failed open', (
      tester,
    ) async {
      var opened = 0;
      await pumpWidget(
        tester,
        SizedBox(
          height: 700,
          child: EmailPreview(
            email: _email(),
            loadContent: () async => const EmailContent(
              plainText: 'See attached',
              parts: [
                EmailPart(
                  filename: 'report.pdf',
                  mimeType: 'application/pdf',
                  disposition: Disposition.attachment,
                  sourceId: 'a1',
                ),
              ],
            ),
            userAddress: 'me@example.com',
            now: testNow,
            onMarkUnread: () {},
            onReply: () {},
            onForward: () {},
            onArchive: () {},
            onMove: () {},
            onDelete: () {},
            onRemind: (_) {},
            onCancelReminder: () {},
            onOpenAttachment: (_) async {
              opened++;
              throw StateError('no bytes');
            },
            onSaveAttachment: (_) async {},
            onOpenLink: (_) {},
            onRsvp: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('report.pdf'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(find.text("Couldn't open report.pdf."), findsOneWidget);
    });

    testWidgets('reply, forward and mark unread call back', (tester) async {
      final log = <String>[];
      await pumpWidget(
        tester,
        _emailPreview(
          content: const EmailContent(plainText: 'Hi'),
          log: log,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mark unread'));
      await tester.tap(find.byTooltip('Forward'));
      await tester.tap(find.text('Reply'));
      expect(log, ['unread', 'forward', 'reply']);
    });

    testWidgets('an invite without a matching meeting says Removed', (
      tester,
    ) async {
      final email = Email(
        id: 'e2',
        subject: 'Planning',
        from: 'Ada',
        fromAddress: 'ada@example.com',
        preview: '',
        received: testNow,
        meetingMessageType: 'meetingRequest',
        meetingStart: testNow.add(const Duration(hours: 2)),
        meetingEnd: testNow.add(const Duration(hours: 3)),
      );
      await pumpWidget(
        tester,
        _emailPreview(
          content: const EmailContent(plainText: ''),
          email: email,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Removed'), findsOneWidget);
      expect(find.text('(no message body)'), findsNothing);
    });
  });

  group('ChatPreview', () {
    ChatMessage chat({String? chatId = 'c1'}) => ChatMessage(
      chatId: chatId,
      topic: 'Launch',
      from: 'Ada',
      preview: 'Last message',
      sent: testNow,
      otherParticipants: const ['Bob'],
      webUrl: 'https://teams.example/chat',
    );

    ChatThreadMessage message(
      String id,
      String from,
      String body, {
      bool mine = false,
      bool image = false,
      bool file = false,
    }) => ChatThreadMessage(
      id: id,
      from: from,
      isFromMe: mine,
      body: body,
      sent: testNow,
      hasImage: image,
      hasFile: file,
    );

    Widget preview(
      ChatThread thread, {
      List<String>? log,
      ChatMessage? message,
    }) => SizedBox(
      height: 600,
      child: ChatPreview(
        chat: message ?? chat(),
        loadThread: () async => thread,
        now: testNow,
        onReply: () => log?.add('reply'),
        onMarkUnread: () => log?.add('unread'),
        onOpenInTeams: () => log?.add('teams'),
      ),
    );

    testWidgets('shows the transcript in order, mine on the right', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        preview(
          ChatThread(
            hasMore: false,
            messages: [
              message('1', 'Me', 'my anchor', mine: true),
              message('2', 'Ada', 'first reply'),
              message('3', 'Ada', 'second reply'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final anchor = tester.getTopLeft(find.text('my anchor')).dy;
      final first = tester.getTopLeft(find.text('first reply')).dy;
      final second = tester.getTopLeft(find.text('second reply')).dy;
      expect(anchor < first && first < second, isTrue);
      expect(
        tester.getTopLeft(find.text('my anchor')).dx >
            tester.getTopLeft(find.text('first reply')).dx,
        isTrue,
      );
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('Earlier messages are in Teams'), findsNothing);
    });

    testWidgets('links to Teams when the transcript is truncated', (
      tester,
    ) async {
      final log = <String>[];
      await pumpWidget(
        tester,
        preview(
          ChatThread(hasMore: true, messages: [message('1', 'Ada', 'hi')]),
          log: log,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earlier messages are in Teams'));
      expect(log, ['teams']);
    });

    testWidgets('captions content the text view cannot show', (tester) async {
      await pumpWidget(
        tester,
        preview(
          ChatThread(
            hasMore: false,
            messages: [
              message('1', 'Ada', '', image: true),
              message('2', 'Bob', 'see file', file: true),
              message('3', 'Cy', '', image: true, file: true),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Image not shown'), findsOneWidget);
      expect(find.text('Attachment not shown'), findsOneWidget);
      expect(find.text('Image and attachment not shown'), findsOneWidget);
      expect(find.text('(no message text)'), findsNothing);
    });

    testWidgets('falls back to the last message when the load fails', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        SizedBox(
          height: 600,
          child: ChatPreview(
            chat: chat(),
            loadThread: () async => throw StateError('offline'),
            now: testNow,
            onReply: () {},
            onMarkUnread: () {},
            onOpenInTeams: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Last message'), findsOneWidget);
      expect(find.text('Loading earlier messages…'), findsNothing);
    });

    testWidgets('reply and mark unread need a chat id', (tester) async {
      final log = <String>[];
      await pumpWidget(
        tester,
        preview(const ChatThread(messages: [], hasMore: false), log: log),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply'));
      await tester.tap(find.byTooltip('Mark unread'));
      expect(log, ['reply', 'unread']);

      await pumpWidget(
        tester,
        preview(
          const ChatThread(messages: [], hasMore: false),
          message: chat(chatId: null),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mark unread'), findsNothing);
    });
  });
}

const _onePixelPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xFF, 0xFF, 0x3F,
  0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7, 0x35, 0x81, 0x84, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
