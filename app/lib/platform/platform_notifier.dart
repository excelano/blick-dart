// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

abstract interface class PlatformNotifier implements Notifier {
  Future<void> start();

  set onTap(void Function(LocalNotification notification)? callback);
}
