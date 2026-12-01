// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import 'key_value_store.dart';

/// A sender the user has singled out: display name plus address, only as far
/// as the new-message nudge's "starred senders only" filter needs.
///
/// The address is the identity, stored lowercased and trimmed so the same
/// mailbox written two ways still matches.
class StarredSender {
  final String address;
  final String displayName;

  const StarredSender._(this.address, this.displayName);

  /// A blank display name falls back to the address.
  factory StarredSender({
    required String displayName,
    required String address,
  }) {
    final normalized = normalize(address);
    final name = displayName.trim();
    return StarredSender._(normalized, name.isEmpty ? normalized : name);
  }

  factory StarredSender.fromJson(Map<String, Object?> json) => StarredSender(
    displayName: json['displayName'] as String,
    address: json['address'] as String,
  );

  /// The comparison form of an address: trimmed and lowercased.
  static String normalize(String address) => address.trim().toLowerCase();

  /// Display name order, ignoring case, then address.
  static int byName(StarredSender a, StarredSender b) {
    final byName = a.displayName.toLowerCase().compareTo(
      b.displayName.toLowerCase(),
    );
    return byName != 0 ? byName : a.address.compareTo(b.address);
  }

  String get id => address;

  Map<String, Object?> toJson() => {
    'address': address,
    'displayName': displayName,
  };

  @override
  bool operator ==(Object other) =>
      other is StarredSender &&
      other.address == address &&
      other.displayName == displayName;

  @override
  int get hashCode => Object.hash(address, displayName);
}

/// The starred set, persisted as one JSON array.
///
/// Mail carries an SMTP address, so mail matches on address. Teams chat
/// messages carry only the sender's display name, so chat matches on that,
/// which is looser but all Graph gives there.
class StarredSenderStore {
  static const _key = 'starredSenders';

  final KeyValueStore _store;

  const StarredSenderStore(this._store);

  /// Every starred sender ordered for display: by name, ignoring case, then by
  /// address.
  List<StarredSender> all() {
    return _load()..sort(StarredSender.byName);
  }

  bool isAddressStarred(String address) {
    final wanted = StarredSender.normalize(address);
    if (wanted.isEmpty) return false;
    return _load().any((sender) => sender.address == wanted);
  }

  bool isNameStarred(String displayName) {
    final wanted = displayName.trim().toLowerCase();
    if (wanted.isEmpty) return false;
    return _load().any((sender) => sender.displayName.toLowerCase() == wanted);
  }

  /// Adds a sender, or refreshes the display name of one already starred. A
  /// sender with an empty address is ignored.
  Future<void> star(StarredSender sender) {
    if (sender.address.isEmpty) return Future.value();
    final senders = _load()
      ..removeWhere((existing) => existing.address == sender.address)
      ..add(sender);
    return _save(senders);
  }

  Future<void> unstar(String address) {
    final wanted = StarredSender.normalize(address);
    final senders = _load()..removeWhere((sender) => sender.address == wanted);
    return _save(senders);
  }

  List<StarredSender> _load() {
    final text = _store.getString(_key);
    if (text == null) return [];
    try {
      return [
        for (final entry in jsonDecode(text) as List)
          StarredSender.fromJson(entry as Map<String, Object?>),
      ];
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  Future<void> _save(List<StarredSender> senders) {
    if (senders.isEmpty) return _store.remove(_key);
    return _store.setString(
      _key,
      jsonEncode([for (final sender in senders) sender.toJson()]),
    );
  }
}
