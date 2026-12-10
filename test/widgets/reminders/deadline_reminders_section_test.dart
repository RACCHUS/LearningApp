import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:typed_data';

import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/date_tools_provider.dart';
import 'package:learning_pwa/providers/deadline_reminders_provider.dart';
import 'package:learning_pwa/providers/study_reminders_provider.dart';
import 'package:learning_pwa/screens/settings/study_reminders_screen.dart';
import 'package:learning_pwa/services/reminders/deadline_reminder_service.dart';
import 'package:learning_pwa/services/resume/resume_files.dart';
import 'package:learning_pwa/services/study_reminder_service.dart';

class _Push extends WebPushClient {
  @override
  bool get supported => true;
  @override
  String? get timeZone => 'America/New_York';
  @override
  Future<WebPushSubscription?> current() async => null;
}

class _Files implements ResumeFiles {
  final saved = <(String, String, String)>[];
  @override
  bool get available => true;
  @override
  Future<bool> download(Uint8List bytes, String fileName, String mimeType) async {
    saved.add((fileName, mimeType, String.fromCharCodes(bytes)));
    return true;
  }

  @override
  Future<Uint8List?> pickJson({int maxBytes = 1024 * 1024}) async => null;
}

final _files = _Files();

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.initial);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Study extends StudyReminderService {
  @override
  Future<List<StudyReminder>> list() async => const [];
}

class _Dates extends DeadlineReminderService {
  _Dates(this.items);
  final List<DeadlineReminder> items;
  final saves = <Map<String, Object?>>[];
  final deleted = <String>[];

  @override
  Future<List<DeadlineReminder>> list() async => List.of(items);

  @override
  Future<DeadlineReminder> save({
    String? id,
    required String title,
    required DateTime dueOn,
    required List<int> remindDays,
    required String timezone,
    int? repeatMonths,
  }) async {
    saves.add({'id': id, 'title': title, 'dueOn': dueOn, 'days': remindDays, 'timezone': timezone,
      'repeat': repeatMonths});
    final r = DeadlineReminder(
        id: id ?? 'new', title: title, dueOn: dueOn, remindDays: remindDays, timezone: timezone,
        nextFireAt: DateTime.now().add(const Duration(days: 1)), repeatMonths: repeatMonths);
    items
      ..removeWhere((x) => x.id == r.id)
      ..add(r);
    return r;
  }

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
    items.removeWhere((x) => x.id == id);
  }
}

Future<_Dates> _pump(WidgetTester tester,
    {required bool on, List<DeadlineReminder>? items, bool tools = false, bool child = false}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dates = _Dates(items ?? []);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      studyRemindersEnabledProvider.overrideWithValue(true),
      webPushVapidPublicKeyProvider.overrideWithValue('BPublicKey'),
      webPushClientProvider.overrideWithValue(_Push()),
      studyReminderServiceProvider.overrideWithValue(_Study()),
      deadlineRemindersEnabledProvider.overrideWithValue(on),
      deadlineReminderServiceProvider.overrideWithValue(dates),
      dateToolsEnabledProvider.overrideWithValue(tools),
      dateFilesProvider.overrideWithValue(_files),
      isChildProfileProvider.overrideWithValue(child),
      authProvider.overrideWith((ref) => _Auth(AuthInitial())),
    ],
    child: const MaterialApp(home: StudyRemindersScreen()),
  ));
  await tester.pumpAndSettle();
  return dates;
}

