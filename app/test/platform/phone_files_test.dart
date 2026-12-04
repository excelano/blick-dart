// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/platform/phone_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.excelano.blick/files');
  final calls = <MethodCall>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test('open hands the file to the app that views its type', () async {
    await const PhoneFiles().open('/cache/blick-1/agenda.pdf');
    expect(calls.single.method, 'open');
    expect(calls.single.arguments, {'path': '/cache/blick-1/agenda.pdf'});
  });

  test('open fails when no app views the file', () async {
    answer = false;
    await expectLater(
      const PhoneFiles().open('/cache/blick-1/agenda.xyz'),
      throwsStateError,
    );
  });

  test('save asks where to write the bytes under their name', () async {
    await const PhoneFiles().save('agenda.pdf', [1, 2, 3]);
    expect(calls.single.method, 'save');
    expect(calls.single.arguments['name'], 'agenda.pdf');
    expect(calls.single.arguments['bytes'], Uint8List.fromList([1, 2, 3]));
  });

  test('a save the user cancels is not an error', () async {
    answer = false;
    await const PhoneFiles().save('agenda.pdf', [1]);
  });
}
