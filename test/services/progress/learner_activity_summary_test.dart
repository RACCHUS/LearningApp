import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/progress/learner_activity_summary.dart';

LearnerActivityRow row(
  String day, {
  String id = 'prog_01_variables',
  String kind = 'bundled_asset_lesson',
  String version = 'unversioned',
  bool completed = false,
  int? seconds,
  String? updatedAt,
}) => LearnerActivityRow.fromJson({
  'content_kind': kind,
  'content_id': id,
  'version_key': version,
  'reporting_date_utc': day,
  'completed': completed,
  'active_seconds': seconds,
  'updated_at': updatedAt ?? '${day}T12:00:00+00:00',
});

void main() {
  final now = DateTime.utc(2026, 12, 1, 15);

  group('ANA-002 learner activity summary', () {
    test('no rows is an empty summary with unknown time', () {
      final s = summarizeLearnerActivity(const [], nowUtc: now);
      expect(s.startedLessons, 0);
      expect(s.completedLessons, 0);
      expect(s.measuredSeconds, isNull);
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 0);
    });

    test('unmeasured rows leave time unknown, never zero', () {
      final s = summarizeLearnerActivity([
        row('2026-12-01', completed: true),
      ], nowUtc: now);
      expect(s.measuredSeconds, isNull);
      expect(s.completedLessons, 1);
    });

    test('measured seconds are summed across lessons and days', () {
      final s = summarizeLearnerActivity([
        row('2026-11-30', seconds: 120),
        row('2026-12-01', seconds: 45),
        row('2026-12-01', id: 'prog_02_control_flow'),
        row('2026-12-01', id: 'prog_03_functions', seconds: 0),
      ], nowUtc: now);
      expect(s.measuredSeconds, 165);
    });

    test('completion follows the latest row, so un-completing counts', () {
      final s = summarizeLearnerActivity([
        row('2026-11-29', completed: true),
        row('2026-12-01', completed: false),
        row('2026-11-30', id: 'prog_02_control_flow', completed: true),
      ], nowUtc: now);
      expect(s.startedLessons, 2);
      expect(s.completedLessons, 1);
      expect(s.lessons.first.contentId, 'prog_01_variables');
      expect(s.lessons.first.completed, isFalse);
    });

    test('same content id under different kinds stays distinct', () {
      final s = summarizeLearnerActivity([
        row('2026-12-01', id: 'x', kind: 'bundled_asset_lesson'),
        row('2026-12-01', id: 'x', kind: 'curriculum_node_lesson'),
      ], nowUtc: now);
      expect(s.startedLessons, 2);
    });

    test('versions of one lesson count once, latest day wins', () {
      final s = summarizeLearnerActivity([
        row('2026-11-28', version: 'v1', completed: true),
        row('2026-11-30', version: 'v2', completed: false),
      ], nowUtc: now);
      expect(s.startedLessons, 1);
      expect(s.completedLessons, 0);
    });

    test('streak counts consecutive UTC days ending today', () {
      final s = summarizeLearnerActivity([
        row('2026-11-27'),
        row('2026-11-29'),
        row('2026-11-30'),
        row('2026-12-01'),
        row('2026-12-01', id: 'other'),
      ], nowUtc: now);
      expect(s.currentStreak, 3);
      expect(s.longestStreak, 3);
    });

    test('streak stays current through today until a full day is missed', () {
      final yesterday = summarizeLearnerActivity([
        row('2026-11-29'),
        row('2026-11-30'),
      ], nowUtc: now);
      expect(yesterday.currentStreak, 2);

      final lapsed = summarizeLearnerActivity([
        row('2026-11-28'),
        row('2026-11-29'),
      ], nowUtc: now);
      expect(lapsed.currentStreak, 0);
      expect(lapsed.longestStreak, 2);
    });

    test('longest streak is the longest historical run', () {
      final s = summarizeLearnerActivity([
        for (final d in [
          '2026-10-01',
          '2026-10-02',
          '2026-10-03',
          '2026-10-04',
        ])
          row(d),
        row('2026-12-01'),
      ], nowUtc: now);
      expect(s.longestStreak, 4);
      expect(s.currentStreak, 1);
    });

    test('streak run crosses a month boundary', () {
      final s = summarizeLearnerActivity([
        row('2026-11-30'),
        row('2026-12-01'),
      ], nowUtc: now);
      expect(s.currentStreak, 2);
    });

    test('identical inputs always give identical results (no randomness)', () {
      final rows = [row('2026-11-30'), row('2026-12-01', completed: true)];
      final a = summarizeLearnerActivity(rows, nowUtc: now);
      final b = summarizeLearnerActivity(rows, nowUtc: now);
      expect(a.longestStreak, b.longestStreak);
      expect(a.currentStreak, b.currentStreak);
      expect(a.completedLessons, b.completedLessons);
    });
  });
}
