// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../graph/windows_zones.dart';

/// Loads the time zone database and makes the zone [name], IANA or Windows,
/// `tz.local`, or UTC when [name] is null or unknown. Returns the zone now in use.
String useLocalTimeZone(String? name) {
  if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
  tz.Location location;
  try {
    location = name == null
        ? tz.UTC
        : tz.getLocation(windowsToIana[name] ?? name);
  } on tz.LocationNotFoundException {
    location = tz.UTC;
  }
  tz.setLocalLocation(location);
  return location.name;
}
