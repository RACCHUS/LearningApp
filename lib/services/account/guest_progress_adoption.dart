import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/lesson_progress.dart';
import 'package:learning_pwa/utils/account_owner.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a guest did on this device that an account could keep.
class GuestWork {
  /// Goals started as a guest, newest first.
  final List<LearningContext> goals;

  /// Lesson completions and measured study time saved as a guest.
  final int lessonRecords;

  const GuestWork({this.goals = const [], this.lessonRecords = 0});

  bool get isEmpty => goals.isEmpty && lessonRecords == 0;
}

/// What [GuestProgressAdoption.adopt] did.
class AdoptionReport {
  /// Guest goals that became the account's own.
  final int movedGoals;

  /// Guest goals the account already had; the account's goal was kept.
  final int mergedGoals;

  /// Lesson records handed to the account (uploaded by the normal sync).
  final int lessonRecords;

  /// Guest goal id → the account goal it was merged into.
  final Map<String, String> mergedInto;

  const AdoptionReport({
    this.movedGoals = 0,
    this.mergedGoals = 0,
    this.lessonRecords = 0,
    this.mergedInto = const {},
  });
}

/// Moves what a guest did on this device into the account that just signed
/// in, when the learner says so.
///
/// A guest's goals and lesson records are saved under a "no account"
/// placeholder (`local-user`, `local`), and every sync only uploads records
/// owned by the signed-in account, so without this a guest who logs in sees
/// none of it. Adopting re-owns the records on this device; the existing
/// syncs (`LearningContextSyncService`, `ProgressSyncService`) then upload
/// them under the account's own row-level security. Nothing here talks to
/// the server.
///
/// Rules:
/// - Only on the learner's explicit yes ([adopt]); [decline] remembers a no
///   for the work shown, so the same work is not asked about twice.
/// - A goal the account already has (same [LearningContext.dedupeKey] root)
///   keeps the account's own settings. Only its place is taken from the
///   guest when the guest was there more recently, and its last-active time
///   moves forward, never back.
/// - Another account's records are never touched.
class GuestProgressAdoption {
  GuestProgressAdoption({
    required Box<LearningContext> contexts,
    required Box<ResumePointer> pointers,
    required Box<UserProgress> progress,
    Future<SharedPreferences> Function() preferences =
        SharedPreferences.getInstance,
  }) : _contexts = contexts,
       _pointers = pointers,
       _progress = progress,
       _preferences = preferences;

  final Box<LearningContext> _contexts;
  final Box<ResumePointer> _pointers;
  final Box<UserProgress> _progress;
  final Future<SharedPreferences> Function() _preferences;

  /// Where a "no" is remembered, followed by the account id.
  static const declinedKeyPrefix = 'learning.guest_adoption.v1.declined.';

  /// The device-wide active goal (see `LearningContextsNotifier`).
  static const defaultContextKey = 'learning.defaultContextId';

  static bool _isGuestOwner(String owner) => !isAccountId(owner);

  List<LearningContext> _guestGoals() =>
      _contexts.values.where((c) => _isGuestOwner(c.userId)).toList()
        ..sort((a, b) => b.lastActiveAt.compareTo(a.lastActiveAt));

  List<UserProgress> _guestRecords() =>
      _progress.values.where((p) => _isGuestOwner(p.userId)).toList();

  /// Guest work on this device that [accountId] has not yet said no to.
  /// Empty for a guest or placeholder id.
  Future<GuestWork> pending(String accountId) async {
    if (!isAccountId(accountId)) return const GuestWork();
    final goals = _guestGoals();
    final records = _guestRecords();
    if (goals.isEmpty && records.isEmpty) return const GuestWork();

    final declined = await _readDeclined(accountId);
    final newGoals = goals.where((g) => !declined.goalIds.contains(g.id));
    final newRecords = records.where(
      (p) =>
          declined.newestRecord == null ||
          p.date.isAfter(declined.newestRecord!),
    );
    // Asking again about the same work is nagging; new work is a new question.
    if (newGoals.isEmpty && newRecords.isEmpty) return const GuestWork();
    return GuestWork(goals: goals, lessonRecords: records.length);
  }

