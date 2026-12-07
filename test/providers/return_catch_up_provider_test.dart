import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/next_action_provider.dart';
import 'package:learning_pwa/providers/return_catch_up_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Phase 6: with `learning.return_catch_up` off (the default) there is no
/// return window and no catch-up plan, so Learn is exactly as before.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('off by default: no window, no plan, nothing stored', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(returnCatchUpEnabledProvider), isFalse);
    expect(await container.read(returnCatchUpWindowProvider.future), isFalse);
    expect(await container.read(activeCatchUpProvider.future), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });

  test('the store keeps one date per learner and can clear it', () async {
    const store = ReturnCatchUpStore();
    final start = DateTime.utc(2026, 12, 20, 9);
    await store.write('learner-a', start);
    expect(await store.read('learner-a'), start);
    expect(await store.read('learner-b'), isNull);
    await store.write('learner-a', null);
    expect(await store.read('learner-a'), isNull);
  });
}
