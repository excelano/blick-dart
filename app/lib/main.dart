// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'l10n/app_localizations.dart';

void main() {
  runApp(BlickApp(home: Builder(builder: _placeholder)));
}

Widget _placeholder(BuildContext context) =>
    Scaffold(body: Center(child: Text(AppLocalizations.of(context).appTagline)));
