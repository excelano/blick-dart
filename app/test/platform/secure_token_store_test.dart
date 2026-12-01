// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/secure_token_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

TokenSet _tokens(String access, {String? idToken}) => TokenSet(
  accessToken: access,
  refreshToken: 'r',
  expiresAt: DateTime.utc(2030),
  idToken: idToken,
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('tokens round-trip and clear', () async {
    final store = SecureTokenStore(key: SecureTokenStore.legacyKey);
    final tokens = _tokens('a"b', idToken: 'i');
    await store.write(tokens);
    final read = await store.read();
    expect(read!.accessToken, 'a"b');
    expect(read.idToken, 'i');
    expect(read.expiresAt, tokens.expiresAt);
    await store.clear();
    expect(await store.read(), isNull);
  });

  test('each key is its own secret', () async {
    final first = SecureTokenStore(key: SecureTokenStore.keyFor('one'));
    final second = SecureTokenStore(key: SecureTokenStore.keyFor('two'));
    await first.write(_tokens('first'));
    await second.write(_tokens('second'));
    expect((await first.read())!.accessToken, 'first');
    expect((await second.read())!.accessToken, 'second');
    await first.clear();
    expect(await first.read(), isNull);
    expect((await second.read())!.accessToken, 'second');
    expect(SecureTokenStore.keyFor('one'), 'blick.tokens.one');
  });

  test('a corrupt entry throws a FormatException', () async {
    FlutterSecureStorage.setMockInitialValues({
      SecureTokenStore.legacyKey: '!!',
    });
    expect(
      SecureTokenStore(key: SecureTokenStore.legacyKey).read(),
      throwsFormatException,
    );
  });
}
