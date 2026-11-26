// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

/// What the detail pane, or a preview route, shows.
sealed class Selection {
  const Selection();

  String get key;

  /// This selection with the inbox's current copy of its item, when the
  /// inbox still holds it.
  Selection refreshed(Inbox inbox);
}

final class EmailSelection extends Selection {
  const EmailSelection(this.email);

  final Email email;

  @override
  String get key => 'email-${email.id}';

  @override
  Selection refreshed(Inbox inbox) =>
      switch (inbox.summary?.emails.where((e) => e.id == email.id)) {
        final matches? when matches.isNotEmpty => EmailSelection(matches.first),
        _ => this,
      };
}

final class ChatSelection extends Selection {
  const ChatSelection(this.chat);

  final ChatMessage chat;

  @override
  String get key => 'chat-${chat.chatId ?? chat.id}';

  /// Chat rows get new ids on every refresh; the Teams chat id is stable.
  bool _sameChat(ChatMessage other) =>
      chat.chatId == null ? other.id == chat.id : other.chatId == chat.chatId;

  @override
  Selection refreshed(Inbox inbox) =>
      switch (inbox.summary?.chats.where(_sameChat)) {
        final matches? when matches.isNotEmpty => ChatSelection(matches.first),
        _ => this,
      };
}

final class MeetingSelection extends Selection {
  const MeetingSelection(this.meeting);

  final Meeting meeting;

  @override
  String get key => 'meeting-${meeting.id}';

  @override
  Selection refreshed(Inbox inbox) => switch (inbox.meetingWithId(meeting.id)) {
    final current? => MeetingSelection(current),
    null => this,
  };
}
