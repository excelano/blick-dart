// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'support.dart';

const _select = 'id,topic,webUrl,lastMessagePreview,viewpoint';

void main() {
  tzdata.initializeTimeZones();
  final log = <http.Request>[];
  setUp(log.clear);

  Future<http.Response> route(http.Request request) async {
    final path = request.url.path;
    if (path == '/v1.0/me') {
      return jsonResponse({'id': 'u-me', 'mail': 'me@contoso.com'});
    }
    if (path == '/v1.0/me/chats') return fixtureResponse('chats.json');
    if (path.endsWith('/messages')) {
      return fixtureResponse('chat_messages.json');
    }
    return http.Response('', 204);
  }

  Future<GraphApi> signedIn({DateTime? now}) async {
    final api = apiFor(
      route,
      log: log,
      now: now,
      token: tokenWithTenant('tenant-1'),
    );
    await api.fetchUserId();
    log.clear();
    return api;
  }

  group('unreadChats', () {
    test('asks for 50 chats with the preview and members expanded', () async {
      final api = await signedIn();
      await api.unreadChats();
      expect(log.single.url.path, '/v1.0/me/chats');
      expect(log.single.url.queryParameters, {
        r'$select': _select,
        r'$expand': 'lastMessagePreview,members',
        r'$top': '50',
      });
    });

    test('keeps unread, displayable chats however old', () async {
      final api = await signedIn();
      final chats = await api.unreadChats();
      expect(chats.map((c) => c.chatId), ['c1', 'c5']);
      expect(chats.every((c) => !c.isRead), isTrue);
    });

    test(
      'maps the row and leaves out the user, the sender and unnamed members',
      () async {
        final api = await signedIn();
        final c1 = (await api.unreadChats()).first;
        expect(c1.topic, 'Project');
        expect(c1.from, 'Ann');
        expect(c1.preview, 'Hello & welcome');
        expect(c1.sent, DateTime.utc(2026, 11, 26, 10));
        expect(c1.otherParticipants, ['Bo']);
        expect(c1.webUrl, 'https://teams.microsoft.com/l/chat/c1');
      },
    );
  });

  test(
    'chatPartners reads the members with an address, newest chat first',
    () async {
      Map<String, Object?> chat(
        String sent,
        List<Map<String, Object?>> members,
      ) => {
        'id': sent,
        'lastMessagePreview': {'createdDateTime': sent},
        'members': members,
      };
      final api = apiFor(
        (_) async => jsonResponse({
          'value': [
            chat('2026-11-25T10:00:00Z', [
              {'displayName': 'Bo', 'email': 'bo@contoso.com'},
            ]),
            chat('2026-11-26T10:00:00Z', [
              {'displayName': 'Ann', 'email': 'ann@contoso.com'},
              {'displayName': 'Guest', 'email': null},
            ]),
          ],
        }),
        log: log,
      );
      expect(await api.chatPartners(), const [
        AddressBookEntry(name: 'Ann', address: 'ann@contoso.com'),
        AddressBookEntry(name: 'Bo', address: 'bo@contoso.com'),
      ]);
      expect(log.single.url.path, '/v1.0/me/chats');
      expect(
        log.single.url.queryParameters[r'$expand'],
        'lastMessagePreview,members',
      );
    },
  );

  group('recentChatsPage', () {
    test(
      'lists read and unread chats newest first with the read state',
      () async {
        final api = await signedIn();
        final page = await api.recentChatsPage(null);
        expect(page.chats.map((c) => '${c.chatId}:${c.isRead}'), [
          'c2:true',
          'c1:false',
          'c5:false',
        ]);
        expect(
          page.nextLink,
          Uri.parse(
            'https://graph.microsoft.com/v1.0/me/chats?\$skiptoken=abc',
          ),
        );
      },
    );

    test('follows a next link', () async {
      final api = await signedIn();
      await api.recentChatsPage(
        Uri.parse('https://graph.microsoft.com/v1.0/me/chats?\$skiptoken=abc'),
      );
      expect(log.single.url.queryParameters, {r'$skiptoken': 'abc'});
    });

    test('refuses a link outside Graph', () async {
      final api = await signedIn();
      expect(
        api.recentChatsPage(Uri.parse('https://evil.example/me/chats')),
        throwsArgumentError,
      );
    });

    test('recentChats is the first page', () async {
      final api = await signedIn();
      expect((await api.recentChats()).length, 3);
    });
  });

  test(
    'idsOfReadChatsToday lists chats read since their last message today',
    () async {
      final api = await signedIn(now: tz.TZDateTime(tz.UTC, 2026, 11, 26, 14));
      expect(await api.idsOfReadChatsToday(), ['c2']);
      expect(log.single.url.queryParameters, {
        r'$select': 'id,lastMessagePreview,viewpoint',
        r'$expand': 'lastMessagePreview',
        r'$top': '50',
      });
    },
  );

  group('fetchChatThread', () {
    test('walks back to my last message, oldest first', () async {
      final api = await signedIn();
      final thread = await api.fetchChatThread('c1');
      expect(log.single.url.path, '/v1.0/chats/c1/messages');
      expect(log.single.url.queryParameters, {r'$top': '50'});
      expect(thread.messages.map((m) => m.id), ['t1', 't2', 't3']);
      expect(thread.messages.map((m) => m.isFromMe), [true, false, false]);
      expect(thread.hasMore, isFalse);
    });

    test('flags images and files the text does not show', () async {
      final api = await signedIn();
      final [mine, file, image] = (await api.fetchChatThread('c1')).messages;
      expect([mine.hasImage, mine.hasFile], [false, false]);
      expect([file.hasImage, file.hasFile], [false, true]);
      expect([image.hasImage, image.hasFile], [true, false]);
      expect(image.body, 'Newest');
      expect(image.from, 'Ann');
    });

    test('the cap truncates the run and sets hasMore', () async {
      final api = await signedIn();
      final thread = await api.fetchChatThread('c1', cap: 2);
      expect(thread.messages.map((m) => m.id), ['t2', 't3']);
      expect(thread.hasMore, isTrue);
    });
  });

  test('sendChatMessage posts a text body', () async {
    final api = await signedIn();
    await api.sendChatMessage('c1', 'hello');
    expect(log.single.method, 'POST');
    expect(log.single.url.path, '/v1.0/me/chats/c1/messages');
    expect(bodyOf(log.single), {
      'body': {'contentType': 'text', 'content': 'hello'},
    });
  });

  group('createChat', () {
    test('two members make a one-on-one chat', () async {
      final api = apiFor(
        (_) async => jsonResponse({'id': 'new-chat'}, 201),
        log: log,
      );
      expect(await api.createChat(['u-me', 'ann@contoso.com']), 'new-chat');
      expect(log.single.url.path, '/v1.0/chats');
      expect(bodyOf(log.single), {
        'chatType': 'oneOnOne',
        'members': [
          {
            '@odata.type': '#microsoft.graph.aadUserConversationMember',
            'roles': ['owner'],
            'user@odata.bind': "https://graph.microsoft.com/v1.0/users('u-me')",
          },
          {
            '@odata.type': '#microsoft.graph.aadUserConversationMember',
            'roles': ['owner'],
            'user@odata.bind':
                "https://graph.microsoft.com/v1.0/users('ann@contoso.com')",
          },
        ],
      });
    });

    test('three or more make a group', () async {
      final api = apiFor((_) async => jsonResponse({'id': 'g'}, 201), log: log);
      await api.createChat(['a', 'b', 'c']);
      expect(bodyOf(log.single)['chatType'], 'group');
    });
  });

  group('read marks', () {
    test('markChatRead sends the user id and tenant id', () async {
      final api = await signedIn();
      await api.markChatRead('c1');
      expect(log.single.method, 'POST');
      expect(log.single.url.path, '/v1.0/chats/c1/markChatReadForUser');
      expect(bodyOf(log.single), {
        'user': {'id': 'u-me', 'tenantId': 'tenant-1'},
      });
    });

    test('markChatUnread sends the same identity and no read time', () async {
      final api = await signedIn();
      await api.markChatUnread('c1');
      expect(log.single.url.path, '/v1.0/chats/c1/markChatUnreadForUser');
      expect(bodyOf(log.single), {
        'user': {'id': 'u-me', 'tenantId': 'tenant-1'},
      });
    });

    test('without the identity they refuse to send', () async {
      final api = apiFor(route, log: log);
      expect(api.markChatRead('c1'), throwsStateError);
      expect(log, isEmpty);
    });
  });
}
