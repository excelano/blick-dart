// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import 'key_value_store.dart';

/// The persisted ledger of which unread messages a refresh has shown.
class NewMessageState {
  final bool seeded;
  final List<String> emails;
  final List<String> chats;

  const NewMessageState({
    this.seeded = false,
    this.emails = const [],
    this.chats = const [],
  });

  factory NewMessageState.fromJson(Map<String, Object?> json) =>
      NewMessageState(
        seeded: json['seeded'] as bool,
        emails: (json['emails'] as List).cast<String>(),
        chats: (json['chats'] as List).cast<String>(),
      );

  Map<String, Object?> toJson() => {
    'seeded': seeded,
    'emails': emails,
    'chats': chats,
  };
}

class NewMessageResult {
  final NewMessageState state;
  final List<String> newEmailIds;
  final List<String> newChatKeys;

  const NewMessageResult({
    required this.state,
    required this.newEmailIds,
    required this.newChatKeys,
  });
}

/// Which unread messages a refresh has already shown the user, so the next
/// refresh can say what is genuinely new. The nudge is built on this diff
/// rather than on "unread", because unread is a state and new is an event: a
/// message that was unread at the last refresh must not notify again.
///
/// The first refresh after install or sign-in seeds the ledger silently, so a
/// fresh sign-in never announces the existing inbox. A message once seen stays
/// seen after it leaves the unread list, so marking it unread again elsewhere
/// does not re-notify. Each seen list is capped, oldest first out.
class NewMessageTracker {
  /// Entries kept per channel.
  static const cap = 1000;

  static const _key = 'newMessageTracker';

  final KeyValueStore _store;

  const NewMessageTracker(this._store);

  /// Records what this refresh saw and reports what was not seen before. Pass
  /// null for a channel whose fetch failed: its ledger is left as it was,
  /// since an empty list would otherwise read as "nothing unread".
  Future<NewMessageResult> record({
    required List<String>? emailIds,
    required List<String>? chatKeys,
  }) async {
    final result = advance(_load(), emailIds: emailIds, chatKeys: chatKeys);
    await _store.setString(_key, jsonEncode(result.state.toJson()));
    return result;
  }

  /// Forgets everything, so the next refresh seeds silently.
  Future<void> reset() => _store.remove(_key);

  /// The diff itself, free of persistence. On an unseeded ledger every id is
  /// recorded and nothing is reported new.
  static NewMessageResult advance(
    NewMessageState state, {
    required List<String>? emailIds,
    required List<String>? chatKeys,
  }) {
    var emails = state.emails;
    var chats = state.chats;
    var newEmails = <String>[];
    var newChats = <String>[];
    if (emailIds != null) {
      (emails, newEmails) = _merge(state.emails, emailIds);
    }
    if (chatKeys != null) {
      (chats, newChats) = _merge(state.chats, chatKeys);
    }
    final next = NewMessageState(seeded: true, emails: emails, chats: chats);
    if (!state.seeded) {
      return NewMessageResult(state: next, newEmailIds: [], newChatKeys: []);
    }
    return NewMessageResult(
      state: next,
      newEmailIds: newEmails,
      newChatKeys: newChats,
    );
  }

  /// Appends the unseen ids in their given order, then trims from the front.
  static (List<String>, List<String>) _merge(
    List<String> seen,
    List<String> current,
  ) {
    final known = seen.toSet();
    final unseen = <String>[];
    for (final id in current) {
      if (!known.contains(id)) {
        unseen.add(id);
        known.add(id);
      }
    }
    final merged = [...seen, ...unseen];
    final kept = merged.length > cap
        ? merged.sublist(merged.length - cap)
        : merged;
    return (kept, unseen);
  }

  NewMessageState _load() {
    final text = _store.getString(_key);
    if (text == null) return const NewMessageState();
    try {
      return NewMessageState.fromJson(jsonDecode(text) as Map<String, Object?>);
    } on FormatException {
      return const NewMessageState();
    } on TypeError {
      return const NewMessageState();
    }
  }
}
