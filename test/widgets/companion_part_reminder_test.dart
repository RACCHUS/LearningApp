import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/services/companion/companion_reminder.dart';
import 'package:learning_pwa/widgets/companion/companion_part_reminder.dart';

class FakeReminderApi implements CompanionReminderApi {
  FakeReminderApi({this.hasDevice = true, this.offline = false, this.due});
  final bool hasDevice;
  final bool offline;
  DateTime? due;
  final asked = <int>[];

  @override
  Future<DateTime?> pending() async => due;

  @override
  Future<DateTime> set(int minutes) async {
    asked.add(minutes);
    if (offline) throw StateError('offline');
    if (!hasDevice) throw const NoReminderDeviceException();
    return due = DateTime(2026, 11, 30, 15, 45);
  }

  @override
  Future<void> cancel() async => due = null;
}

Future<void> pump(WidgetTester tester, FakeReminderApi api, {bool available = true, int minutes = 25}) async {
  tester.view.physicalSize = const Size(700, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: CompanionPartReminder(minutes: minutes)),
      ),
      GoRoute(path: '/settings/reminders', builder: (_, _) => const Scaffold(body: Text('reminder settings'))),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        companionReminderAvailableProvider.overrideWithValue(available),
        companionReminderApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('takes no space for a guest or while reminders are switched off', (tester) async {
    await pump(tester, FakeReminderApi(), available: false);
    expect(find.byKey(const Key('companion_reminder_offer')), findsNothing);
    expect(find.byKey(const Key('companion_reminder_set')), findsNothing);
  });

  testWidgets("offers a reminder for the part's own length and confirms the time", (tester) async {
    final api = FakeReminderApi();
    await pump(tester, api, minutes: 80);
    expect(find.text('Remind me in 1 h 20 min, even if LearningApp is closed'), findsOneWidget);
    await tester.tap(find.byKey(const Key('companion_reminder_offer')));
    await tester.pumpAndSettle();
    expect(api.asked, [80]);
    expect(
      tester.widget<Text>(find.byKey(const Key('companion_reminder_set'))).data,
      'Reminder set for 3:45 PM. It arrives even if LearningApp is closed.',
    );
    expect(find.byKey(const Key('companion_reminder_offer')), findsNothing);
  });

  testWidgets('a pending reminder can be cancelled', (tester) async {
    final api = FakeReminderApi(due: DateTime(2026, 11, 30, 9, 5));
    await pump(tester, api);
    expect(find.textContaining('Reminder set for 9:05 AM'), findsOneWidget);
    await tester.tap(find.byKey(const Key('companion_reminder_cancel')));
    await tester.pumpAndSettle();
    expect(api.due, isNull);
    expect(find.byKey(const Key('companion_reminder_offer')), findsOneWidget);
  });

  testWidgets('without a registered browser it points to Settings and never asks for permission', (tester) async {
    final api = FakeReminderApi(hasDevice: false);
    await pump(tester, api);
    await tester.tap(find.byKey(const Key('companion_reminder_offer')));
    await tester.pumpAndSettle();
    expect(find.text('Reminders are not turned on for this browser yet.'), findsOneWidget);
    expect(find.byKey(const Key('companion_reminder_set')), findsNothing);
    await tester.tap(find.text('Open reminder settings'));
    await tester.pumpAndSettle();
    expect(find.text('reminder settings'), findsOneWidget);
  });

  testWidgets('a failure is said plainly and nothing is shown as set', (tester) async {
    await pump(tester, FakeReminderApi(offline: true));
    await tester.tap(find.byKey(const Key('companion_reminder_offer')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't set the reminder"), findsOneWidget);
    expect(find.byKey(const Key('companion_reminder_set')), findsNothing);
  });

  testWidgets('meets tap-target, label and contrast guidelines at phone width', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, FakeReminderApi(due: DateTime(2026, 11, 30, 9, 5)));
    tester.view.physicalSize = const Size(360, 900);
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
