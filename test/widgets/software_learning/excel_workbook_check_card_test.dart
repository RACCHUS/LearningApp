import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/providers/excel_workbook_check_provider.dart';
import 'package:learning_pwa/services/software_learning/excel_workbook_check_service.dart';
import 'package:learning_pwa/services/software_learning/workbook_file_picker.dart';
import 'package:learning_pwa/widgets/lesson/blocks/practice_prompt_block_widget.dart';
import 'package:learning_pwa/widgets/software_learning/excel_upload_card.dart';
import 'package:learning_pwa/widgets/software_learning/excel_workbook_check_card.dart';

import '../../services/software_learning/excel_workbook_check_service_test.dart'
    show attemptJson;

class FakeApi implements ExcelWorkbookCheckApi {
  FakeApi({this.signedIn = true, this.existing});

  bool signedIn;
  ExcelAttempt? existing;
  final calls = <String>[];
  final uploads = <Uint8List>[];

  /// What the next `start` or `check` does instead of succeeding.
  ExcelCheckFailure? failNext;
  ExcelCheckResult nextResult = const ExcelCheckResult(
    outcome: ExcelCheckOutcome.pass,
    code: 'ok',
    criteria: [
      ExcelCriterion('sheet', true),
      ExcelCriterion('amounts', true),
      ExcelCriterion('formula', true),
      ExcelCriterion('range', true),
    ],
    evidenceRecorded: true,
    attemptFinished: true,
    checksUsed: 1,
    checksAllowed: 5,
  );

  @override
  bool get hasPermanentAccount => signedIn;

  @override
  Future<ExcelAttempt?> current() async {
    calls.add('current');
    return existing;
  }

  @override
  Future<ExcelAttempt> start() async {
    calls.add('start');
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw ExcelCheckException(failure);
    }
    return existing = ExcelAttempt.fromJson(attemptJson())!;
  }

  @override
  Future<void> discard(String attemptId) async {
    calls.add('discard');
  }

  @override
  Future<ExcelCheckResult> check(String attemptId, Uint8List bytes) async {
    calls.add('check');
    uploads.add(bytes);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw ExcelCheckException(failure);
    }
    return nextResult;
  }
}

final _open = ExcelAttempt.fromJson(attemptJson())!;
final _workbook = Uint8List.fromList([0x50, 0x4b, 3, 4]);
DateTime _clock() => DateTime.utc(2026, 12, 4, 10, 5);

