// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'presence.dart';

extension PresenceStyle on Presence {
  /// The tint of this presence as an ARGB integer.
  int get tintArgb => switch (this) {
    Presence.available => 0xFF34C759,
    Presence.busy || Presence.doNotDisturb => 0xFFFF3B30,
    Presence.beRightBack || Presence.away => 0xFFFFCC00,
    Presence.offline || Presence.unknown => 0xFF8E8E93,
  };

  /// A stable key the app looks its label text up by.
  String get labelKey => switch (this) {
    Presence.available => 'available',
    Presence.busy => 'busy',
    Presence.doNotDisturb => 'do_not_disturb',
    Presence.beRightBack => 'be_right_back',
    Presence.away => 'away',
    Presence.offline => 'offline',
    Presence.unknown => 'unknown',
  };
}
