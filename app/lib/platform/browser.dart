// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:url_launcher/url_launcher.dart';

Future<void> openBrowser(Uri url) async {
  if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
    throw StateError('No browser could be opened');
  }
}
