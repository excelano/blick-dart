// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// The user's Microsoft 365 presence: the subset of Graph availability values
/// the user can set explicitly, plus [unknown] for before the first fetch,
/// after a reset, or after a failed fetch.
enum Presence {
  available,
  busy,
  doNotDisturb,
  beRightBack,
  away,
  offline,
  unknown;

  /// Collapses Graph's idle variants and activity-based states into this model.
  static Presence fromGraphAvailability(String availability) {
    return switch (availability) {
      'Available' || 'AvailableIdle' => available,
      'Busy' || 'BusyIdle' => busy,
      'DoNotDisturb' => doNotDisturb,
      'BeRightBack' => beRightBack,
      'Away' => away,
      'Offline' => offline,
      _ => unknown,
    };
  }

  /// The case stored under [name], or null when none matches.
  static Presence? fromName(String name) => _byName[name];

  static final _byName = values.asNameMap();

  /// The presences a user can choose, in display order. Excludes [unknown],
  /// which means "reset to automatic".
  static const settableStates = [
    available,
    busy,
    doNotDisturb,
    beRightBack,
    away,
    offline,
  ];

  String get displayName => switch (this) {
    available => 'Available',
    busy => 'Busy',
    doNotDisturb => 'Do not disturb',
    beRightBack => 'Be right back',
    away => 'Away',
    offline => 'Offline',
    unknown => '—',
  };

  /// Availability for the body of `setUserPreferredPresence`; null for
  /// [unknown], which is "no preference" rather than a state to set.
  String? get graphAvailability => switch (this) {
    available => 'Available',
    busy => 'Busy',
    doNotDisturb => 'DoNotDisturb',
    beRightBack => 'BeRightBack',
    away => 'Away',
    offline => 'Offline',
    unknown => null,
  };

  /// Activity paired with [graphAvailability]; Graph accepts only OffWork
  /// alongside Offline.
  String? get graphActivity => this == offline ? 'OffWork' : graphAvailability;
}
