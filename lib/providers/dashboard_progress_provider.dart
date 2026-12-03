import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/lesson_progress.dart' show isLegacyProgressLessonId;
import '../services/analytics/feature_failures.dart';
import '../services/progress/learner_activity_summary.dart';
import 'available_lessons_provider.dart';
import 'lessons_provider.dart';
import 'product_telemetry_provider.dart';
import 'study_set_provider.dart';

/// Aggregated progress for the Progress tab (ANA-002). Every figure comes from
/// a real source: the canonical `learner_activity_progress` projection, the
/// course's lessons (`course_lessons`), and the learner's study sets. See
/// docs/analytics/ANA_004_PROGRESS_SOURCE_INVENTORY.md for the KPI sources. Nothing is sampled or
/// randomized.
class DashboardProgress {
  /// Lessons with any recorded activity (the denominator for completion).
  final int totalLessons;
  final int completedLessons;

  /// Courses with activity in at least one of their lessons; a course is
  /// complete when every one of its lessons is complete (ANA-004).
  final int totalCourses;
  final int completedCourses;
  final int totalStudySets;
  final int studySetSessionsCompleted;

  /// Merged measured study seconds; null means not measured (not zero).
  final int? totalStudySeconds;
  final int currentStreak;
  final int longestStreak;
  final List<RecentActivity> recentActivities;

  const DashboardProgress({
    this.totalLessons = 0,
    this.completedLessons = 0,
    this.totalCourses = 0,
    this.completedCourses = 0,
    this.totalStudySets = 0,
    this.studySetSessionsCompleted = 0,
    this.totalStudySeconds,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.recentActivities = const [],
  });

  double get lessonProgress =>
      totalLessons > 0 ? completedLessons / totalLessons : 0.0;
  double get courseProgress =>
      totalCourses > 0 ? completedCourses / totalCourses : 0.0;

  bool get isStudyTimeMeasured => totalStudySeconds != null;

  String get formattedTime {
    final seconds = totalStudySeconds;
    if (seconds == null) return 'Not measured';
    if (seconds > 0 && seconds < 60) return '<1m';
    final totalMinutes = seconds ~/ 60;
    if (totalMinutes < 60) return '${totalMinutes}m';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
  }
}

/// Recent activity entry
class RecentActivity {
  final String title;
  final String type; // 'lesson', 'study_set'
  final DateTime timestamp;
  final double? progress;
  final String? id;

  const RecentActivity({
    required this.title,
    required this.type,
    required this.timestamp,
    this.progress,
    this.id,
  });
}

const _pageSize = 1000;
const _maxPages = 50;

/// The signed-in learner's own projection rows (RLS: owner-only SELECT).
/// Paged so PostgREST's row cap cannot silently truncate totals. Failures
/// surface as errors, never as an empty history.
Future<List<LearnerActivityRow>> fetchLearnerActivityRows(
  SupabaseClient client,
  String userId,
) async {
  final rows = <LearnerActivityRow>[];
  for (var page = 0; page < _maxPages; page++) {
    final from = page * _pageSize;
    final response = await client
        .from('learner_activity_progress')
        .select(LearnerActivityRow.selectColumns)
        .eq('user_id', userId)
        .order('reporting_date_utc', ascending: false)
        .order('content_kind', ascending: true)
        .order('content_id', ascending: true)
        .order('version_key', ascending: true)
        .range(from, from + _pageSize - 1);
    final batch = (response as List).cast<Map<String, dynamic>>();
    rows.addAll(batch.map(LearnerActivityRow.fromJson));
    if (batch.length < _pageSize) return rows;
  }
  throw StateError('Learner activity history exceeds the display limit');
}

/// Display titles for lesson ids. Missing titles are non-critical.
Future<Map<String, String>> _lessonTitles(Ref ref, List<String> ids) async {
  final titles = <String, String>{};
  for (final lesson in ref.read(lessonsProvider).lessons) {
    titles[lesson.id] = lesson.title;
  }
  try {
    for (final lesson in await ref.read(assetLessonsProvider.future)) {
      titles[lesson.id] = lesson.title;
    }
  } catch (error) {
    debugPrint('Bundled lesson titles unavailable: $error');
  }
  // Only UUID ids can live in `lessons`; one non-UUID value would make
  // Postgres reject the whole `in` filter.
  final missing = ids
      .where((id) => !titles.containsKey(id) && isLegacyProgressLessonId(id))
      .toList();
  if (missing.isEmpty) return titles;
  try {
    final response = await Supabase.instance.client
        .from('lessons')
        .select('id,title')
        .inFilter('id', missing);
    for (final row in (response as List).cast<Map<String, dynamic>>()) {
      final title = row['title'];
      if (title is String) titles[row['id'] as String] = title;
    }
  } catch (error) {
    debugPrint('Lesson titles unavailable: $error');
  }
  return titles;
}

const _recentLimit = 10;
const _inFilterChunk = 100;

