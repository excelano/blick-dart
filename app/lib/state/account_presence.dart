// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

/// One account's presence, as the presence menu and the tray list it.
typedef AccountPresence = ({
  String label,
  Presence presence,
  bool isOutOfOffice,
});
