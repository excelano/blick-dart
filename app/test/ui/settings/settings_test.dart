// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:blick_desktop/ui/accounts/accounts_section.dart';
import 'package:blick_desktop/ui/settings/bogenzeit_section.dart';
import 'package:blick_desktop/ui/settings/settings_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/accounts.dart';
import '../screen_test_support.dart';

void main() {
  late Settings settings;
  late Accounts accounts;

  setUp(() async {
    settings = Settings(MemoryKeyValueStore());
    accounts = await loadAccounts([testAccount(northwind)]);
  });

  SettingsScreen screen({
    List<StarredSender> senders = const [],
    ValueChanged<StarredSender>? onStar,
    ValueChanged<String>? onUnstar,
    VoidCallback? onQuit,
  }) => SettingsScreen(
    settings: settings,
    accounts: accounts,
    starredSenders: senders,
    onStar: onStar ?? (_) {},
    onUnstar: onUnstar ?? (_) {},
    onRemoveAccount: (_) {},
    onQuit: onQuit,
    onClose: () {},
  );

  testWidgets('toggles write to Settings', (tester) async {
    await pumpScreen(tester, screen());
    await tester.tap(find.text('Meeting reminders'));
    await tester.pump();
    expect(settings.meetingReminders, isTrue);

    await tester.tap(find.text('Morning brief'));
    await tester.pump();
    expect(settings.morningBrief, isTrue);
    expect(find.text('Weekdays only'), findsOneWidget);
    await tester.tap(find.text('Weekdays only'));
    await tester.pump();
    expect(settings.morningBriefWeekdaysOnly, isFalse);

    await tester.tap(find.text('Mail and chats in one list'));
    await tester.pump();
    expect(settings.combinedInbox, isTrue);
  });

  testWidgets('a nudge picker writes the chosen scope', (tester) async {
    await pumpScreen(tester, screen());
    await tester.tap(find.byType(DropdownButton<NudgeScope>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone').last);
    await tester.pumpAndSettle();
    expect(settings.newEmailNudge, NudgeScope.everyone);
  });

  Future<void> footerOn(
    WidgetTester tester,
    TargetPlatform platform,
    String says,
  ) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await pumpScreen(tester, screen());
      expect(find.textContaining(says), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('on the desktop alerts arrive while Blick runs', (tester) async {
    await footerOn(tester, TargetPlatform.linux, 'while Blick is running');
  });

  testWidgets('on Android alerts arrive with the background refresh', (
    tester,
  ) async {
    await footerOn(tester, TargetPlatform.android, 'about every 15 minutes');
  });

  testWidgets('lists the accounts', (tester) async {
    await pumpScreen(tester, screen());
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.byType(AccountsSection), findsOneWidget);
    expect(find.text('alex.morgan@$northwind'), findsOneWidget);
  });

  testWidgets('Quit is offered when the app can quit', (tester) async {
    var quits = 0;
    await pumpScreen(tester, screen(onQuit: () => quits++));
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quit Blick'));
    expect(quits, 1);

    await pumpScreen(tester, screen());
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Quit Blick'), findsNothing);
  });

  testWidgets('the starred senders page adds and removes', (tester) async {
    StarredSender? added;
    String? removed;
    await pumpScreen(
      tester,
      screen(
        senders: [
          StarredSender(displayName: 'Grace', address: 'grace@example.com'),
        ],
        onStar: (sender) => added = sender,
        onUnstar: (address) => removed = address,
      ),
    );
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('Grace'), findsOneWidget);

    await tester.tap(find.byTooltip('Unstar Grace'));
    expect(removed, 'grace@example.com');

    await tester.enterText(
      find.widgetWithText(TextField, 'Email address'),
      'bad',
    );
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(added, isNull);
    expect(find.text('Not an email address'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Ada');
    await tester.enterText(
      find.widgetWithText(TextField, 'Email address'),
      'Ada@Example.com',
    );
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(added?.displayName, 'Ada');
    expect(added?.address, 'ada@example.com');
  });

  group('BogenzeitSection', () {
    Future<void> pump(WidgetTester tester) => pumpScreen(
      tester,
      Scaffold(body: BogenzeitSection(settings: settings)),
    );

    testWidgets('saves coordinates in range', (tester) async {
      settings.useBogenzeit = true;
      await pump(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Latitude'),
        '47.6',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Longitude'),
        '-122.3',
      );
      await tester.pump();
      expect(settings.bogenzeitLatitude, 47.6);
      expect(settings.bogenzeitLongitude, -122.3);
    });

    testWidgets('rejects coordinates out of range', (tester) async {
      settings.useBogenzeit = true;
      await pump(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Latitude'), '91');
      await tester.enterText(
        find.widgetWithText(TextField, 'Longitude'),
        '-181',
      );
      await tester.pump();
      expect(find.text('Between -90 and 90'), findsOneWidget);
      expect(find.text('Between -180 and 180'), findsOneWidget);
      expect(settings.bogenzeitLatitude, isNull);
      expect(settings.bogenzeitLongitude, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Latitude'), 'abc');
      await tester.pump();
      expect(settings.bogenzeitLatitude, isNull);
      expect(find.text('Between -90 and 90'), findsOneWidget);
    });

    testWidgets('rejects NaN and infinity', (tester) async {
      settings.useBogenzeit = true;
      await pump(tester);
      for (final text in ['NaN', 'Infinity', '-Infinity']) {
        await tester.enterText(
          find.widgetWithText(TextField, 'Latitude'),
          text,
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Longitude'),
          text,
        );
        await tester.pump();
        expect(find.text('Between -90 and 90'), findsOneWidget);
        expect(find.text('Between -180 and 180'), findsOneWidget);
        expect(settings.bogenzeitLatitude, isNull);
        expect(settings.bogenzeitLongitude, isNull);
      }
    });

    testWidgets('sets the scale, the precision and civil time', (tester) async {
      settings.useBogenzeit = true;
      await pump(tester);
      await tester.tap(find.text('Spans'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kiloseconds').last);
      await tester.pumpAndSettle();
      expect(settings.bogenzeitScale, Scale.kiloseconds);

      await tester.tap(find.text('Medium'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('High').last);
      await tester.pumpAndSettle();
      expect(settings.bogenzeitPrecision, Precision.high);

      await tester.tap(find.text('Hide civil time'));
      await tester.pump();
      expect(settings.bogenzeitHidesCivilTime, isTrue);
    });

    testWidgets('hides the fields until the switch is on', (tester) async {
      await pump(tester);
      expect(find.text('Latitude'), findsNothing);
      expect(find.text('Scale'), findsNothing);
      await tester.tap(find.text('Use Bogenzeit'));
      await tester.pump();
      expect(settings.useBogenzeit, isTrue);
      expect(find.text('Latitude'), findsOneWidget);
    });
  });
}