  /// Remembers that [accountId] chose not to keep the guest work now on this
  /// device. The work stays as it is, for the guest.
  Future<void> decline(String accountId) async {
    if (!isAccountId(accountId)) return;
    final records = _guestRecords();
    DateTime? newest;
    for (final p in records) {
      if (newest == null || p.date.isAfter(newest)) newest = p.date;
    }
    final prefs = await _preferences();
    await prefs.setString(
      '$declinedKeyPrefix$accountId',
      jsonEncode({
        'goal_ids': [for (final g in _guestGoals()) g.id],
        if (newest != null) 'newest_record': newest.toUtc().toIso8601String(),
      }),
    );
  }

  /// Makes the guest work on this device [accountId]'s own.
  Future<AdoptionReport> adopt(String accountId) async {
    if (!isAccountId(accountId)) return const AdoptionReport();

    final accountGoals = <String, LearningContext>{
      for (final c in _contexts.values)
        if (c.userId == accountId) c.dedupeKey: c,
    };
    var moved = 0;
    final mergedInto = <String, String>{};

    for (final guest in _guestGoals()) {
      final owned = guest.copyWith(userId: accountId);
      final existing = accountGoals[owned.dedupeKey];
      if (existing == null) {
        // Same id, so its place and cached outline stay attached.
        await _contexts.put(owned.id, owned);
        accountGoals[owned.dedupeKey] = owned;
        moved++;
        continue;
      }

      // The account already has this goal: keep its settings.
      if (guest.lastActiveAt.isAfter(existing.lastActiveAt)) {
        await _contexts.put(
          existing.id,
          existing.copyWith(lastActiveAt: guest.lastActiveAt),
        );
      }
      final guestPlace = _pointers.get(guest.id);
      final accountPlace = _pointers.get(existing.id);
      if (guestPlace != null &&
          (accountPlace == null ||
              guestPlace.updatedAt.isAfter(accountPlace.updatedAt))) {
        await _pointers.put(
          existing.id,
          ResumePointer(
            contextId: existing.id,
            kind: guestPlace.kind,
            activityId: guestPlace.activityId,
            itemIndex: guestPlace.itemIndex,
            courseId: guestPlace.courseId,
            moduleId: guestPlace.moduleId,
            updatedAt: guestPlace.updatedAt,
          ),
        );
      }
      await _pointers.delete(guest.id);
      await _contexts.delete(guest.id);
      mergedInto[guest.id] = existing.id;
    }

    // Lesson records are separate immutable events with their own ids, so
    // there is nothing to merge: the account gets them and the progress sync
    // uploads them through its validated, idempotent RPC.
    final records = _guestRecords();
    for (final p in records) {
      await _progress.put(p.id, p.copyWith(userId: accountId));
    }

    final prefs = await _preferences();
    final active = prefs.getString(defaultContextKey);
    if (active != null && mergedInto.containsKey(active)) {
      await prefs.setString(defaultContextKey, mergedInto[active]!);
    }
    await prefs.remove('$declinedKeyPrefix$accountId');

    return AdoptionReport(
      movedGoals: moved,
      mergedGoals: mergedInto.length,
      lessonRecords: records.length,
      mergedInto: Map.unmodifiable(mergedInto),
    );
  }

  Future<({Set<String> goalIds, DateTime? newestRecord})> _readDeclined(
    String accountId,
  ) async {
    final prefs = await _preferences();
    final raw = prefs.getString('$declinedKeyPrefix$accountId');
    if (raw == null) return (goalIds: <String>{}, newestRecord: null);
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return (
        goalIds: {for (final id in json['goal_ids'] as List? ?? []) '$id'},
        newestRecord: DateTime.tryParse('${json['newest_record'] ?? ''}'),
      );
    } catch (_) {
      // Unreadable: ask again rather than hide guest work forever.
      return (goalIds: <String>{}, newestRecord: null);
    }
  }
}
