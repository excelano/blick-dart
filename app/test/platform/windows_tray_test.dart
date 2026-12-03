// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/platform/status_item.dart';
import 'package:blick_desktop/platform/windows_tray.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WindowsTray.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> fromNative(String method, [Object? arguments]) =>
      messenger.handlePlatformMessage(
        WindowsTray.channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );

  test('start shows the icon with its title and sends the menu', () async {
    final tray = await WindowsTray.start(
      title: 'Blick',
      onActivate: () {},
      menu: [
        TrayMenuItem(
          label: 'Presence',
          children: [TrayMenuItem(label: 'Available', checked: true)],
        ),
        const TrayMenuItem.separator(),
        const TrayMenuItem(label: 'Refresh', enabled: false),
      ],
    );

    expect(tray, isNotNull);
    expect(calls.map((call) => call.method), ['show', 'setMenu']);
    expect(calls[0].arguments, 'Blick');
    expect(calls[1].arguments, [
      {
        'id': 1,
        'label': 'Presence',
        'enabled': true,
        'checked': null,
        'separator': false,
        'children': [
          {
            'id': 2,
            'label': 'Available',
            'enabled': true,
            'checked': true,
            'separator': false,
            'children': <Object?>[],
          },
        ],
      },
      {
        'id': 3,
        'label': '',
        'enabled': true,
        'checked': null,
        'separator': true,
        'children': <Object?>[],
      },
      {
        'id': 4,
        'label': 'Refresh',
        'enabled': false,
        'checked': null,
        'separator': false,
        'children': <Object?>[],
      },
    ]);
  });

  test('a chosen item runs its action unless it is disabled', () async {
    final tapped = <String>[];
    await WindowsTray.start(
      title: 'Blick',
      onActivate: () {},
      menu: [
        TrayMenuItem(label: 'Refresh', onTap: () => tapped.add('refresh')),
        TrayMenuItem(
          label: 'Quit',
          enabled: false,
          onTap: () => tapped.add('quit'),
        ),
      ],
    );

    await fromNative('select', 1);
    await fromNative('select', 2);
    await fromNative('select', 9);
    expect(tapped, ['refresh']);
  });

  test('a click on the icon activates', () async {
    var activated = 0;
    await WindowsTray.start(title: 'Blick', onActivate: () => activated++);

    await fromNative('activate');
    expect(activated, 1);
  });

  test('setTooltip and close reach the runner', () async {
    final tray = await WindowsTray.start(title: 'Blick', onActivate: () {});
    calls.clear();

    await tray!.setTooltip('2 unread');
    await tray.close();
    expect(calls.map((call) => (call.method, call.arguments)), [
      ('setTooltip', '2 unread'),
      ('hide', null),
    ]);
  });

  test('start returns null when the runner has no tray', () async {
    messenger.setMockMethodCallHandler(channel, null);

    expect(await WindowsTray.start(title: 'Blick', onActivate: () {}), isNull);
  });
}