/// Lesson ids of every course that contains a lesson the learner has
/// activity for: course id -> all of that course's lesson ids.
///
/// `course_progress.status` is not used: no client path ever moves it past
/// `not_started` (ANA-004 finding).
Future<Map<String, Set<String>>> fetchCourseLessonsFor(
  SupabaseClient client,
  LearnerActivitySummary summary,
) async {
  final studied = summary.lessons
      .map((l) => l.contentId)
      .where(isLegacyProgressLessonId)
      .toSet()
      .toList();
  if (studied.isEmpty) return const {};
  final courseIds = <String>{};
  for (var i = 0; i < studied.length; i += _inFilterChunk) {
    final chunk = studied.sublist(
      i,
      (i + _inFilterChunk).clamp(0, studied.length),
    );
    final rows = await client
        .from('course_lessons')
        .select('course_id')
        .inFilter('lesson_id', chunk);
    for (final row in (rows as List).cast<Map<String, dynamic>>()) {
      courseIds.add(row['course_id'] as String);
    }
  }
  final result = <String, Set<String>>{};
  final ids = courseIds.toList();
  for (var i = 0; i < ids.length; i += _inFilterChunk) {
    final chunk = ids.sublist(i, (i + _inFilterChunk).clamp(0, ids.length));
    final rows = await client
        .from('course_lessons')
        .select('course_id,lesson_id')
        .inFilter('course_id', chunk);
    for (final row in (rows as List).cast<Map<String, dynamic>>()) {
      result
          .putIfAbsent(row['course_id'] as String, () => <String>{})
          .add(row['lesson_id'] as String);
    }
  }
  return result;
}

/// Started = any lesson of the course has activity. Completed = every lesson
/// of the course is complete (by its latest canonical row, any content kind).
({int started, int completed}) summarizeCourseCompletion({
  required Map<String, Set<String>> courseLessons,
  required List<LessonActivityState> lessons,
}) {
  final active = <String>{};
  final done = <String>{};
  for (final lesson in lessons) {
    active.add(lesson.contentId);
    if (lesson.completed) done.add(lesson.contentId);
  }
  var started = 0;
  var completed = 0;
  for (final courseLessonIds in courseLessons.values) {
    if (courseLessonIds.isEmpty || !courseLessonIds.any(active.contains)) {
      continue;
    }
    started++;
    if (courseLessonIds.every(done.contains)) completed++;
  }
  return (started: started, completed: completed);
}

/// Provider for dashboard progress data
final dashboardProgressProvider = FutureProvider<DashboardProgress>((
  ref,
) async {
  final failures = ref.read(featureFailureReporterProvider);
  try {
    return await _loadDashboardProgress(ref);
  } catch (e) {
    failures.report(ObservedFeature.progress, e);
    rethrow;
  }
});

Future<DashboardProgress> _loadDashboardProgress(Ref ref) async {
  final client = Supabase.instance.client;
  final userId = client.auth.currentUser?.id;
  if (userId == null) return const DashboardProgress();
  final studySetState = ref.watch(studySetProvider);

  // Fetched here (not via cached providers) so invalidating this provider
  // after a lesson completes or on Refresh always re-reads the server.
  final rows = await fetchLearnerActivityRows(client, userId);
  final summary = summarizeLearnerActivity(rows, nowUtc: DateTime.now());
  final courseLessons = await fetchCourseLessonsFor(client, summary);

  final recentLessons = summary.lessons.take(_recentLimit).toList();
  final titles = recentLessons.isEmpty
      ? const <String, String>{}
      : await _lessonTitles(
          ref,
          recentLessons.map((l) => l.contentId).toList(growable: false),
        );

  return buildDashboardProgress(
    summary: summary,
    courseLessons: courseLessons,
    studySets: [
      for (final set in studySetState.studySets)
        (id: set.id, title: set.title, updatedAt: set.updatedAt),
    ],
    studySetSessions: studySetState.progressBySetId.values.fold<int>(
      0,
      (sum, p) => sum + p.sessionsCount,
    ),
    lessonTitles: titles,
  );
}

/// Pure assembly of [DashboardProgress] from real sources (unit-tested).
DashboardProgress buildDashboardProgress({
  required LearnerActivitySummary summary,
  required Map<String, Set<String>> courseLessons,
  required List<({String id, String title, DateTime updatedAt})> studySets,
  required int studySetSessions,
  required Map<String, String> lessonTitles,
}) {
  final courses = summarizeCourseCompletion(
    courseLessons: courseLessons,
    lessons: summary.lessons,
  );

  final activities = <RecentActivity>[
    for (final lesson in summary.lessons.take(_recentLimit))
      RecentActivity(
        title: lessonTitles[lesson.contentId] ?? 'Untitled lesson',
        type: 'lesson',
        timestamp: lesson.lastActivityAt,
        // Only completion is known; partial progress is not invented.
        progress: lesson.completed ? 1.0 : null,
        id: lesson.contentId,
      ),
    for (final set in studySets)
      RecentActivity(
        title: set.title,
        type: 'study_set',
        timestamp: set.updatedAt,
        id: set.id,
      ),
  ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));

  return DashboardProgress(
    totalLessons: summary.startedLessons,
    completedLessons: summary.completedLessons,
    totalCourses: courses.started,
    completedCourses: courses.completed,
    totalStudySets: studySets.length,
    studySetSessionsCompleted: studySetSessions,
    totalStudySeconds: summary.measuredSeconds,
    currentStreak: summary.currentStreak,
    longestStreak: summary.longestStreak,
    recentActivities: activities.take(_recentLimit).toList(),
  );
}
