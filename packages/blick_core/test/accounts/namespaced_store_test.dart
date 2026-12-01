// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

import '../inbox/support.dart';

class RecordingKeyValueStore extends MemoryKeyValueStore {
  final Set<String> keysSet = {};

  @override
  Future<void> setString(String key, String value) {
    keysSet.add(key);
    return super.setString(key, value);
  }
}

void main() {
  test(
    'keys are namespaced by account and clear removes only that account',
    () async {
      final inner = MemoryKeyValueStore();
      final a = NamespacedStore(inner, 'A'), b = NamespacedStore(inner, 'B');
      await a.setString('starredSenders', 'x');
      await b.setString('starredSenders', 'y');
      await inner.setString('blick.accounts', 'kept');

      expect(inner.getString('blick.account.A.starredSenders'), 'x');
      await a.clear();

      expect(a.getString('starredSenders'), isNull);
      expect(b.getString('starredSenders'), 'y');
      expect(inner.getString('blick.accounts'), 'kept');
    },
  );

  test('remove deletes the namespaced key', () async {
    final inner = MemoryKeyValueStore();
    final a = NamespacedStore(inner, 'A');
    await a.setString('k', 'v');

    await a.remove('k');

    expect(inner.getString('blick.account.A.k'), isNull);
  });

  test('inboxStoreKeys covers every key a demo inbox writes', () async {
    final recording = RecordingKeyValueStore();
    final now = DateTime(2026, 11, 26, 10);
    final demo = DemoGraphApi(now: () => now);
    final inbox = Inbox(
      graph: demo,
      notifier: FakeNotifier(),
      store: recording,
      now: () => now,
      delay: FakeDelay().call,
    );

    await inbox.refresh();
    final email = inbox.summary!.emails.first;
    await inbox.star(email);
    await inbox.setPresence(Presence.busy);
    await inbox.remind(email, now.add(const Duration(hours: 2)));
    await inbox.setShowingAllEmails(true);

    expect(recording.keysSet, isNotEmpty);
    expect(recording.keysSet, everyElement(isIn(inboxStoreKeys)));
  });
}
