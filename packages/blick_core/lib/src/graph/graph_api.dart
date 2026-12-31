// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../klartext/attachment.dart';
import '../klartext/klartext.dart';
import '../logic/preferred_presence_store.dart';
import '../logic/presence.dart';
import '../logic/recipient_suggest.dart';
import '../logic/wall_clock.dart';
import '../logic/working_hours.dart';
import '../model/chat.dart';
import '../model/email.dart';
import '../model/email_content.dart';
import '../model/mail_folder.dart';
import '../model/meeting.dart';
import '../model/outgoing_attachment.dart';
import '../model/recipient.dart';
import 'filters.dart';
import 'graph_dates.dart';
import 'graph_http.dart';

part 'calendar_api.dart';
part 'chat_api.dart';
part 'mail_api.dart';
part 'presence_api.dart';

/// Everything Blick reads from and writes to Microsoft Graph, one method per
/// operation, over a [GraphHttp].
class GraphApi extends _GraphApiBase
    with _CalendarApi, _ChatApi, _MailApi, _PresenceApi {
  /// [clientId] is the app registration's client ID, which Graph requires as
  /// the presence session id. [token] supplies the same access token
  /// [GraphHttp] sends, which carries the tenant id. [now] and [sleep]
  /// are replaceable for tests.
  GraphApi(
    GraphHttp http, {
    required String clientId,
    required Future<String> Function() token,
    DateTime Function()? now,
    Future<void> Function(Duration)? sleep,
  }) : _http = http,
       _clientId = clientId,
       _token = token,
       _now = now ?? DateTime.now,
       _sleep = sleep ?? Future<void>.delayed;

  @override
  final GraphHttp _http;
  @override
  final String _clientId;
  @override
  final DateTime Function() _now;
  @override
  final Future<void> Function(Duration) _sleep;
  final Future<String> Function() _token;

  @override
  String _userId = '';
  String _userMail = '';
  @override
  String _tenantId = '';

  /// Reads the signed-in user's id, mail address and tenant id. The id feeds
  /// the chat self-filter and chat read marks, the mail address external
  /// sender detection, the tenant id chat read marks. Accounts without `mail`
  /// fall back to the user principal name; the tenant id is the `tid` claim
  /// of the access token.
  Future<void> fetchUserId() async {
    final data = await _http.get(
      '/me',
      query: {r'$select': 'id,mail,userPrincipalName'},
    );
    _userId = data['id'] as String? ?? '';
    _userMail =
        data['mail'] as String? ?? data['userPrincipalName'] as String? ?? '';
    _tenantId = _tenantIdOf(await _token());
  }

  /// Drops the cached identity, for when the signed-in account changes.
  void clearUser() {
    _userId = '';
    _userMail = '';
    _tenantId = '';
  }

  String get currentUserId => _userId;
  String get currentUserMail => _userMail;
  String get currentTenantId => _tenantId;

  /// Lowercased domain of the user's mail address; empty before
  /// [fetchUserId] succeeds.
  String get userMailDomain {
    final at = _userMail.indexOf('@');
    return at < 0 ? '' : _userMail.substring(at + 1).toLowerCase();
  }

  static String _tenantIdOf(String accessToken) {
    final parts = accessToken.split('.');
    if (parts.length < 2) return '';
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return (payload as Map)['tid'] as String? ?? '';
    } on FormatException {
      return '';
    }
  }
}

abstract class _GraphApiBase {
  GraphHttp get _http;
  String get _clientId;
  DateTime Function() get _now;

  /// The start or end of an event. Graph gives an all-day event's dates as
  /// midnight UTC whatever the mailbox's zone, so for those the date is kept
  /// and not converted.
  DateTime? _eventTime(Object? value, {required bool isAllDay}) {
    final time = _graphTime(value);
    if (time == null || !isAllDay) return time;
    final date = time.toUtc();
    return wallClockAt(_now(), date.year, date.month, date.day);
  }

  Future<void> Function(Duration) get _sleep;
  String get _userId;
  String get _tenantId;
}

/// Graph timestamps in query strings: UTC, whole seconds.
String _isoSeconds(DateTime instant) =>
    instant.toUtc().toIso8601String().replaceFirst(RegExp(r'\.\d+Z$'), 'Z');

/// A Graph `{dateTime, timeZone}` pair as an instant; null when absent or
/// malformed.
DateTime? _graphTime(Object? value) {
  if (value is! Map) return null;
  final dateTime = value['dateTime'] as String?;
  final timeZone = value['timeZone'] as String?;
  if (dateTime == null || timeZone == null) return null;
  return parseGraphDate(dateTime, timeZone);
}

List<Map<String, dynamic>> _items(Map<String, dynamic> page) => [
  for (final item in page['value'] as List? ?? const [])
    item as Map<String, dynamic>,
];

const _emailSelect =
    'id,subject,from,toRecipients,ccRecipients,bodyPreview,receivedDateTime,'
    'isRead,flag,inferenceClassification,internetMessageHeaders,'
    'microsoft.graph.eventMessage/meetingMessageType,'
    'microsoft.graph.eventMessage/startDateTime,'
    'microsoft.graph.eventMessage/endDateTime,'
    'microsoft.graph.eventMessage/isAllDay';
