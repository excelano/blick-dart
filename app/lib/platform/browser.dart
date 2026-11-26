// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:url_launcher/url_launcher.dart';

class BrowserUnavailable implements Exception {
  const BrowserUnavailable();
}

Future<void> openBrowser(Uri url) async {
  if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
    throw const BrowserUnavailable();
  }
}
