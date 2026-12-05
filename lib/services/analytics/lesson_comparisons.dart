import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Comparisons of two versions of a lesson (ANA-205), for administrators. The
/// server decides who gets which version and when a score may be seen
/// (`20261213020000_ana_205_lesson_comparisons.sql`).
///
/// Parsing is strict on purpose: a malformed answer must show as unavailable,
/// never as a result.

Never _bad(String what) =>
    throw FormatException('Invalid lesson comparison: $what');

Map<String, dynamic> _map(Object? value, String what) =>
    value is Map ? Map<String, dynamic>.from(value) : _bad(what);

String _text(Object? value, String what) =>
    value is String && value.trim().isNotEmpty ? value : _bad(what);

int _int(Object? value, String what) =>
    value is int && value > 0 ? value : _bad(what);

bool _bool(Object? value, String what) => value is bool ? value : _bad(what);

DateTime? _time(Object? value, String what) => value == null
    ? null
    : (DateTime.tryParse('$value') ?? _bad(what)).toUtc();

double _number(Object? value, String what, {bool share = false}) =>
    value is num && (!share || (value >= 0 && value <= 1))
    ? value.toDouble()
    : _bad(what);

enum ComparisonStatus {
  notStarted('not_started'),

  /// No score may be seen yet.
  waiting('waiting'),
  complete('complete'),

  /// Over before the planned number, with 20 people or more in each group.
  fewerThanPlanned('fewer_than_planned'),
  tooFew('too_few');

  const ComparisonStatus(this.key);
  final String key;
}

/// One group of the result. The shares are null when they would point at a few
/// people.
typedef ComparisonGroup = ({
  int people,
  double score,
  double? answeredShare,
  double? finishedShare,
});

class ComparisonResult {
  const ComparisonResult({
    required this.published,
    required this.other,
    required this.change,
    required this.low,
    required this.high,
  });

  factory ComparisonResult.fromJson(Object? json) {
    final map = _map(json, 'result');
    final groups = _map(map['groups'], 'groups');
    ComparisonGroup group(String key) {
      final g = _map(groups[key], key);
      double? share(String name) =>
          g[name] == null ? null : _number(g[name], name, share: true);
      final people = _int(g['people'], 'people');
      if (people < 20) _bad('small group');
      return (
        people: people,
        score: _number(g['score'], 'score', share: true),
        answeredShare: share('answered_share'),
        finishedShare: share('finished_share'),
      );
    }

    final result = ComparisonResult(
      published: group('published'),
      other: group('other'),
      change: _number(map['change'], 'change'),
      low: _number(map['low'], 'low'),
      high: _number(map['high'], 'high'),
    );
    if (result.low > result.change || result.high < result.change) {
      _bad('range');
    }
    return result;
  }

  final ComparisonGroup published;
  final ComparisonGroup other;

  /// The other version's score minus the published one's, and its 95% range.
  final double change;
  final double low;
  final double high;
}

class LessonComparison {
  const LessonComparison({
    required this.id,
    required this.lessonId,
    required this.lessonTitle,
    required this.question,
    required this.difference,
    required this.reviewedBy,
    required this.questions,
    required this.answerDays,
    required this.peoplePerGroup,
    required this.startedAt,
    required this.endsAt,
    required this.stoppedAt,
    required this.lessonChanged,
    required this.status,
    required this.opened,
    required this.answered,
    required this.uneven,
    required this.otherClearlyWorse,
    required this.result,
  });

  factory LessonComparison.fromJson(Object? json) {
    final map = _map(json, 'comparison');
    final report = _map(map['report'], 'report');
    final status = ComparisonStatus.values
        .where((s) => s.key == report['status'])
        .firstOrNull;
    if (status == null) _bad('status');
    final result = report['result'] == null
        ? null
        : ComparisonResult.fromJson(report['result']);
    final over =
        status == ComparisonStatus.complete ||
        status == ComparisonStatus.fewerThanPlanned;
    if (over != (result != null)) _bad('result before the end');
    final startedAt = _time(map['started_at'], 'started_at');
    final endsAt = _time(map['ends_at'], 'ends_at');
    if ((startedAt == null) != (status == ComparisonStatus.notStarted) ||
        (startedAt == null) != (endsAt == null)) {
      _bad('started_at');
    }
    return LessonComparison(
      id: _text(map['id'], 'id'),
      lessonId: _text(map['lesson_id'], 'lesson_id'),
      lessonTitle: _text(map['lesson_title'], 'lesson_title'),
      question: _text(map['question'], 'question'),
      difference: _text(map['difference'], 'difference'),
      reviewedBy: _text(map['reviewed_by'], 'reviewed_by'),
      questions: _int(map['questions'], 'questions'),
      answerDays: _int(map['answer_days'], 'answer_days'),
      peoplePerGroup: _int(map['people_per_group'], 'people_per_group'),
      startedAt: startedAt,
      endsAt: endsAt,
      stoppedAt: _time(map['stopped_at'], 'stopped_at'),
      lessonChanged: _bool(map['lesson_changed'], 'lesson_changed'),
      status: status,
      opened: AnalyticsCount.fromJson(report['opened']),
      answered: AnalyticsCount.fromJson(report['answered']),
      uneven: _bool(report['uneven'], 'uneven'),
      otherClearlyWorse: _bool(
        report['other_clearly_worse'],
        'other_clearly_worse',
      ),
      result: result,
    );
  }

  final String id;
  final String lessonId;
  final String lessonTitle;

  /// What we want to know, and how the other version differs.
  final String question;
  final String difference;
  final String reviewedBy;

  /// How many questions decide, and how many days each person has to answer.
  final int questions;
  final int answerDays;
  final int peoplePerGroup;
  final DateTime? startedAt;
  final DateTime? endsAt;
  final DateTime? stoppedAt;

  /// The published lesson is no longer the one that was compared.
  final bool lessonChanged;
  final ComparisonStatus status;
  final AnalyticsCount opened;
  final AnalyticsCount answered;

  /// The groups differ in size by more than chance explains.
  final bool uneven;
  final bool otherClearlyWorse;
  final ComparisonResult? result;

  bool givesOut(DateTime now) =>
      startedAt != null &&
      stoppedAt == null &&
      endsAt!.isAfter(now) &&
      !lessonChanged;
}

class LessonComparisons {
  const LessonComparisons({
    required this.asOf,
    required this.switchOn,
    required this.comparisons,
  });

  factory LessonComparisons.fromJson(Object? json) {
    final map = _map(json, 'answer');
    final list = map['comparisons'];
    if (list is! List) _bad('comparisons');
    return LessonComparisons(
      asOf: _time(map['as_of'], 'as_of') ?? _bad('as_of'),
      switchOn: _bool(map['switch_on'], 'switch_on'),
      comparisons: list.map(LessonComparison.fromJson).toList(),
    );
  }

  final DateTime asOf;
  final bool switchOn;
  final List<LessonComparison> comparisons;
}

class LessonComparisonService {
  LessonComparisonService({SupabaseClient? client}) : _supplied = client;

  final SupabaseClient? _supplied;
  SupabaseClient get _client => _supplied ?? Supabase.instance.client;

  Future<LessonComparisons> fetch() async =>
      LessonComparisons.fromJson(await _client.rpc('get_lesson_comparisons'));

  Future<void> start(String id) =>
      _client.rpc('start_lesson_comparison', params: {'p_id': id});

  Future<void> stop(String id) =>
      _client.rpc('stop_lesson_comparison', params: {'p_id': id});
}
