// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:typed_data';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'support.dart';

const _select =
    'id,subject,from,toRecipients,ccRecipients,bodyPreview,receivedDateTime,'
    'isRead,flag,inferenceClassification,internetMessageHeaders,'
    'microsoft.graph.eventMessage/meetingMessageType,'
    'microsoft.graph.eventMessage/startDateTime,'
    'microsoft.graph.eventMessage/endDateTime,'
    'microsoft.graph.eventMessage/isAllDay';

void main() {
  tzdata.initializeTimeZones();
  final log = <http.Request>[];
  setUp(log.clear);

  test('sentRecipients reads To and Cc of the newest sent mail', () async {
    Map<String, Object> to(String name) => {
      'emailAddress': {'name': name, 'address': '$name@x.com'},
    };
    final api = apiFor(
      (_) async => jsonResponse({
        'value': [
          {
            'toRecipients': [to('ann')],
            'ccRecipients': [to('bo')],
          },
          {
            'toRecipients': [to('ann')],
            'ccRecipients': <Object>[],
          },
        ],
      }),
      log: log,
    );
    final people = await api.sentRecipients();
    expect(people.map((p) => p.address), [
      'ann@x.com',
      'bo@x.com',
      'ann@x.com',
    ]);
    expect(log.single.url.path, '/v1.0/me/mailFolders/sentitems/messages');
    expect(log.single.url.queryParameters, {
      r'$orderby': 'sentDateTime desc',
      r'$top': '100',
      r'$select': 'toRecipients,ccRecipients',
    });
  });

  group('unreadEmails', () {
    test('filters the inbox with the advanced-query header', () async {
      final api = apiFor(
        (_) async => fixtureResponse('messages.json'),
        log: log,
      );
      await api.unreadEmails();
      expect(log.single.url.path, '/v1.0/me/mailFolders/inbox/messages');
      expect(log.single.headers['ConsistencyLevel'], 'eventual');
      expect(log.single.url.queryParameters, {
        r'$filter': 'isRead eq false',
        r'$orderby': 'receivedDateTime desc',
        r'$top': '20',
        r'$count': 'true',
        r'$select': _select,
      });
    });

    test('maps messages and reads the total count', () async {
      final api = apiFor((_) async => fixtureResponse('messages.json'));
      final result = await api.unreadEmails(top: 5);
      expect(result.totalCount, 37);
      expect(result.emails.map((e) => e.id), ['m1', 'm2', 'm3']);

      final report = result.emails[0];
      expect(report.subject, 'Weekly report');
      expect(report.from, 'Dana');
      expect(report.fromAddress, 'dana@contoso.com');
      expect(report.preview, 'Numbers are attached.');
      expect(report.received, DateTime.utc(2026, 11, 26, 14, 3, 9, 123));
      expect(report.isRead, isFalse);
      expect(report.isFlagged, isTrue);
      expect(report.inferenceClassification, 'focused');
      expect(report.isMailingList, isTrue);
      expect(report.toRecipients, [
        const Recipient(name: 'Me', address: 'me@contoso.com'),
      ]);
      expect(report.ccRecipients.single.displayName, 'lee@contoso.com');

      final invite = result.emails[1];
      expect(invite.isInvite, isTrue);
      expect(invite.isRead, isTrue);
      expect(invite.isFlagged, isFalse);
      expect(invite.isMailingList, isFalse);
      expect(invite.meetingStart, DateTime.utc(2026, 11, 27, 15));
      expect(invite.meetingEnd, DateTime.utc(2026, 11, 27, 16));
    });

    test('an all-day invitation keeps its date', () async {
      for (final zone in ['America/Chicago', 'Asia/Tokyo']) {
        final location = tz.getLocation(zone);
        final api = apiFor(
          (_) async => jsonResponse({
            '@odata.count': 1,
            'value': [
              {
                'id': 'm1',
                'subject': 'Holiday',
                'receivedDateTime': '2026-11-20T12:00:00Z',
                'meetingMessageType': 'meetingRequest',
                'startDateTime': {
                  'dateTime': '2026-11-26T00:00:00.0000000',
                  'timeZone': 'UTC',
                },
                'endDateTime': {
                  'dateTime': '2026-11-27T00:00:00.0000000',
                  'timeZone': 'UTC',
                },
                'isAllDay': true,
              },
            ],
          }),
          now: tz.TZDateTime(location, 2026, 11, 20, 9),
        );
        final invite = (await api.unreadEmails()).emails.single;
        expect(invite.meetingIsAllDay, isTrue);
        expect(invite.meetingStart, tz.TZDateTime(location, 2026, 11, 26));
        expect(invite.meetingEnd, tz.TZDateTime(location, 2026, 11, 27));
      }
    });

    test(
      'a draft without a sender decodes, and a bad date is skipped',
      () async {
        final api = apiFor((_) async => fixtureResponse('messages.json'));
        final draft = (await api.unreadEmails()).emails[2];
        expect(draft.from, '');
        expect(draft.fromAddress, '');
        expect(draft.isRead, isFalse);
      },
    );

    test('the count falls back to the page size', () async {
      final api = apiFor((_) async => jsonResponse({'value': []}));
      expect((await api.unreadEmails()).totalCount, 0);
    });
  });

  test('searchEmails quotes the phrase and drops embedded quotes', () async {
    final api = apiFor((_) async => fixtureResponse('messages.json'), log: log);
    await api.searchEmails('say "hi" now');
    expect(log.single.url.path, '/v1.0/me/messages');
    expect(log.single.url.queryParameters, {
      r'$search': '"say  hi  now"',
      r'$top': '25',
      r'$select': _select,
    });
  });

  group('recentInbox', () {
    test('has no filter without a cursor', () async {
      final api = apiFor(
        (_) async => fixtureResponse('messages.json'),
        log: log,
      );
      await api.recentInbox();
      expect(log.single.url.path, '/v1.0/me/mailFolders/inbox/messages');
      expect(log.single.url.queryParameters, {
        r'$orderby': 'receivedDateTime desc',
        r'$top': '50',
        r'$select': _select,
      });
    });

    test('pages back from a date', () async {
      final api = apiFor(
        (_) async => fixtureResponse('messages.json'),
        log: log,
      );
      await api.recentInbox(
        before: DateTime.utc(2026, 11, 26, 9, 5, 3, 700),
        top: 10,
      );
      expect(
        log.single.url.queryParameters[r'$filter'],
        'receivedDateTime lt 2026-11-26T09:05:03Z',
      );
      expect(log.single.url.queryParameters[r'$top'], '10');
    });
  });

  test('moveMessage posts the destination and returns the new id', () async {
    final api = apiFor(
      (_) async => jsonResponse({'id': 'new-id'}, 201),
      log: log,
    );
    expect(await api.moveMessage('m1', WellKnownFolder.archive), 'new-id');
    expect(log.single.method, 'POST');
    expect(log.single.url.path, '/v1.0/me/messages/m1/move');
    expect(bodyOf(log.single), {'destinationId': 'archive'});
  });

  test('fetchMailFolders flattens two levels, each sorted by name', () async {
    final api = apiFor(
      (_) async => fixtureResponse('mail_folders.json'),
      log: log,
    );
    final folders = await api.fetchMailFolders();
    expect(log.single.url.path, '/v1.0/me/mailFolders');
    expect(log.single.url.queryParameters, {
      r'$top': '100',
      r'$select': 'id,displayName',
      r'$expand': r'childFolders($select=id,displayName;$top=100)',
    });
    expect(folders.map((f) => '${f.depth}:${f.displayName}'), [
      '0:Alpha',
      '0:Beta',
      '1:Alpha kid',
      '1:Zed',
      '0:Inbox',
    ]);
  });

  group('single message changes', () {
    final cases =
        <String, (Future<void> Function(GraphApi), Map<String, Object>)>{
          'markEmailRead': ((api) => api.markEmailRead('m1'), {'isRead': true}),
          'markEmailUnread': (
            (api) => api.markEmailUnread('m1'),
            {'isRead': false},
          ),
          'flagEmail': (
            (api) => api.flagEmail('m1'),
            {
              'flag': {'flagStatus': 'flagged'},
            },
          ),
          'unflagEmail': (
            (api) => api.unflagEmail('m1'),
            {
              'flag': {'flagStatus': 'notFlagged'},
            },
          ),
        };
    for (final MapEntry(key: name, value: (call, body)) in cases.entries) {
      test('$name patches the message', () async {
        final api = apiFor((_) async => jsonResponse({}), log: log);
        await call(api);
        expect(log.single.method, 'PATCH');
        expect(log.single.url.path, '/v1.0/me/messages/m1');
        expect(bodyOf(log.single), body);
      });
    }
  });

  group('id lists', () {
    test('read emails received today use the local day', () async {
      final now = tz.TZDateTime(tz.UTC, 2026, 11, 26, 14);
      final api = apiFor(
        (_) async => jsonResponse({
          'value': [
            {'id': 'a'},
            {'id': 'b'},
          ],
        }),
        log: log,
        now: now,
      );
      expect(await api.idsOfReadEmailsReceivedToday(), ['a', 'b']);
      expect(log.single.url.path, '/v1.0/me/mailFolders/inbox/messages');
      expect(log.single.url.queryParameters, {
        r'$filter':
            'isRead eq true and receivedDateTime ge 2026-11-26T00:00:00Z '
            'and receivedDateTime lt 2026-11-27T00:00:00Z',
        r'$top': '200',
        r'$select': 'id',
      });
    });

    test('read flagged emails', () async {
      final api = apiFor(
        (_) async => jsonResponse({
          'value': [
            {'id': 'f'},
          ],
        }),
        log: log,
      );
      expect(await api.idsOfReadFlaggedEmails(), ['f']);
      expect(log.single.url.queryParameters, {
        r'$filter': "isRead eq true and flag/flagStatus eq 'flagged'",
        r'$top': '200',
        r'$select': 'id',
      });
    });
  });

  group('batches', () {
    Future<http.Response> answer(
      http.Request request, {
      Set<String> failing = const {},
    }) async {
      final requests = bodyOf(request)['requests'] as List;
      return jsonResponse({
        'responses': [
          for (final item in requests)
            {
              'id': item['id'],
              'status': failing.contains(item['url']) ? 429 : 200,
            },
        ],
      });
    }

    test('markRead sends one PATCH sub-request per id', () async {
      final api = apiFor((r) => answer(r), log: log);
      expect(await api.batchMarkRead(['a', 'b']), isEmpty);
      expect(log.single.url.path, r'/v1.0/$batch');
      expect(bodyOf(log.single)['requests'], [
        {
          'id': '0',
          'method': 'PATCH',
          'url': '/me/messages/a',
          'headers': {'Content-Type': 'application/json'},
          'body': {'isRead': true},
        },
        {
          'id': '1',
          'method': 'PATCH',
          'url': '/me/messages/b',
          'headers': {'Content-Type': 'application/json'},
          'body': {'isRead': true},
        },
      ]);
    });

    test('a partial failure returns only the failed ids', () async {
      final api = apiFor(
        (r) => answer(r, failing: {'/me/messages/b', '/me/messages/d'}),
      );
      expect(await api.batchMarkRead(['a', 'b', 'c', 'd']), {'b', 'd'});
    });

    test(
      'forty-five ids go out in three batches, failures mapped across chunks',
      () async {
        final ids = [for (var i = 0; i < 45; i++) 'id$i'];
        final api = apiFor(
          (r) => answer(r, failing: {'/me/messages/id3', '/me/messages/id44'}),
          log: log,
        );
        expect(await api.batchMarkUnread(ids), {'id3', 'id44'});
        expect(log, hasLength(3));
        expect(log.map((r) => (bodyOf(r)['requests'] as List).length), [
          20,
          20,
          5,
        ]);
        expect(bodyOf(log.first)['requests'][0]['body'], {'isRead': false});
      },
    );

    test('setFlagged patches the flag status', () async {
      final api = apiFor((r) => answer(r), log: log);
      await api.batchSetFlagged(['a'], flagged: false);
      expect(bodyOf(log.single)['requests'][0]['body'], {
        'flag': {'flagStatus': 'notFlagged'},
      });
    });

    test('no ids sends nothing', () async {
      final api = apiFor((r) => answer(r), log: log);
      expect(await api.batchMarkRead([]), isEmpty);
      expect(log, isEmpty);
    });
  });

  group('fetchEmailContent', () {
    Future<http.Response> handler(http.Request request) async {
      final path = request.url.path;
      if (path.endsWith('/attachments/a1')) {
        return jsonResponse({
          'contentBytes': base64Encode([1, 2, 3]),
        });
      }
      if (path.endsWith('/attachments/a3')) return http.Response('{}', 404);
      if (path.endsWith('/attachments')) {
        return fixtureResponse('attachments.json');
      }
      return jsonResponse({
        'body': {'contentType': 'html', 'content': '<p>Hi</p>'},
      });
    }

    test('asks for the HTML body, then attachment metadata', () async {
      final api = apiFor(handler, log: log);
      await api.fetchEmailContent('m1');
      expect(log[0].url.path, '/v1.0/me/messages/m1');
      expect(log[0].url.queryParameters, {r'$select': 'body'});
      expect(log[0].headers['Prefer'], 'outlook.body-content-type="html"');
      expect(log[1].url.path, '/v1.0/me/messages/m1/attachments');
      expect(log[1].url.queryParameters, {
        r'$select':
            'id,name,contentType,size,isInline,'
            'microsoft.graph.fileAttachment/contentId',
      });
    });

    test(
      'hydrates only inline parts with a content id; a failed pull stays empty',
      () async {
        final api = apiFor(handler, log: log);
        final content = await api.fetchEmailContent('m1');
        expect(content.html, '<p>Hi</p>');
        expect(content.plainText, isNull);
        expect(
          log.map((r) => r.url.path).where((p) => p.contains('/attachments/')),
          unorderedEquals([
            '/v1.0/me/messages/m1/attachments/a1',
            '/v1.0/me/messages/m1/attachments/a3',
          ]),
        );
        final [logo, report, broken] = content.parts;
        expect(logo.data, Uint8List.fromList([1, 2, 3]));
        expect(logo.disposition, Disposition.inline);
        expect(logo.contentId, 'logo@x');
        expect(logo.sourceId, 'a1');
        expect(report.data, isNull);
        expect(report.disposition, Disposition.attachment);
        expect(report.mimeType, 'application/pdf');
        expect(broken.data, isNull);
      },
    );

    test('a plain-text body fills plainText', () async {
      final api = apiFor((request) async {
        if (request.url.path.endsWith('/attachments')) {
          return jsonResponse({'value': []});
        }
        return jsonResponse({
          'body': {'contentType': 'text', 'content': 'Hello'},
        });
      });
      final content = await api.fetchEmailContent('m1');
      expect(content.plainText, 'Hello');
      expect(content.html, isNull);
    });

    test('an attachment failure leaves the body intact', () async {
      final api = apiFor((request) async {
        if (request.url.path.endsWith('/attachments')) {
          return http.Response('{}', 500);
        }
        return jsonResponse({
          'body': {'contentType': 'html', 'content': '<p>Hi</p>'},
        });
      });
      final content = await api.fetchEmailContent('m1');
      expect(content.html, '<p>Hi</p>');
      expect(content.parts, isEmpty);
    });

    test('a body failure propagates', () async {
      final api = apiFor((_) async => http.Response('{}', 500));
      expect(api.fetchEmailContent('m1'), throwsA(isA<GraphError>()));
    });
  });

  group('downloadAttachment', () {
    test('decodes contentBytes', () async {
      final api = apiFor(
        (_) async => jsonResponse({
          'contentBytes': base64Encode([9, 8]),
        }),
        log: log,
      );
      expect(await api.downloadAttachment('m1', 'a2'), [9, 8]);
      expect(log.single.url.path, '/v1.0/me/messages/m1/attachments/a2');
      expect(log.single.url.queryParameters, isEmpty);
    });

    test('an attachment without bytes throws', () async {
      final api = apiFor((_) async => jsonResponse({}));
      expect(api.downloadAttachment('m1', 'a2'), throwsStateError);
    });
  });

  group('replyAllToEmail', () {
    Future<http.Response> draftHandler(
      http.Request request,
      String contentType,
    ) async {
      if (request.url.path.endsWith('/createReplyAll')) {
        return jsonResponse({
          'id': 'draft1',
          'body': {'contentType': contentType, 'content': '<p>quoted</p>'},
        }, 201);
      }
      return http.Response('', 202);
    }

    test(
      'prepends an escaped HTML comment with line breaks, then sends',
      () async {
        final api = apiFor((r) => draftHandler(r, 'html'), log: log);
        await api.replyAllToEmail('m1', 'a < b & c\r\nline two');
        expect(log.map((r) => '${r.method} ${r.url.path}'), [
          'POST /v1.0/me/messages/m1/createReplyAll',
          'PATCH /v1.0/me/messages/draft1',
          'POST /v1.0/me/messages/draft1/send',
        ]);
        expect(bodyOf(log[0]), isEmpty);
        expect(bodyOf(log[1]), {
          'body': {
            'contentType': 'html',
            'content': 'a &lt; b &amp; c<br>line two<br><br><p>quoted</p>',
          },
        });
        expect(bodyOf(log[2]), isEmpty);
      },
    );

    test('a plain-text draft keeps literal newlines', () async {
      final api = apiFor((r) => draftHandler(r, 'text'), log: log);
      await api.replyAllToEmail('m1', 'one\ntwo');
      expect(bodyOf(log[1])['body'], {
        'contentType': 'text',
        'content': 'one\ntwo\n\n<p>quoted</p>',
      });
    });

    test('attachments are added before sending', () async {
      final api = apiFor((r) => draftHandler(r, 'html'), log: log);
      await api.replyAllToEmail(
        'm1',
        'ok',
        attachments: [
          OutgoingAttachment(
            name: 'a.txt',
            contentType: 'text/plain',
            bytes: Uint8List.fromList([104, 105]),
          ),
        ],
      );
      expect(log.map((r) => r.url.path), [
        '/v1.0/me/messages/m1/createReplyAll',
        '/v1.0/me/messages/draft1',
        '/v1.0/me/messages/draft1/attachments',
        '/v1.0/me/messages/draft1/send',
      ]);
      expect(bodyOf(log[2]), {
        '@odata.type': '#microsoft.graph.fileAttachment',
        'name': 'a.txt',
        'contentType': 'text/plain',
        'contentBytes': 'aGk=',
      });
    });
  });

  test('sendMail posts the message and keeps a copy in Sent', () async {
    final api = apiFor((_) async => http.Response('', 202), log: log);
    await api.sendMail(
      subject: 'Hello',
      body: 'Body',
      to: ['a@b.c'],
      cc: ['d@e.f'],
      bcc: [],
      attachments: [
        OutgoingAttachment(
          name: 'x.bin',
          contentType: 'application/octet-stream',
          bytes: Uint8List.fromList([0, 1]),
        ),
      ],
    );
    expect(log.single.method, 'POST');
    expect(log.single.url.path, '/v1.0/me/sendMail');
    expect(bodyOf(log.single), {
      'message': {
        'subject': 'Hello',
        'body': {'contentType': 'Text', 'content': 'Body'},
        'toRecipients': [
          {
            'emailAddress': {'address': 'a@b.c'},
          },
        ],
        'ccRecipients': [
          {
            'emailAddress': {'address': 'd@e.f'},
          },
        ],
        'bccRecipients': [],
        'attachments': [
          {
            '@odata.type': '#microsoft.graph.fileAttachment',
            'name': 'x.bin',
            'contentType': 'application/octet-stream',
            'contentBytes': 'AAE=',
          },
        ],
      },
      'saveToSentItems': true,
    });
  });

  group('forwardEmail', () {
    Future<http.Response> handler(http.Request request) async {
      if (request.url.path.endsWith('/createForward')) {
        return jsonResponse({
          'id': 'fwd1',
          'body': {'contentType': 'html', 'content': '<p>orig</p>'},
        }, 201);
      }
      return http.Response('', 202);
    }

    test(
      'creates the draft with recipients, prepends the note, sends',
      () async {
        final api = apiFor(handler, log: log);
        await api.forwardEmail('m1', 'FYI\nsee below', ['a@b.c']);
        expect(log.map((r) => '${r.method} ${r.url.path}'), [
          'POST /v1.0/me/messages/m1/createForward',
          'PATCH /v1.0/me/messages/fwd1',
          'POST /v1.0/me/messages/fwd1/send',
        ]);
        expect(bodyOf(log[0]), {
          'toRecipients': [
            {
              'emailAddress': {'address': 'a@b.c'},
            },
          ],
        });
        expect(
          bodyOf(log[1])['body']['content'],
          'FYI<br>see below<br><br><p>orig</p>',
        );
      },
    );

    test('an empty note leaves the quoted body alone', () async {
      final api = apiFor(handler, log: log);
      await api.forwardEmail('m1', '', ['a@b.c']);
      expect(log.map((r) => r.method), ['POST', 'POST']);
      expect(log.last.url.path, '/v1.0/me/messages/fwd1/send');
    });
  });
}
