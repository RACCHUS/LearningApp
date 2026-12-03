import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// The Excel Budget exercise as the server issued it for one attempt
/// (`public.sl_issue_excel_budget_attempt`). The amounts are practice data
/// the learner types into Excel; nothing here is an answer.
class ExcelAttempt {
  const ExcelAttempt({
    required this.id,
    required this.amounts,
    required this.expiresAt,
    required this.status,
    required this.checksUsed,
    required this.checksAllowed,
    required this.maxBytes,
    this.lastResult,
  });

  /// null when [raw] is not an attempt this build understands.
  static ExcelAttempt? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['attempt_id'];
    final inputs = raw['inputs'];
    final expires = DateTime.tryParse('${raw['expires_at']}');
    if (id is! String || inputs is! Map || expires == null) return null;
    if (raw['exercise_id'] != exerciseId || raw['checker_version'] != 2) {
      return null;
    }
    final amounts = <String, num>{};
    for (final cell in amountCells) {
      final value = inputs[cell];
      if (value is! num) return null;
      amounts[cell] = value;
    }
    int n(Object? v, int fallback) => v is num ? v.toInt() : fallback;
    final outcome = ExcelCheckOutcome.fromCode(raw['last_outcome']);
    return ExcelAttempt(
      id: id,
      amounts: amounts,
      expiresAt: expires.toUtc(),
      status: '${raw['status']}',
      checksUsed: n(raw['checks_used'], 0),
      checksAllowed: n(raw['checks_allowed'], 5),
      maxBytes: n(raw['max_bytes'], 1024 * 1024),
      lastResult: outcome == null
          ? null
          : ExcelCheckResult(
              outcome: outcome,
              code: '${raw['last_code']}',
              criteria: ExcelCriterion.listFromJson(raw['last_criteria']),
              evidenceRecorded: raw['evidence_recorded'] == true,
              attemptFinished: raw['status'] == 'processed',
              checksUsed: n(raw['checks_used'], 0),
              checksAllowed: n(raw['checks_allowed'], 5),
            ),
    );
  }

  static const exerciseId = 'excel-budget-total-v1';
  static const amountCells = ['C2', 'C3', 'C4', 'C5', 'C6', 'C7', 'C8', 'C9'];

  final String id;

  /// C2..C9, in order.
  final Map<String, num> amounts;
  final DateTime expiresAt;
  final String status;
  final int checksUsed;
  final int checksAllowed;
  final int maxBytes;

  /// The latest check of this attempt, so it can be shown after a reload.
  final ExcelCheckResult? lastResult;

  /// A pass or a fail was recorded; this attempt cannot be checked again.
  bool get finished => status != 'issued';
  int get checksLeft => (checksAllowed - checksUsed).clamp(0, checksAllowed);
  bool expiredAt(DateTime now) => !now.toUtc().isBefore(expiresAt);

  ExcelAttempt afterCheck(ExcelCheckResult result) => ExcelAttempt(
    id: id,
    amounts: amounts,
    expiresAt: expiresAt,
    status: result.attemptFinished ? 'processed' : status,
    checksUsed: result.checksUsed ?? checksUsed + 1,
    checksAllowed: result.checksAllowed ?? checksAllowed,
    maxBytes: maxBytes,
    lastResult: result,
  );
}

enum ExcelCheckOutcome {
  /// Every criterion holds. Recorded as evidence.
  pass,

  /// The workbook is in order but the total is not right. Recorded.
  fail,

  /// Something to put right first. Says nothing about the skill.
  setup,

  /// The total uses something the check cannot verify.
  inconclusive,

  /// The file could not be opened safely or is not a workbook.
  rejected;

  static ExcelCheckOutcome? fromCode(Object? code) => switch (code) {
    'pass' => pass,
    'fail' => fail,
    'setup' => setup,
    'inconclusive' => inconclusive,
    'rejected' => rejected,
    _ => null,
  };
}

class ExcelCriterion {
  const ExcelCriterion(this.id, this.passed);

  static List<ExcelCriterion> listFromJson(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (item is Map && item['id'] is String)
          ExcelCriterion(
            item['id'] as String,
            item['passed'] is bool ? item['passed'] as bool : null,
          ),
  ];

  final String id;

  /// null: not reached, because an earlier criterion did not hold.
  final bool? passed;
}

class ExcelCheckResult {
  const ExcelCheckResult({
    required this.outcome,
    required this.code,
    required this.criteria,
    required this.evidenceRecorded,
    required this.attemptFinished,
    this.checksUsed,
    this.checksAllowed,
  });

