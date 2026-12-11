import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Things you asked for (FIO-6) shows in Settings only while
/// `content.goal_finder_requests` is on and the learner is signed in.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(
    WidgetTester tester, {
    required bool on,
    required bool signedIn,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goalFinderRequestsEnabledProvider.overrideWithValue(on),
          goalRequestHearsBackProvider.overrideWithValue(signedIn),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('switch off: no Things you asked for, even signed in', (
    tester,
  ) async {
    await pump(tester, on: false, signedIn: true);
    expect(find.byKey(const Key('settings-asked-for')), findsNothing);
    expect(find.text('Things you asked for'), findsNothing);
  });

  testWidgets('switch on and signed in: the entry shows', (tester) async {
    await pump(tester, on: true, signedIn: true);
    expect(find.byKey(const Key('settings-asked-for')), findsOneWidget);
  });

  testWidgets('switch on, not signed in: no entry', (tester) async {
    await pump(tester, on: true, signedIn: false);
    expect(find.byKey(const Key('settings-asked-for')), findsNothing);
  });
}
