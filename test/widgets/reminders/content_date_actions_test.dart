import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/reminders/content_date.dart';
import 'package:learning_pwa/providers/date_tools_provider.dart';
import 'package:learning_pwa/providers/deadline_reminders_provider.dart';
import 'package:learning_pwa/services/resume/resume_files.dart';
import 'package:learning_pwa/widgets/reminders/content_date_actions.dart';

class _Files implements ResumeFiles {
  final names = <String>[];
  @override
  bool get available => true;
  @override
  Future<bool> download(Uint8List bytes, String fileName, String mimeType) async {
    names.add(fileName);
    return true;
  }

  @override
  Future<Uint8List?> pickJson({int maxBytes = 1024 * 1024}) async => null;
}

final _dates = [
  ContentDate(title: 'Florida FAFSA deadline', date: DateTime(2027, 5, 15)),
  ContentDate(title: 'Federal FAFSA deadline', date: DateTime(2028, 6, 30)),
];

Future<_Files> _pump(WidgetTester tester, {required bool tools, required bool remind, DateTime? today}) async {
  final files = _Files();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      dateToolsEnabledProvider.overrideWithValue(tools),
      deadlineRemindersEnabledProvider.overrideWithValue(remind),
      dateFilesProvider.overrideWithValue(files),
      dateToolsTodayProvider.overrideWithValue(() => today ?? DateTime(2026, 12, 10)),
    ],
    child: MaterialApp(home: Scaffold(body: ContentDateActions(dates: _dates, keyPrefix: 'x'))),
  ));
  await tester.pumpAndSettle();
  return files;
}

void main() {
  testWidgets('off: nothing shows', (tester) async {
    await _pump(tester, tools: false, remind: true);
    expect(find.textContaining('FAFSA'), findsNothing);
  });

  testWidgets('a guest gets Add to calendar only', (tester) async {
    final files = await _pump(tester, tools: true, remind: false);
    expect(find.text('May 15, 2027 · Florida FAFSA deadline'), findsOneWidget);
    expect(find.byKey(const Key('x-remind-0')), findsNothing);
    await tester.tap(find.byKey(const Key('x-calendar-0')));
    await tester.pumpAndSettle();
    expect(files.names, ['florida-fafsa-deadline.ics']);
    expect(find.textContaining('Calendar file saved'), findsOneWidget);
  });

  testWidgets('signed in with reminders: Remind me opens the dialog prefilled', (tester) async {
    await _pump(tester, tools: true, remind: true);
    await tester.tap(find.byKey(const Key('x-remind-1')));
    await tester.pumpAndSettle();
    expect(find.text('Add a date'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Federal FAFSA deadline'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('30, 2028')), findsOneWidget);
  });

  testWidgets('passed dates are left out', (tester) async {
    await _pump(tester, tools: true, remind: true, today: DateTime(2027, 5, 16));
    expect(find.textContaining('Florida FAFSA deadline'), findsNothing);
    expect(find.textContaining('Federal FAFSA deadline'), findsOneWidget);
    await _pump(tester, tools: true, remind: true, today: DateTime(2028, 7, 1));
    expect(find.textContaining('FAFSA'), findsNothing);
  });
}
