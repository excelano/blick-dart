// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'graph_api.dart';

const _attachmentSelect =
    'id,name,contentType,size,isInline,'
    'microsoft.graph.fileAttachment/contentId';

mixin _MailApi on _GraphApiBase {
  /// The newest unread inbox messages, up to [top], with the total unread
  /// count. `$count` needs `ConsistencyLevel: eventual`. `$expand=event` is
  /// avoided: Graph rejects it beside `$filter` and `$count`, and returns
  /// empty stubs for future invitations.
  Future<({List<Email> emails, int totalCount})> unreadEmails({
    int top = 20,
  }) async {
    final page = await _http.get(
      '/me/mailFolders/inbox/messages',
      query: {
        r'$filter': 'isRead eq false',
        r'$orderby': 'receivedDateTime desc',
        r'$top': '$top',
        r'$count': 'true',
        r'$select': _emailSelect,
      },
      headers: {'ConsistencyLevel': 'eventual'},
    );
    final emails = _emailsOf(page);
    return (
      emails: emails,
      totalCount: (page['@odata.count'] as num?)?.toInt() ?? emails.length,
    );
  }

  /// Full-text search across every folder, ranked by relevance because
  /// `$search` cannot be combined with `$orderby`. Embedded double quotes are
  /// dropped, since the query is sent as a quoted KQL phrase.
  Future<List<Email>> searchEmails(String query, {int top = 25}) async {
    final page = await _http.get(
      '/me/messages',
      query: {
        r'$search': '"${query.replaceAll('"', ' ')}"',
        r'$top': '$top',
        r'$select': _emailSelect,
      },
    );
    return _emailsOf(page);
  }

  /// The most recent inbox messages, read and unread, newest first, received
  /// before [before] when given.
  Future<List<Email>> recentInbox({DateTime? before, int top = 50}) async {
    final page = await _http.get(
      '/me/mailFolders/inbox/messages',
      query: {
        r'$orderby': 'receivedDateTime desc',
        r'$top': '$top',
        r'$select': _emailSelect,
        if (before != null)
          r'$filter': 'receivedDateTime lt ${_isoSeconds(before)}',
      },
    );
    return _emailsOf(page);
  }

  /// Everyone the user's newest [top] sent messages went to, To and Cc,
  /// newest message first and once per message.
  Future<List<AddressBookEntry>> sentRecipients({int top = 100}) async {
    final page = await _http.get(
      '/me/mailFolders/sentitems/messages',
      query: {
        r'$orderby': 'sentDateTime desc',
        r'$top': '$top',
        r'$select': 'toRecipients,ccRecipients',
      },
    );
    return [
      for (final message in _items(page))
        for (final recipient in [
          ..._recipients(message['toRecipients']),
          ..._recipients(message['ccRecipients']),
        ])
          AddressBookEntry(name: recipient.name, address: recipient.address),
    ];
  }

  /// Moves a message and returns its new id; Graph re-creates a moved
  /// message, so the caller keeps the id to move it back. [toFolder] is a
  /// folder id or a well-known name.
  Future<String> moveMessage(String id, String toFolder) async {
    final moved = await _http.post('/me/messages/$id/move', {
      'destinationId': toFolder,
    });
    return moved!['id'] as String;
  }

  /// The mail folders, top level plus one generation of children, each level
  /// sorted by name.
  Future<List<MailFolder>> fetchMailFolders() async {
    final page = await _http.get(
      '/me/mailFolders',
      query: {
        r'$top': '100',
        r'$select': 'id,displayName',
        r'$expand': r'childFolders($select=id,displayName;$top=100)',
      },
    );
    int byName(Map<String, dynamic> a, Map<String, dynamic> b) =>
        (a['displayName'] as String).compareTo(b['displayName'] as String);
    final folders = <MailFolder>[];
    for (final parent in _items(page)..sort(byName)) {
      folders.add(_folder(parent, 0));
      final children = [
        for (final child in parent['childFolders'] as List? ?? const [])
          child as Map<String, dynamic>,
      ]..sort(byName);
      folders.addAll(children.map((child) => _folder(child, 1)));
    }
    return folders;
  }

  Future<void> markEmailRead(String id) =>
      _http.patch('/me/messages/$id', {'isRead': true});

  Future<void> markEmailUnread(String id) =>
      _http.patch('/me/messages/$id', {'isRead': false});

  Future<void> flagEmail(String id) => _http.patch('/me/messages/$id', {
    'flag': {'flagStatus': 'flagged'},
  });

  Future<void> unflagEmail(String id) => _http.patch('/me/messages/$id', {
    'flag': {'flagStatus': 'notFlagged'},
  });

  /// Ids of read inbox messages received today, at most 200.
  Future<List<String>> idsOfReadEmailsReceivedToday() async {
    final today = startOfDay(_now());
    final tomorrow = wallClockAt(today, today.year, today.month, today.day + 1);
    final page = await _http.get(
      '/me/mailFolders/inbox/messages',
      query: {
        r'$filter':
            'isRead eq true and receivedDateTime ge ${_isoSeconds(today)} '
            'and receivedDateTime lt ${_isoSeconds(tomorrow)}',
        r'$top': '200',
        r'$select': 'id',
      },
    );
    return _idsOf(page);
  }

  /// Ids of read, flagged inbox messages, at most 200.
  Future<List<String>> idsOfReadFlaggedEmails() async {
    final page = await _http.get(
      '/me/mailFolders/inbox/messages',
      query: {
        r'$filter': "isRead eq true and flag/flagStatus eq 'flagged'",
        r'$top': '200',
        r'$select': 'id',
      },
    );
    return _idsOf(page);
  }

  /// Marks messages read over `/$batch` and returns the ids that failed.
  Future<Set<String>> batchMarkRead(List<String> ids) =>
      _batchPatch(ids, {'isRead': true});

  /// Marks messages unread over `/$batch` and returns the ids that failed.
  Future<Set<String>> batchMarkUnread(List<String> ids) =>
      _batchPatch(ids, {'isRead': false});

  /// Flags or unflags messages over `/$batch` and returns the ids that
  /// failed.
  Future<Set<String>> batchSetFlagged(
    List<String> ids, {
    required bool flagged,
  }) => _batchPatch(ids, {
    'flag': {'flagStatus': flagged ? 'flagged' : 'notFlagged'},
  });

  /// A message's body as HTML plus its attachment metadata, with the bytes of
  /// inline images. The body is essential and its failure propagates;
  /// attachments are best effort, so a failure there leaves the list empty.
  Future<EmailContent> fetchEmailContent(String id) async {
    final message = await _http.get(
      '/me/messages/$id',
      query: {r'$select': 'body'},
      headers: {'Prefer': 'outlook.body-content-type="html"'},
    );
    final body = message['body'] as Map;
    final content = body['content'] as String? ?? '';
    final isHtml = (body['contentType'] as String?)?.toLowerCase() == 'html';

    var parts = <EmailPart>[];
    try {
      parts = await _attachmentParts(id);
    } on Exception {
      parts = [];
    }
    return EmailContent(
      html: isHtml ? content : null,
      plainText: isHtml ? null : content,
      parts: parts,
    );
  }

  /// The bytes of one attachment, for save and open. Throws [StateError] for
  /// an attachment with no `contentBytes`, which only file attachments carry.
  Future<Uint8List> downloadAttachment(
    String messageId,
    String attachmentId,
  ) async {
    final bytes = await _attachmentBytes(messageId, attachmentId);
    if (bytes == null) {
      throw StateError('Attachment $attachmentId carries no bytes');
    }
    return bytes;
  }

  /// Replies to all on a message. Graph builds the draft with the quoted
  /// history and threading; [comment] is prepended to the draft body here,
  /// with its newlines kept, since the `replyAll` comment shortcut collapses
  /// them.
  Future<void> replyAllToEmail(
    String id,
    String comment, {
    List<OutgoingAttachment> attachments = const [],
  }) async {
    final draft = await _http.post('/me/messages/$id/createReplyAll', {});
    await _prependAndSend(draft!, comment, attachments);
  }

  /// Sends a new plain-text message and keeps a copy in Sent Items.
  Future<void> sendMail({
    required String subject,
    required String body,
    required List<String> to,
    required List<String> cc,
    required List<String> bcc,
    List<OutgoingAttachment> attachments = const [],
  }) async {
    await _http.post('/me/sendMail', {
      'message': {
        'subject': subject,
        'body': {'contentType': 'Text', 'content': body},
        'toRecipients': _recipientBodies(to),
        'ccRecipients': _recipientBodies(cc),
        'bccRecipients': _recipientBodies(bcc),
        'attachments': attachments.map(_fileAttachmentBody).toList(),
      },
      'saveToSentItems': true,
    });
  }

  /// Forwards a message through a draft, so [comment]'s newlines survive; an
  /// empty comment leaves the quoted body alone.
  Future<void> forwardEmail(
    String id,
    String comment,
    List<String> to, {
    List<OutgoingAttachment> attachments = const [],
  }) async {
    final draft = await _http.post('/me/messages/$id/createForward', {
      'toRecipients': _recipientBodies(to),
    });
    await _prependAndSend(draft!, comment, attachments);
  }

  Future<void> _prependAndSend(
    Map<String, dynamic> draft,
    String comment,
    List<OutgoingAttachment> attachments,
  ) async {
    final draftId = draft['id'] as String;
    if (comment.isNotEmpty) {
      final body = draft['body'] as Map;
      final contentType = body['contentType'] as String? ?? 'text';
      final prefix = contentType.toLowerCase() == 'html'
          ? _htmlComment(comment)
          : '$comment\n\n';
      await _http.patch('/me/messages/$draftId', {
        'body': {
          'contentType': contentType,
          'content': '$prefix${body['content'] ?? ''}',
        },
      });
    }
    for (final attachment in attachments) {
      await _http.post(
        '/me/messages/$draftId/attachments',
        _fileAttachmentBody(attachment),
      );
    }
    await _http.post('/me/messages/$draftId/send', {});
  }

  /// PATCHes [body] onto each message over `/$batch`; sub-request ids are
  /// list positions, so a failed sub-response maps back to its message id.
  Future<Set<String>> _batchPatch(List<String> ids, Object body) async {
    final results = await _http.batch([
      for (final (index, id) in ids.indexed)
        BatchRequest(
          id: '$index',
          method: 'PATCH',
          url: '/me/messages/$id',
          body: body,
        ),
    ]);
    return {
      for (final result in results)
        if (!result.succeeded)
          if (int.tryParse(result.id) case final index?)
            if (index < ids.length) ids[index],
    };
  }

  Future<List<EmailPart>> _attachmentParts(String messageId) async {
    final page = await _http.get(
      '/me/messages/$messageId/attachments',
      query: {r'$select': _attachmentSelect},
    );
    final metas = _items(page);
    final bytes = await Future.wait([
      for (final meta in metas)
        if (meta['isInline'] == true && meta['contentId'] != null)
          _attachmentBytes(
            messageId,
            meta['id'] as String,
          ).then<Uint8List?>((value) => value, onError: (Object _) => null)
        else
          Future<Uint8List?>.value(),
    ]);
    return [
      for (final (index, meta) in metas.indexed)
        EmailPart(
          filename: meta['name'] as String?,
          mimeType:
              meta['contentType'] as String? ?? 'application/octet-stream',
          contentId: meta['contentId'] as String?,
          disposition: meta['isInline'] == true
              ? Disposition.inline
              : Disposition.attachment,
          data: bytes[index],
          sourceId: meta['id'] as String,
        ),
    ];
  }

  Future<Uint8List?> _attachmentBytes(
    String messageId,
    String attachmentId,
  ) async {
    final attachment = await _http.get(
      '/me/messages/$messageId/attachments/$attachmentId',
    );
    final encoded = attachment['contentBytes'] as String?;
    return encoded == null ? null : base64Decode(encoded);
  }

  List<Email> _emailsOf(Map<String, dynamic> page) => [
    for (final message in _items(page)) ?_email(message),
  ];

  /// Null for a message whose received time does not parse.
  Email? _email(Map<String, dynamic> message) {
    final received = parseIso8601(message['receivedDateTime'] as String? ?? '');
    if (received == null) return null;
    final from = (message['from'] as Map?)?['emailAddress'] as Map?;
    final headers = message['internetMessageHeaders'] as List? ?? const [];
    final isAllDay = message['isAllDay'] as bool? ?? false;
    return Email(
      id: message['id'] as String,
      subject: message['subject'] as String? ?? '',
      from: from?['name'] as String? ?? '',
      fromAddress: from?['address'] as String? ?? '',
      preview: Klartext.parse(
        plainText: message['bodyPreview'] as String? ?? '',
      ).preview(),
      received: received,
      isRead: message['isRead'] as bool? ?? false,
      isFlagged: (message['flag'] as Map?)?['flagStatus'] == 'flagged',
      inferenceClassification: message['inferenceClassification'] as String?,
      meetingMessageType: message['meetingMessageType'] as String?,
      meetingStart: _eventTime(message['startDateTime'], isAllDay: isAllDay),
      meetingEnd: _eventTime(message['endDateTime'], isAllDay: isAllDay),
      meetingIsAllDay: isAllDay,
      isMailingList: headers.any(
        (header) =>
            (header as Map)['name'].toString().toLowerCase() ==
            'list-unsubscribe',
      ),
      toRecipients: _recipients(message['toRecipients']),
      ccRecipients: _recipients(message['ccRecipients']),
    );
  }

  /// Recipients with an address; an envelope without one is unusable.
  List<Recipient> _recipients(Object? envelopes) => [
    for (final envelope in envelopes as List? ?? const [])
      if (((envelope as Map)['emailAddress'] as Map?) case final address?)
        if ((address['address'] as String?)?.isNotEmpty ?? false)
          Recipient(
            name: address['name'] as String? ?? '',
            address: address['address'] as String,
          ),
  ];

  MailFolder _folder(Map<String, dynamic> folder, int depth) => MailFolder(
    id: folder['id'] as String,
    displayName: folder['displayName'] as String,
    depth: depth,
  );

  List<String> _idsOf(Map<String, dynamic> page) => [
    for (final item in _items(page)) item['id'] as String,
  ];

  List<Map<String, Object>> _recipientBodies(List<String> addresses) => [
    for (final address in addresses)
      {
        'emailAddress': {'address': address},
      },
  ];

  Map<String, String> _fileAttachmentBody(OutgoingAttachment attachment) => {
    '@odata.type': '#microsoft.graph.fileAttachment',
    'name': attachment.name,
    'contentType': attachment.contentType,
    'contentBytes': base64Encode(attachment.bytes),
  };

  /// Escapes a plain-text comment for an HTML body and turns its newlines
  /// into `<br>`.
  String _htmlComment(String comment) {
    final escaped = comment
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\n', '<br>');
    return '$escaped<br><br>';
  }
}
