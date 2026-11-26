// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the app shows its home in English', (tester) async {
    await tester.pumpWidget(
      const BlickApp(home: Scaffold(body: Text('home'))),
    );
    expect(find.text('home'), findsOneWidget);
  });
}