void main() {
  testWidgets('off: no dates section and the page keeps its old title', (tester) async {
    await _pump(tester, on: false);
    expect(find.byKey(const Key('deadline-reminders')), findsNothing);
    expect(find.widgetWithText(AppBar, 'Study reminders'), findsOneWidget);
  });

  testWidgets('on: lists dates with when they remind you, and the page is "Reminders"', (tester) async {
    await _pump(tester, on: true, items: [
      DeadlineReminder(
          id: 'd1', title: 'FAFSA', dueOn: DateTime(2027, 5, 15), remindDays: const [1, 7],
          timezone: 'America/New_York', nextFireAt: DateTime(2027, 5, 8, 13)),
    ]);
    expect(find.widgetWithText(AppBar, 'Reminders'), findsOneWidget);
    expect(find.text('Dates to remember'), findsOneWidget);
    expect(find.text('FAFSA'), findsOneWidget);
    expect(find.textContaining('May 15, 2027'), findsOneWidget);
    expect(find.textContaining('Reminds you 1 week before and 1 day before'), findsOneWidget);
    expect(find.text('Turn reminders on for this browser to receive them here.'), findsWidgets);
  });

  testWidgets('add a date: needs a title and a day, saves in this browser\'s time zone', (tester) async {
    final dates = await _pump(tester, on: true);
    await tester.tap(find.byKey(const Key('deadline-add')));
    await tester.pumpAndSettle();
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('deadline-save')));
    expect(save().onPressed, isNull, reason: 'nothing typed yet');
    await tester.enterText(find.byKey(const Key('deadline-title')), 'Nursing exam');
    await tester.tap(find.byKey(const Key('deadline-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('deadline-save')));
    await tester.pumpAndSettle();
    expect(dates.saves.single['title'], 'Nursing exam');
    expect(dates.saves.single['days'], [1, 7]);
    expect(dates.saves.single['timezone'], 'America/New_York');
    expect(find.text('Nursing exam'), findsOneWidget);
  });

  testWidgets('delete a date', (tester) async {
    final dates = await _pump(tester, on: true, items: [
      DeadlineReminder(
          id: 'd1', title: 'FAFSA', dueOn: DateTime(2027, 5, 15), remindDays: const [1],
          timezone: 'UTC'),
    ]);
    expect(find.textContaining('All reminders sent'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete date'));
    await tester.pumpAndSettle();
    expect(dates.deleted, ['d1']);
    expect(find.text('No dates yet.'), findsOneWidget);
  });

  testWidgets('date tools off: no repeat, no long lead times, no calendar', (tester) async {
    await _pump(tester, on: true);
    await tester.tap(find.byKey(const Key('deadline-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('deadline-repeat')), findsNothing);
    expect(find.byKey(const Key('deadline-day-90')), findsNothing);
    expect(find.byKey(const Key('deadline-calendar')), findsNothing);
  });

  testWidgets('date tools on: a repeating renewal 3 months ahead is saved, and a calendar file made', (tester) async {
    final dates = await _pump(tester, on: true, tools: true);
    await tester.tap(find.byKey(const Key('deadline-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('deadline-title')), 'Renew: CNA');
    await tester.tap(find.byKey(const Key('deadline-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deadline-day-90')));
    await tester.tap(find.byKey(const Key('deadline-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every 2 years').last);
    await tester.pumpAndSettle();

    _files.saved.clear();
    await tester.tap(find.byKey(const Key('deadline-calendar')));
    await tester.pumpAndSettle();
    expect(_files.saved, hasLength(1));
    expect(_files.saved.single.$1, 'renew-cna.ics');
    expect(_files.saved.single.$2, 'text/calendar');
    expect(_files.saved.single.$3, contains('RRULE:FREQ=YEARLY;INTERVAL=2'));
    expect(dates.saves, isEmpty, reason: 'the calendar file saves nothing on the server');

    await tester.tap(find.byKey(const Key('deadline-save')));
    await tester.pumpAndSettle();
    expect(dates.saves.single['days'], [1, 7, 90]);
    expect(dates.saves.single['repeat'], 24);
    expect(find.textContaining('Repeats every 2 years'), findsOneWidget);
    expect(find.byKey(const ValueKey('deadline-calendar-new')), findsOneWidget);
  });

  testWidgets('a guest with the date tools on gets a calendar-only card', (tester) async {
    final dates = await _pump(tester, on: false, tools: true);
    expect(find.byKey(const Key('calendar-dates')), findsOneWidget);
    expect(find.textContaining('Log in to get reminders'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calendar-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('deadline-save')), findsNothing, reason: 'nothing is saved in LearningApp');
    await tester.enterText(find.byKey(const Key('deadline-title')), 'Open house');
    await tester.tap(find.byKey(const Key('deadline-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    _files.saved.clear();
    await tester.tap(find.byKey(const Key('deadline-calendar')));
    await tester.pumpAndSettle();
    expect(_files.saved.single.$1, 'open-house.ics');
    expect(find.byType(AlertDialog), findsNothing);
    expect(dates.saves, isEmpty);
  });

  testWidgets('no calendar-only card when dates can be kept, when off, or on a child profile', (tester) async {
    await _pump(tester, on: true, tools: true);
    expect(find.byKey(const Key('calendar-dates')), findsNothing);
    await _pump(tester, on: false, tools: false);
    expect(find.byKey(const Key('calendar-dates')), findsNothing);
    await _pump(tester, on: false, tools: true, child: true);
    expect(find.byKey(const Key('calendar-dates')), findsNothing);
  });
}
