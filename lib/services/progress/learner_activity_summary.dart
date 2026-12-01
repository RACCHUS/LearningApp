/// Learner-facing summary of the canonical `learner_activity_progress`
/// projection (ANA-001B). ANA-002 replaced the old mock `ProgressService`
/// (random streaks, fixed sample courses) with this.
///
/// Rules:
/// - Completion of a lesson is its latest row's `completed` value; the server
///   already folds `lesson_uncompleted` into later rows.
/// - Study time is the sum of server-merged `active_seconds`. Rows with NULL
///   time were not measured; when no row was measured the total is unknown
///   (null), never zero.
/// - Days are the server's UTC reporting days. A streak counts consecutive UTC
///   days with any recorded activity; it stays current until a full UTC day
///   passes with none.
library;

/// One row of `public.learner_activity_progress` (owner-only RLS read).
class LearnerActivityRow {
  final String contentKind;
  final String contentId;
  final String versionKey;
  final DateTime reportingDateUtc;
  final bool completed;
  final int? activeSeconds;
  final DateTime updatedAt;

  const LearnerActivityRow({
    required this.contentKind,
    required this.contentId,
    required this.versionKey,
    required this.reportingDateUtc,
    required this.completed,
    required this.activeSeconds,
    required this.updatedAt,
  });

  /// Columns read by [LearnerActivityRow.fromJson].
  static const selectColumns =
      'content_kind,content_id,version_key,reporting_date_utc,'
      'completed,active_seconds,updated_at';

  factory LearnerActivityRow.fromJson(Map<String, dynamic> json) {
    final day = DateTime.parse('${json['reporting_date_utc']}T00:00:00Z');
    return LearnerActivityRow(
      contentKind: json['content_kind'] as String,
      contentId: json['content_id'] as String,
      versionKey: json['version_key'] as String,
      reportingDateUtc: day,
      completed: json['completed'] == true,
      activeSeconds: (json['active_seconds'] as num?)?.toInt(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }

  /// Lesson identity across versions of the same content row key.
  String get lessonKey => '$contentKind:$contentId';
}

/// Latest known state of one lesson the learner has activity for.
class LessonActivityState {
  final String contentKind;
  final String contentId;
  final bool completed;
  final DateTime lastActivityAt;

  const LessonActivityState({
    required this.contentKind,
    required this.contentId,
    required this.completed,
    required this.lastActivityAt,
  });
}

class LearnerActivitySummary {
  /// Lessons with any recorded activity, most recent first.
  final List<LessonActivityState> lessons;

  /// Merged measured study seconds; null when nothing was measured.
  final int? measuredSeconds;
  final int currentStreak;
  final int longestStreak;

  const LearnerActivitySummary({
    this.lessons = const [],
    this.measuredSeconds,
    this.currentStreak = 0,
    this.longestStreak = 0,
  });

  int get startedLessons => lessons.length;
  int get completedLessons => lessons.where((l) => l.completed).length;
}

LearnerActivitySummary summarizeLearnerActivity(
  Iterable<LearnerActivityRow> rows, {
  required DateTime nowUtc,
}) {
  final latest = <String, LearnerActivityRow>{};
  final days = <DateTime>{};
  int? measured;

  for (final row in rows) {
    days.add(row.reportingDateUtc);
    final seconds = row.activeSeconds;
    if (seconds != null) measured = (measured ?? 0) + seconds;
    final current = latest[row.lessonKey];
    if (current == null || _isLater(row, current)) {
      latest[row.lessonKey] = row;
    }
  }

  final lessons =
      latest.values
          .map(
            (r) => LessonActivityState(
              contentKind: r.contentKind,
              contentId: r.contentId,
              completed: r.completed,
              lastActivityAt: r.updatedAt,
            ),
          )
          .toList()
        ..sort((a, b) => b.lastActivityAt.compareTo(a.lastActivityAt));

  final streaks = _streaks(days, nowUtc.toUtc());
  return LearnerActivitySummary(
    lessons: lessons,
    measuredSeconds: measured,
    currentStreak: streaks.current,
    longestStreak: streaks.longest,
  );
}

bool _isLater(LearnerActivityRow a, LearnerActivityRow b) {
  final byDay = a.reportingDateUtc.compareTo(b.reportingDateUtc);
  if (byDay != 0) return byDay > 0;
  return a.updatedAt.isAfter(b.updatedAt);
}

({int current, int longest}) _streaks(Set<DateTime> days, DateTime nowUtc) {
  if (days.isEmpty) return (current: 0, longest: 0);
  final sorted = days.toList()..sort();
  var longest = 1;
  var run = 1;
  for (var i = 1; i < sorted.length; i++) {
    run = _dayGap(sorted[i - 1], sorted[i]) == 1 ? run + 1 : 1;
    if (run > longest) longest = run;
  }
  // `run` is now the length of the run ending on the latest active day.
  final today = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day);
  final gap = _dayGap(sorted.last, today);
  final current = gap <= 1 ? run : 0;
  return (current: current, longest: longest);
}

/// Whole UTC days from [a] to [b]; both are UTC midnights.
int _dayGap(DateTime a, DateTime b) => (b.difference(a).inHours / 24).round();
