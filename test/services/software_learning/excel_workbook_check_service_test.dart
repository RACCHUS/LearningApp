import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/software_learning/excel_workbook_check_service.dart';

Map<String, dynamic> attemptJson({
  String status = 'issued',
  int checksUsed = 0,
  Object? lastOutcome,
  Object? lastCode,
  Object? lastCriteria,
  bool evidenceRecorded = false,
}) => {
  'attempt_id': 'aaaaaaaa-0000-4000-8000-000000000001',
  'exercise_id': 'excel-budget-total-v1',
  'checker_version': 2,
  'worksheet': 'Budget',
  'target_cell': 'C10',
  'inputs': <String, Object>{
    'C9': 90,
    'C2': 20,
    'C3': 30,
    'C4': 40,
    'C5': 50,
    'C6': 60,
    'C7': 70,
    'C8': 80,
  },
  'issued_at': '2026-12-04T10:00:00+00:00',
  'expires_at': '2026-12-04T10:45:00+00:00',
  'status': status,
  'checks_used': checksUsed,
  'checks_allowed': 5,
  'max_bytes': 1048576,
  'last_outcome': lastOutcome,
  'last_code': lastCode,
  'last_criteria': lastCriteria,
  'evidence_recorded': evidenceRecorded,
};

void main() {
  group('ExcelAttempt.fromJson', () {
    test('reads a new attempt, with the amounts in cell order', () {
      final attempt = ExcelAttempt.fromJson(attemptJson())!;
      expect(attempt.id, 'aaaaaaaa-0000-4000-8000-000000000001');
      expect(attempt.amounts.keys.toList(), ExcelAttempt.amountCells);
      expect(attempt.amounts['C9'], 90);
      expect(attempt.finished, isFalse);
      expect(attempt.checksLeft, 5);
      expect(attempt.maxBytes, 1048576);
      expect(attempt.lastResult, isNull);
      expect(attempt.expiredAt(DateTime.utc(2026, 12, 4, 10, 44, 59)), isFalse);
      expect(attempt.expiredAt(DateTime.utc(2026, 12, 4, 10, 45)), isTrue);
    });

    test('carries the latest check so it can be shown after a reload', () {
      final attempt = ExcelAttempt.fromJson(
        attemptJson(
          status: 'processed',
          checksUsed: 2,
          lastOutcome: 'fail',
          lastCode: 'total_typed',
          lastCriteria: [
            {'id': 'sheet', 'passed': true},
            {'id': 'amounts', 'passed': true},
            {'id': 'formula', 'passed': false},
            {'id': 'range', 'passed': null},
          ],
          evidenceRecorded: true,
        ),
      )!;
      expect(attempt.finished, isTrue);
      expect(attempt.checksLeft, 3);
      final result = attempt.lastResult!;
      expect(result.outcome, ExcelCheckOutcome.fail);
      expect(result.code, 'total_typed');
      expect(result.attemptFinished, isTrue);
      expect(result.evidenceRecorded, isTrue);
      expect(result.criteria.map((c) => c.passed), [true, true, false, null]);
    });

    test('refuses anything it does not understand', () {
      expect(ExcelAttempt.fromJson(null), isNull);
      expect(ExcelAttempt.fromJson('issued'), isNull);
      expect(
        ExcelAttempt.fromJson({...attemptJson(), 'exercise_id': 'other'}),
        isNull,
      );
      expect(
        ExcelAttempt.fromJson({...attemptJson(), 'checker_version': 1}),
        isNull,
      );
      expect(
        ExcelAttempt.fromJson({...attemptJson(), 'expires_at': 'soon'}),
        isNull,
      );
      final missingCell = attemptJson();
      (missingCell['inputs'] as Map).remove('C5');
      expect(ExcelAttempt.fromJson(missingCell), isNull);
      final textAmount = attemptJson();
      (textAmount['inputs'] as Map)['C5'] = '50';
      expect(ExcelAttempt.fromJson(textAmount), isNull);
    });

    test('afterCheck keeps the attempt open for a hint, closes it for a '
        'result', () {
      final attempt = ExcelAttempt.fromJson(attemptJson())!;
      final hinted = attempt.afterCheck(
        const ExcelCheckResult(
          outcome: ExcelCheckOutcome.setup,
          code: 'sheet_missing',
          criteria: [],
          evidenceRecorded: false,
          attemptFinished: false,
          checksUsed: 1,
          checksAllowed: 5,
        ),
      );
      expect(hinted.finished, isFalse);
      expect(hinted.checksLeft, 4);
      expect(hinted.lastResult!.code, 'sheet_missing');

      final passed = hinted.afterCheck(
        const ExcelCheckResult(
          outcome: ExcelCheckOutcome.pass,
          code: 'ok',
          criteria: [],
          evidenceRecorded: true,
          attemptFinished: true,
        ),
      );
      expect(passed.finished, isTrue);
      expect(passed.checksLeft, 3);
    });
  });

  group('ExcelCheckResult.fromJson', () {
    test('reads what the function returns', () {
      final result = ExcelCheckResult.fromJson({
        'outcome': 'pass',
        'code': 'ok',
        'criteria': [
          {'id': 'sheet', 'passed': true},
          {'id': 'amounts', 'passed': true},
          {'id': 'formula', 'passed': true},
          {'id': 'range', 'passed': true},
        ],
        'evidence_recorded': true,
        'attempt_finished': true,
        'checks_used': 1,
        'checks_allowed': 5,
      })!;
      expect(result.outcome, ExcelCheckOutcome.pass);
      expect(result.criteria, hasLength(4));
      expect(result.evidenceRecorded, isTrue);
      expect(result.checksUsed, 1);
    });

    test('refuses an unknown outcome or a missing code', () {
      expect(
        ExcelCheckResult.fromJson({'outcome': 'verified', 'code': 'ok'}),
        isNull,
      );
      expect(ExcelCheckResult.fromJson({'outcome': 'pass'}), isNull);
      expect(ExcelCheckResult.fromJson([]), isNull);
    });

    test('never treats a missing flag as evidence', () {
      final result = ExcelCheckResult.fromJson({
        'outcome': 'pass',
        'code': 'ok',
      })!;
      expect(result.evidenceRecorded, isFalse);
      expect(result.attemptFinished, isFalse);
    });
  });

  test('every server code maps to a failure the card can explain', () {
    const expected = {
      'feature_off': ExcelCheckFailure.off,
      'not_configured': ExcelCheckFailure.off,
      'stale_checker': ExcelCheckFailure.off,
      'not_signed_in': ExcelCheckFailure.signInRequired,
      'sign_in_required': ExcelCheckFailure.signInRequired,
      'session_ended': ExcelCheckFailure.signInRequired,
      'session': ExcelCheckFailure.signInRequired,
      'account_required': ExcelCheckFailure.accountRequired,
      'attempt_open': ExcelCheckFailure.attemptOpen,
      'daily_limit': ExcelCheckFailure.dailyLimit,
      'expired': ExcelCheckFailure.expired,
      'limit': ExcelCheckFailure.limit,
      'too_soon': ExcelCheckFailure.tooSoon,
      'finished': ExcelCheckFailure.finished,
      'too_large': ExcelCheckFailure.tooLarge,
      'empty': ExcelCheckFailure.empty,
      'not_found': ExcelCheckFailure.notFound,
      'unavailable': ExcelCheckFailure.unavailable,
      'upload_interrupted': ExcelCheckFailure.unavailable,
      'something new': ExcelCheckFailure.unavailable,
    };
    expected.forEach((code, failure) {
      expect(ExcelCheckFailure.fromCode(code), failure, reason: code);
    });
    expect(ExcelCheckFailure.fromCode(null), ExcelCheckFailure.unavailable);
  });
}
