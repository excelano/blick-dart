// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/secure_token_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('tokens round-trip and clear', () async {
    const store = SecureTokenStore();
    final tokens = TokenSet(
      accessToken: 'a"b',
      refreshToken: 'r',
      expiresAt: DateTime.utc(2030),
      idToken: 'i',
    );
    await store.write(tokens);
    final read = await store.read();
    expect(read!.accessToken, 'a"b');
    expect(read.idToken, 'i');
    expect(read.expiresAt, tokens.expiresAt);
    await store.clear();
    expect(await store.read(), isNull);
  });

  test('a corrupt entry throws a FormatException', () async {
    FlutterSecureStorage.setMockInitialValues({SecureTokenStore.key: '!!'});
    expect(const SecureTokenStore().read(), throwsFormatException);
  });
}