  static ExcelCheckResult? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final outcome = ExcelCheckOutcome.fromCode(raw['outcome']);
    if (outcome == null || raw['code'] is! String) return null;
    int? n(Object? v) => v is num ? v.toInt() : null;
    return ExcelCheckResult(
      outcome: outcome,
      code: raw['code'] as String,
      criteria: ExcelCriterion.listFromJson(raw['criteria']),
      evidenceRecorded: raw['evidence_recorded'] == true,
      attemptFinished: raw['attempt_finished'] == true,
      checksUsed: n(raw['checks_used']),
      checksAllowed: n(raw['checks_allowed']),
    );
  }

  final ExcelCheckOutcome outcome;

  /// Stable hint code from the checker. Never workbook content.
  final String code;
  final List<ExcelCriterion> criteria;
  final bool evidenceRecorded;
  final bool attemptFinished;
  final int? checksUsed;
  final int? checksAllowed;
}

/// Why starting an attempt or checking a workbook did not happen. Codes come
/// from the `excel-workbook-check` Edge Function and the `sl_*` functions.
enum ExcelCheckFailure {
  /// Switched off, or not set up.
  off,
  signInRequired,

  /// A guest session; a permanent account is needed.
  accountRequired,

  /// Two attempts are already open on this account.
  attemptOpen,
  dailyLimit,

  /// The attempt ran out of time.
  expired,

  /// All checks of this attempt are used.
  limit,
  tooSoon,

  /// The attempt already has its result.
  finished,
  tooLarge,
  empty,

  /// The attempt no longer exists (removed, or from another session).
  notFound,

  /// Server or connection trouble; trying again may work.
  unavailable;

  static ExcelCheckFailure fromCode(String? code) => switch (code) {
    'feature_off' || 'not_configured' || 'stale_checker' => off,
    'not_signed_in' ||
    'sign_in_required' ||
    'session_ended' ||
    'session' => signInRequired,
    'account_required' => accountRequired,
    'attempt_open' => attemptOpen,
    'daily_limit' => dailyLimit,
    'expired' => expired,
    'limit' => limit,
    'too_soon' => tooSoon,
    'finished' => finished,
    'too_large' => tooLarge,
    'empty' => empty,
    'not_found' => notFound,
    _ => unavailable,
  };
}

class ExcelCheckException implements Exception {
  const ExcelCheckException(this.failure);

  final ExcelCheckFailure failure;

  @override
  String toString() => 'ExcelCheckException(${failure.name})';
}

/// Talks to the server. The workbook goes to the `excel-workbook-check` Edge
/// Function, which checks it in memory and does not keep it.
abstract class ExcelWorkbookCheckApi {
  /// Whether a permanent (not guest) account is signed in on this device.
  bool get hasPermanentAccount;

  /// The newest unexpired attempt of this session, or null.
  Future<ExcelAttempt?> current();

  /// Starts an attempt with fresh amounts. Throws [ExcelCheckException].
  Future<ExcelAttempt> start();

  /// Removes an attempt record. What it already proved stays recorded.
  Future<void> discard(String attemptId);

  /// Uploads [bytes] for checking. Throws [ExcelCheckException].
  Future<ExcelCheckResult> check(String attemptId, Uint8List bytes);
}

class SupabaseExcelWorkbookCheckApi implements ExcelWorkbookCheckApi {
  SupabaseExcelWorkbookCheckApi(this._client);

  final SupabaseClient _client;

  @override
  bool get hasPermanentAccount {
    final user = _client.auth.currentUser;
    return user != null && !user.isAnonymous;
  }

  @override
  Future<ExcelAttempt?> current() async {
    if (!hasPermanentAccount) return null;
    try {
      return ExcelAttempt.fromJson(
        await _client.rpc('sl_current_excel_budget_attempt'),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ExcelAttempt> start() async {
    try {
      final attempt = ExcelAttempt.fromJson(
        await _client.rpc('sl_issue_excel_budget_attempt'),
      );
      if (attempt == null) {
        throw const ExcelCheckException(ExcelCheckFailure.unavailable);
      }
      return attempt;
    } on PostgrestException catch (e) {
      throw ExcelCheckException(ExcelCheckFailure.fromCode(e.message));
    } on ExcelCheckException {
      rethrow;
    } catch (_) {
      throw const ExcelCheckException(ExcelCheckFailure.unavailable);
    }
  }

  @override
  Future<void> discard(String attemptId) async {
    try {
      await _client.rpc(
        'sl_delete_excel_budget_attempt',
        params: {'p_attempt_id': attemptId},
      );
    } catch (_) {
      // Best effort: an attempt record also expires on its own.
    }
  }

  @override
  Future<ExcelCheckResult> check(String attemptId, Uint8List bytes) async {
    try {
      final res = await _client.functions.invoke(
        'excel-workbook-check',
        headers: {'x-attempt-id': attemptId},
        body: bytes,
      );
      final result = ExcelCheckResult.fromJson(res.data);
      if (result == null) {
        throw const ExcelCheckException(ExcelCheckFailure.unavailable);
      }
      return result;
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? '${details['code']}' : null;
      throw ExcelCheckException(ExcelCheckFailure.fromCode(code));
    } on ExcelCheckException {
      rethrow;
    } catch (_) {
      throw const ExcelCheckException(ExcelCheckFailure.unavailable);
    }
  }
}