Future<void> pumpCard(
  WidgetTester tester,
  FakeApi api, {
  WorkbookPicker? picker,
  bool pickerAvailable = true,
  DateTime Function() now = _clock,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        excelWorkbookCheckApiProvider.overrideWithValue(api),
        excelWorkbookCheckExperimentalProvider.overrideWithValue(true),
        workbookPickerAvailableProvider.overrideWithValue(pickerAvailable),
        workbookPickerProvider.overrideWithValue(
          picker ??
              ({required int maxBytes}) async => PickedWorkbook(
                name: 'Budget.xlsx',
                size: _workbook.length,
                bytes: _workbook,
              ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ExcelWorkbookCheckCard(now: now)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a guest is asked to sign in and can start nothing', (
    tester,
  ) async {
    final api = FakeApi(signedIn: false);
    await pumpCard(tester, api);

    expect(find.textContaining('Sign in with an account'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Get my amounts'), findsNothing);
    expect(find.textContaining('Choose workbook'), findsNothing);
    expect(api.calls, ['current']);
  });

  testWidgets('starting an attempt shows its amounts, steps and the notice '
      'about the file', (tester) async {
    final api = FakeApi();
    await pumpCard(tester, api);

    expect(find.text('Experimental'), findsOneWidget);
    expect(find.textContaining('Choose workbook'), findsNothing);
    await tester.tap(find.text('Get my amounts'));
    await tester.pumpAndSettle();

    expect(api.calls, ['current', 'start']);
    for (final cell in ExcelAttempt.amountCells) {
      expect(find.text(cell), findsOneWidget);
    }
    expect(find.text('20'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    expect(find.textContaining('Name the sheet Budget'), findsOneWidget);
    expect(
      find.textContaining('checked, and discarded. It is not stored'),
      findsOneWidget,
    );
    expect(find.textContaining('Checks left: 5 of 5'), findsOneWidget);
    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
  });

  testWidgets('an open attempt is resumed without starting another', (
    tester,
  ) async {
    final api = FakeApi(existing: _open);
    await pumpCard(tester, api);

    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
    expect(find.text('Get my amounts'), findsNothing);
    expect(api.calls, ['current']);
  });

  testWidgets('a correct workbook: uploaded once, result shown, attempt '
      'finished', (tester) async {
    final api = FakeApi(existing: _open);
    await pumpCard(tester, api);

    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();

    expect(api.calls, ['current', 'check']);
    expect(api.uploads.single, _workbook);
    expect(find.text('Checked: correct'), findsOneWidget);
    expect(find.text(excelCheckHint('ok')), findsOneWidget);
    expect(find.textContaining('Saved to your skill record'), findsOneWidget);
    expect(find.text('A sheet named Budget'), findsOneWidget);
    expect(find.text('The formula adds each amount once'), findsOneWidget);
    expect(find.text('Choose workbook (.xlsx)'), findsNothing);
    expect(find.text('Practise again with new numbers'), findsOneWidget);
  });

  testWidgets('a typed total: "Not yet", saved, and the attempt cannot be '
      'retried', (tester) async {
    final api = FakeApi(existing: _open)
      ..nextResult = const ExcelCheckResult(
        outcome: ExcelCheckOutcome.fail,
        code: 'total_typed',
        criteria: [
          ExcelCriterion('sheet', true),
          ExcelCriterion('amounts', true),
          ExcelCriterion('formula', false),
          ExcelCriterion('range', null),
        ],
        evidenceRecorded: true,
        attemptFinished: true,
        checksUsed: 1,
        checksAllowed: 5,
      );
    await pumpCard(tester, api);

    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();

    expect(find.text('Not yet'), findsOneWidget);
    expect(find.text(excelCheckHint('total_typed')), findsOneWidget);
    expect(find.text('C10 is a formula (not met)'), findsOneWidget);
    expect(
      find.text('The formula adds each amount once (not checked)'),
      findsOneWidget,
    );
    expect(find.textContaining('saved to your skill record'), findsOneWidget);
    expect(find.text('Choose workbook (.xlsx)'), findsNothing);

    // Trying again is a new attempt; the finished one is not discarded.
    await tester.tap(find.text('Try again with new numbers'));
    await tester.pumpAndSettle();
    expect(api.calls, ['current', 'check', 'start']);
    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
  });

  testWidgets('a setup hint keeps the attempt open and says what to fix', (
    tester,
  ) async {
    final api = FakeApi(existing: _open)
      ..nextResult = const ExcelCheckResult(
        outcome: ExcelCheckOutcome.setup,
        code: 'sheet_missing',
        criteria: [],
        evidenceRecorded: false,
        attemptFinished: false,
        checksUsed: 1,
        checksAllowed: 5,
      );
    await pumpCard(tester, api);

    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();

    expect(find.text('Put this right, save, and upload again'), findsOneWidget);
    expect(find.text(excelCheckHint('sheet_missing')), findsOneWidget);
    expect(find.textContaining('Checks left: 4 of 5'), findsOneWidget);
    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
    expect(find.textContaining('skill record as checked'), findsNothing);
  });

  testWidgets('a file over the limit is not read or uploaded', (tester) async {
    final api = FakeApi(existing: _open);
    await pumpCard(
      tester,
      api,
      picker: ({required int maxBytes}) async {
        expect(maxBytes, 1048576);
        return const PickedWorkbook(name: 'Big.xlsx', size: 5000000);
      },
    );

    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();

    expect(api.calls, ['current']);
    expect(find.text(excelCheckHint('too_large')), findsOneWidget);
    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
  });

  testWidgets('cancelling the file chooser changes nothing', (tester) async {
    final api = FakeApi(existing: _open);
    await pumpCard(
      tester,
      api,
      picker: ({required int maxBytes}) async => null,
    );

    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();

    expect(api.calls, ['current']);
    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
  });

  testWidgets('server trouble is explained and the attempt stays usable', (
    tester,
  ) async {
    final api = FakeApi(existing: _open)
      ..failNext = ExcelCheckFailure.unavailable;
    await pumpCard(tester, api);

    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();

    expect(
      find.text(excelFailureMessage(ExcelCheckFailure.unavailable)),
      findsOneWidget,
    );
    expect(find.text('Choose workbook (.xlsx)'), findsOneWidget);
  });

  testWidgets('switched off while the card is open: says so, nothing shown '
      'as checked', (tester) async {
    final api = FakeApi()..failNext = ExcelCheckFailure.off;
    await pumpCard(tester, api);

    await tester.tap(find.text('Get my amounts'));
    await tester.pumpAndSettle();

    expect(
      find.text(excelFailureMessage(ExcelCheckFailure.off)),
      findsOneWidget,
    );
    expect(find.text('Choose workbook (.xlsx)'), findsNothing);
  });

  testWidgets('an attempt that ran out of time offers new amounts only', (
    tester,
  ) async {
    final api = FakeApi(existing: _open);
    await pumpCard(tester, api, now: () => DateTime.utc(2026, 12, 4, 10, 46));

    expect(
      find.text(excelFailureMessage(ExcelCheckFailure.expired)),
      findsOneWidget,
    );
    expect(find.text('Choose workbook (.xlsx)'), findsNothing);

    await tester.tap(find.text('Get new amounts'));
    await tester.pumpAndSettle();
    expect(api.calls, ['current', 'discard', 'start']);
  });

  testWidgets('an attempt with no checks left offers new amounts only', (
    tester,
  ) async {
    final api = FakeApi(
      existing: ExcelAttempt.fromJson(
        attemptJson(
          checksUsed: 5,
          lastOutcome: 'setup',
          lastCode: 'amounts_different',
        ),
      ),
    );
    await pumpCard(tester, api);

    expect(
      find.text(excelFailureMessage(ExcelCheckFailure.limit)),
      findsOneWidget,
    );
    expect(find.text('Choose workbook (.xlsx)'), findsNothing);
    expect(find.text('Get new amounts'), findsOneWidget);
  });

  testWidgets('where no file chooser exists the button is disabled and says '
      'why', (tester) async {
    final api = FakeApi(existing: _open);
    await pumpCard(tester, api, pickerAvailable: false);

    expect(
      find.text('Uploading a workbook is available in the web app.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Choose workbook (.xlsx)'));
    await tester.pumpAndSettle();
    expect(api.calls, ['current']);
  });

  test('every hint code the checker can return has its own wording', () {
    const codes = [
      'ok',
      'total_typed',
      'range_missing_rows',
      'range_extra_cells',
      'range_includes_total',
      'range_counted_twice',
      'sheet_missing',
      'amounts_missing',
      'amounts_text',
      'amounts_formula',
      'amounts_not_numbers',
      'amounts_different',
      'total_missing',
      'formula_unsupported',
      'formula_external',
      'empty',
      'too_large',
      'not_xlsx',
      'password_protected',
      'macros',
      'linked_workbook',
      'not_a_workbook',
      'archive_damaged',
    ];
    final fallback = excelCheckHint('archive_unsupported');
    expect(excelCheckHint('workbook_unsupported'), fallback);
    expect(excelCheckHint('a code from a newer server'), fallback);
    final seen = <String>{};
    for (final code in codes) {
      final hint = excelCheckHint(code);
      expect(hint, isNot(fallback), reason: code);
      expect(seen.add(hint), isTrue, reason: '$code repeats another hint');
    }
    expect(
      excelCheckHint('workbook_damaged'),
      excelCheckHint('archive_damaged'),
    );
    for (final failure in ExcelCheckFailure.values) {
      expect(excelFailureMessage(failure), isNotEmpty);
    }
  });

  group('in the lesson', () {
    final block = LessonBlock(
      id: 'b1',
      lessonId: 'l1',
      blockType: LessonBlockType.practicePrompt,
      sortOrder: 4,
      createdAt: DateTime.utc(2026, 12, 4),
      updatedAt: DateTime.utc(2026, 12, 4),
      content: const {
        'prompt': 'Build the Budget sheet.',
        'exercise_id': 'excel-budget-total-v1',
      },
      metadata: const {'practice_type': 'excel_workbook_upload'},
    );

    Future<void> pumpBlock(WidgetTester tester, {required bool on}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            excelWorkbookCheckEnabledProvider.overrideWithValue(on),
            excelWorkbookCheckExperimentalProvider.overrideWithValue(true),
            excelWorkbookCheckApiProvider.overrideWithValue(FakeApi()),
            workbookPickerAvailableProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PracticePromptBlockWidget(block: block),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('switch on: the server check is offered', (tester) async {
      await pumpBlock(tester, on: true);
      expect(find.byType(ExcelWorkbookCheckCard), findsOneWidget);
      expect(find.byType(ExcelUploadCard), findsNothing);
    });

    testWidgets('switch off: no server check, and no way to upload', (
      tester,
    ) async {
      await pumpBlock(tester, on: false);
      expect(find.byType(ExcelWorkbookCheckCard), findsNothing);
      expect(find.text('Get my amounts'), findsNothing);
      expect(find.textContaining('Build the Budget sheet.'), findsOneWidget);
    });
  });
}
