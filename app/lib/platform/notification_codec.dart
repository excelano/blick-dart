// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import 'package:blick_core/blick_core.dart';

int notificationId(String id) {
  var hash = 0x811c9dc5;
  for (final unit in utf8.encode(id)) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

String notificationText(LocalNotification notification) {
  final subtitle = notification.subtitle;
  return subtitle == null || subtitle.isEmpty
      ? notification.body
      : '$subtitle\n${notification.body}';
}

String encodeNotification(LocalNotification notification) => jsonEncode({
  'id': notification.id,
  'title': notification.title,
  'subtitle': notification.subtitle,
  'body': notification.body,
  'group': notification.group,
  'payload': notification.payload,
});

LocalNotification? decodeNotification(String payload) {
  try {
    final json = jsonDecode(payload) as Map<String, Object?>;
    return LocalNotification(
      id: json['id']! as String,
      title: json['title']! as String,
      subtitle: json['subtitle'] as String?,
      body: json['body']! as String,
      group: json['group']! as String,
      payload: Map<String, String>.from(json['payload']! as Map),
    );
  } on Object {
    return null;
  }
}
