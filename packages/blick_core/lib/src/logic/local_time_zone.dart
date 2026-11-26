// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Loads the time zone database and makes the IANA zone [name] `tz.local`,
/// or UTC when [name] is null or unknown. Returns the zone now in use.
String useLocalTimeZone(String? name) {
  tzdata.initializeTimeZones();
  tz.Location location;
  try {
    location = name == null ? tz.UTC : tz.getLocation(name);
  } on tz.LocationNotFoundException {
    location = tz.UTC;
  }
  tz.setLocalLocation(location);
  return location.name;
}
