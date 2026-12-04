/// The admin analytics reports beside the Overview (ANA-108, ANA-204, MKT-104), read
/// from the protected RPCs in
/// `20261205010000_ana_108_admin_analytics_surfaces.sql`,
/// `20261208010000_ana_204_gap_report.sql`,
/// `20261210010000_ana_201_official_link_journey.sql`,
/// `20261210020000_mkt_104_first_steps.sql`,
/// `20261211010000_ana_202_learning_change.sql`,
/// `20261212030000_ana_403_daily_checks.sql` and
/// `20261213010000_ana_203_simulations.sql`.
///
/// Parsing is strict on purpose: a malformed answer must show as unavailable,
/// never as a zero or a half-filled report.
library;

const _cohortStatuses = {'not_measured', 'small_cohort_suppressed', 'measured'};

Never _bad(String what) =>
    throw FormatException('Invalid analytics report: $what');

Map<String, dynamic> _map(Object? value, String what) =>
    value is Map ? Map<String, dynamic>.from(value) : _bad(what);

int _int(Object? value, String what) =>
    value is int && value >= 0 ? value : _bad(what);

bool _bool(Object? value, String what) => value is bool ? value : _bad(what);

DateTime _time(Object? value, String what) =>
    _timeOrNull(value, what) ?? _bad(what);

DateTime? _timeOrNull(Object? value, String what) => value == null
    ? null
    : (DateTime.tryParse('$value') ?? _bad(what)).toUtc();

/// A UTC day. Without the zone it would be read as local midnight.
DateTime _day(Object? value, String what) =>
    _time('${value}T00:00:00Z', what);

String _cohortStatus(Object? value) =>
    _cohortStatuses.contains(value) ? value! as String : _bad('status');

/// A count of what people did. The server withholds it when one to four people
/// did it, so [people] and [count] are null unless [isMeasured].
class AnalyticsCount {
  const AnalyticsCount._(this.isMeasured, this.isWithheld, this.people, this.count);

  factory AnalyticsCount.fromJson(Object? json) {
    final map = _map(json, 'count');
    switch (map['status']) {
      case 'measured':
        final people = _int(map['people'], 'people');
        final count = _int(map['count'], 'count');
        if (people > 0 && people < 5) _bad('small group');
        return AnalyticsCount._(true, false, people, count);
      case 'withheld' || 'not_measured':
        if (map['people'] != null || map['count'] != null) _bad('withheld count');
        return AnalyticsCount._(false, map['status'] == 'withheld', null, null);
      default:
        _bad('count status');
    }
  }

  final bool isMeasured;
  final bool isWithheld;
  final int? people;
  final int? count;
}

/// A total and what it is made of. [parts] is null when one part is withheld,
/// because the others would give it away.
class AnalyticsBreakdown {
  const AnalyticsBreakdown(this.total, this.parts);

  factory AnalyticsBreakdown.fromJson(Object? json) {
    final map = _map(json, 'breakdown');
    final parts = map['parts'];
    if (parts is! List?) _bad('parts');
    return AnalyticsBreakdown(
      AnalyticsCount.fromJson(map['total']),
      parts?.map((p) {
        final key = _map(p, 'part')['key'];
        final count = AnalyticsCount.fromJson(p);
        if (key is! String || !count.isMeasured) _bad('part');
        return (key: key, count: count);
      }).toList(),
    );
  }

  final AnalyticsCount total;
  final List<({String key, AnalyticsCount count})>? parts;
}

/// Something a report cannot say yet, and why.
typedef UnmeasuredFact = ({String measure, String reason});

List<UnmeasuredFact> _unmeasured(Object? json) {
  if (json is! List) _bad('not_measured');
  return json.map((e) {
    final map = _map(e, 'not_measured');
    final measure = map['measure'];
    final reason = map['reason'];
    if (measure is! String || reason is! String) _bad('not_measured');
    return (measure: measure, reason: reason);
  }).toList();
}

/// How many of our listings have one kind of official link, and when we checked
/// them. Not about people.
typedef OfficialLinkSource = ({
  String kind,
  int listings,
  DateTime? oldestCheck,
  DateTime? newestCheck,
});

List<OfficialLinkSource> _linkSources(Object? json) {
  if (json is! List) _bad('link_sources');
  return json.map((e) {
    final map = _map(e, 'link source');
    final kind = map['key'];
    final listings = _int(map['listings'], 'listings');
    final oldest = _timeOrNull(map['oldest_check'], 'oldest check');
    final newest = _timeOrNull(map['newest_check'], 'newest check');
    if (kind is! String || (listings == 0) != (newest == null)) {
      _bad('link source');
    }
    return (
      kind: kind,
      listings: listings,
      oldestCheck: oldest,
      newestCheck: newest,
    );
  }).toList();
}

/// What people did in LearningApp in the seven days after opening an official
/// link. Counts openings made from [from] to [to], which have all had the full
/// seven days. It does not say that the link caused anything.
class AfterOfficialLinks {
  const AfterOfficialLinks({
    required this.from,
    required this.to,
    required this.opened,
    required this.returned,
    required this.returnedShare,
    required this.openedLesson,
    required this.answered,
  });

  factory AfterOfficialLinks.fromJson(Object? json) {
    final map = _map(json, 'later');
    return AfterOfficialLinks(
      from: _time(map['from'], 'from'),
      to: _time(map['to'], 'to'),
      opened: AnalyticsCount.fromJson(map['opened']),
      returned: AnalyticsCount.fromJson(map['returned']),
      returnedShare: _share(map['returned_share']),
      openedLesson: AnalyticsCount.fromJson(map['lesson']),
      answered: AnalyticsCount.fromJson(map['answered']),
    );
  }

  final DateTime from;
  final DateTime to;
  final AnalyticsCount opened;

  /// Started the app again, opened a lesson or answered a scored question.
  final AnalyticsCount returned;

  /// Null under 20 people.
  final double? returnedShare;
  final AnalyticsCount openedLesson;
  final AnalyticsCount answered;
}

/// Official links shown, opened, and what came after (ANA-201).
class OfficialLinkJourney {
  const OfficialLinkJourney({
    required this.shown,
    required this.opened,
    required this.openedShare,
    required this.later,
  });

  factory OfficialLinkJourney.fromJson(Object? json) {
    final map = _map(json, 'link_journey');
    return OfficialLinkJourney(
      shown: AnalyticsBreakdown.fromJson(map['shown']),
      opened: AnalyticsBreakdown.fromJson(map['opened']),
      openedShare: _share(map['opened_share']),
      later: map['later'] == null
          ? null
          : AfterOfficialLinks.fromJson(map['later']),
    );
  }

  /// Links shown, each counted once per person.
  final AnalyticsBreakdown shown;

  /// Those of them the person then opened.
  final AnalyticsBreakdown opened;

  /// Null under 20 people.
  final double? openedShare;

  /// Null until something recorded is seven days old.
  final AfterOfficialLinks? later;
}

/// Simulations started and how they ended (ANA-203). Activity, never a score.
class SimulationRuns {
  const SimulationRuns({
    required this.started,
    required this.ended,
    required this.completed,
    required this.completedShare,
  });

  factory SimulationRuns.fromJson(Object? json) {
    final map = _map(json, 'simulations');
    return SimulationRuns(
      started: AnalyticsBreakdown.fromJson(map['started']),
      ended: AnalyticsBreakdown.fromJson(map['ended']),
      completed: AnalyticsBreakdown.fromJson(map['completed']),
      completedShare: _share(map['completed_share']),
    );
  }

  /// By simulation.
  final AnalyticsBreakdown started;

  /// By how they ended. A closed tab records no ending.
  final AnalyticsBreakdown ended;

  /// The completed ones, by simulation.
  final AnalyticsBreakdown completed;

  /// Null under 20 people.
  final double? completedShare;
}

/// Where people go, and what searching and opening lead to.
class UsageReport {
  const UsageReport({
    required this.status,
    required this.asOf,
    required this.notMeasured,
    required this.linkSources,
    this.activePeople,
    this.destinations,
    this.searches,
    this.noResultShare,
    this.lessonsOpened,
    this.gapLessonsOpened,
    this.officialLinks,
    this.linkJourney,
    this.simulations,
  });

  factory UsageReport.fromJson(Map<String, dynamic> json) {
    final status = _cohortStatus(json['status']);
    final asOf = _time(json['as_of'], 'as_of');
    final notMeasured = _unmeasured(json['not_measured']);
    final linkSources = _linkSources(json['link_sources']);
    if (status != 'measured') {
      if (json['active_people'] != null ||
          json['searches'] != null ||
          json['link_journey'] != null ||
          json['simulations'] != null) {
        _bad('withheld report with figures');
      }
      return UsageReport(
        status: status,
        asOf: asOf,
        notMeasured: notMeasured,
        linkSources: linkSources,
      );
    }
    return UsageReport(
      status: status,
      asOf: asOf,
      notMeasured: notMeasured,
      linkSources: linkSources,
      activePeople: _int(json['active_people'], 'active_people'),
      destinations: AnalyticsBreakdown.fromJson(json['destinations']),
      searches: AnalyticsBreakdown.fromJson(json['searches']),
      noResultShare: _share(json['no_result_share']),
      lessonsOpened: AnalyticsCount.fromJson(json['lessons_opened']),
      gapLessonsOpened: AnalyticsCount.fromJson(json['gap_lessons_opened']),
      officialLinks: AnalyticsBreakdown.fromJson(json['official_links']),
      linkJourney: OfficialLinkJourney.fromJson(json['link_journey']),
      simulations: SimulationRuns.fromJson(json['simulations']),
    );
  }

  final String status;
  final DateTime asOf;
  final List<UnmeasuredFact> notMeasured;
  final int? activePeople;
  final AnalyticsBreakdown? destinations;
  final AnalyticsBreakdown? searches;

  /// Searches that found nothing, of all searches. Null under 20 searchers.
  final double? noResultShare;
  final AnalyticsCount? lessonsOpened;
  final AnalyticsCount? gapLessonsOpened;
  final AnalyticsBreakdown? officialLinks;
  final OfficialLinkJourney? linkJourney;
  final SimulationRuns? simulations;

  /// Shown even when nobody is counted: it is about our own catalog.
  final List<OfficialLinkSource> linkSources;
}

double? _share(Object? value) {
  if (value is! num? || (value != null && (value < 0 || value > 1))) {
    _bad('share');
  }
  return value?.toDouble();
}

/// What the published curriculum holds today. Not about people.
class ContentCoverage {
  const ContentCoverage({
    required this.goals,
    required this.goalsWithCurriculum,
    required this.goalsWithReviewDate,
    required this.goalsReviewOverdue,
    required this.objectives,
    required this.objectivesWithLesson,
    required this.objectivesWithChecks,
    required this.objectivesComparable,
    required this.checksPerObjective,
    required this.lessons,
    required this.lessonsWithSource,
  });

  factory ContentCoverage.fromJson(Object? json) {
    final map = _map(json, 'content');
    int n(String key) => _int(map[key], key);
    return ContentCoverage(
      goals: n('goals'),
      goalsWithCurriculum: n('goals_with_curriculum'),
      goalsWithReviewDate: n('goals_with_review_date'),
      goalsReviewOverdue: n('goals_review_overdue'),
      objectives: n('objectives'),
      objectivesWithLesson: n('objectives_with_lesson'),
      objectivesWithChecks: n('objectives_with_checks'),
      objectivesComparable: n('objectives_comparable'),
      checksPerObjective: n('checks_per_objective'),
      lessons: n('lessons'),
      lessonsWithSource: n('lessons_with_source'),
    );
  }

  final int goals;
  final int goalsWithCurriculum;
  final int goalsWithReviewDate;
  final int goalsReviewOverdue;
  final int objectives;
  final int objectivesWithLesson;
  final int objectivesWithChecks;

  /// Two or more questions alike enough to compare before and after.
  final int objectivesComparable;
  final int checksPerObjective;
  final int lessons;
  final int lessonsWithSource;
}

/// Average scores from 0 to 1, and the range the change in them plausibly lies
/// in.
typedef ScoreAverages = ({
  double first,
  double second,
  double change,
  double low,
  double high,
});

/// The same people's scores on two sets of different but alike questions, about
/// one objective each time (ANA-202).
class ScoreComparison {
  const ScoreComparison({
    required this.compared,
    required this.averages,
    required this.directions,
  });

  factory ScoreComparison.fromJson(Object? json) {
    final map = _map(json, 'comparison');
    final compared = AnalyticsCount.fromJson(map['compared']);
    final averages = map['averages'] == null
        ? null
        : _averages(_map(map['averages'], 'averages'));
    if (averages != null && (compared.people ?? 0) < 20) _bad('averages');
    final directions = map['directions'] == null
        ? null
        : _directions(_map(map['directions'], 'directions'));
    if (directions != null &&
        directions.higher + directions.same + directions.lower !=
            compared.people) {
      _bad('directions');
    }
    return ScoreComparison(
      compared: compared,
      averages: averages,
      directions: directions,
    );
  }

  static ScoreAverages _averages(Map<String, dynamic> map) {
    double n(String key, {bool share = false}) {
      final value = map[key];
      if (value is! num || (share && (value < 0 || value > 1))) _bad(key);
      return value.toDouble();
    }

    final averages = (
      first: n('first', share: true),
      second: n('second', share: true),
      change: n('change'),
      low: n('low'),
      high: n('high'),
    );
    if (averages.low > averages.change || averages.high < averages.change) {
      _bad('range');
    }
    return averages;
  }

  static ({int higher, int same, int lower}) _directions(
    Map<String, dynamic> map,
  ) {
    int n(String key) {
      final people = _int(map[key], key);
      return people > 0 && people < 5 ? _bad('small group') : people;
    }

    return (higher: n('higher'), same: n('same'), lower: n('lower'));
  }

  /// People, and the objectives compared for them.
  final AnalyticsCount compared;

  /// Null under 20 people.
  final ScoreAverages? averages;

  /// People who scored higher, the same or lower the second time. Null when one
  /// of the three rests on one to four people.
  final ({int higher, int same, int lower})? directions;
}

/// Do scores go up after finishing an objective's lessons, and stay up? It does
/// not say that the lessons caused it.
class LearningChange {
  const LearningChange({
    required this.days,
    required this.firstWeekDays,
    required this.laterUntilDays,
    required this.finished,
    required this.after,
    required this.later,
  });

  factory LearningChange.fromJson(Object? json) {
    final map = _map(json, 'learning_change');
    return LearningChange(
      days: _int(map['days'], 'days'),
      firstWeekDays: _int(map['first_week_days'], 'first_week_days'),
      laterUntilDays: _int(map['later_until_days'], 'later_until_days'),
      finished: AnalyticsCount.fromJson(map['finished']),
      after: ScoreComparison.fromJson(map['after']),
      later: ScoreComparison.fromJson(map['later']),
    );
  }

  /// How far back a person may have finished the lessons. Not the report's
  /// window.
  final int days;
  final int firstWeekDays;
  final int laterUntilDays;

  /// Objectives whose lessons someone marked complete, comparable or not.
  final AnalyticsCount finished;

  /// Before finishing the lessons, then in the week after.
  final ScoreComparison after;

  /// In the week after, then later.
  final ScoreComparison later;
}

/// Scored answers, people's own marks and plain activity, kept apart.
class LearningReport {
  const LearningReport({
    required this.status,
    required this.asOf,
    required this.content,
    required this.notMeasured,
    this.optedInPeople,
    this.goalsCreated,
    this.learningChange,
    this.scoredQuestions,
    this.timedExamsFinished,
    this.lessonsMarkedComplete,
    this.studyMinutes,
  });

  factory LearningReport.fromJson(Map<String, dynamic> json) {
    final status = _cohortStatus(json['status']);
    final asOf = _time(json['as_of'], 'as_of');
    final content = ContentCoverage.fromJson(json['content']);
    final notMeasured = _unmeasured(json['not_measured']);
    if (status != 'measured') {
      if (json['opted_in_people'] != null ||
          json['scored_questions'] != null ||
          json['learning_change'] != null) {
        _bad('withheld report with figures');
      }
      return LearningReport(
        status: status,
        asOf: asOf,
        content: content,
        notMeasured: notMeasured,
      );
    }
    return LearningReport(
      status: status,
      asOf: asOf,
      content: content,
      notMeasured: notMeasured,
      optedInPeople: _int(json['opted_in_people'], 'opted_in_people'),
      goalsCreated: AnalyticsBreakdown.fromJson(json['goals_created']),
      learningChange: LearningChange.fromJson(json['learning_change']),
      scoredQuestions: AnalyticsCount.fromJson(json['scored_questions']),
      timedExamsFinished: AnalyticsCount.fromJson(json['timed_exams_finished']),
      lessonsMarkedComplete: AnalyticsCount.fromJson(
        json['lessons_marked_complete'],
      ),
      studyMinutes: AnalyticsCount.fromJson(json['study_minutes']),
    );
  }

  final String status;
  final DateTime asOf;
  final ContentCoverage content;
  final List<UnmeasuredFact> notMeasured;
  final int? optedInPeople;
  final AnalyticsBreakdown? goalsCreated;
  final LearningChange? learningChange;
  final AnalyticsCount? scoredQuestions;
  final AnalyticsCount? timedExamsFinished;
  final AnalyticsCount? lessonsMarkedComplete;
  final AnalyticsCount? studyMinutes;
}

/// A public goal without objectives. [has] is `nothing`, `outline` or
/// `lessons`. [people] chose it; null under five, zero included.
typedef GoalGap = ({String title, String has, int? people});

/// Searches made in one place: `library`, or `library_goal` for goals only.
typedef SearchGap = ({
  String place,
  AnalyticsCount searches,
  AnalyticsCount foundNothing,
  double? share,
});

/// What learners look for and do not find.
class GapReport {
  const GapReport({
    required this.asOf,
    required this.publicGoals,
    required this.goals,
    required this.choiceStatus,
    required this.objectives,
    required this.incompleteObjectives,
    required this.missing,
    required this.openRequests,
    required this.requestsToReview,
    required this.searchStatus,
    required this.searches,
    required this.notMeasured,
  });

  factory GapReport.fromJson(Map<String, dynamic> json) {
    final goals = _map(json['goals'], 'goals');
    final list = goals['without_curriculum'];
    final choiceStatus = _cohortStatus(goals['choice_status']);
    final objectives = _map(json['objectives'], 'objectives');
    final missing = _map(objectives['missing'], 'missing');
    final requests = _map(json['requests'], 'requests');
    final searches = _map(json['searches'], 'searches');
    final searchStatus = _cohortStatus(searches['status']);
    final places = searches['places'];
    if (list is! List) _bad('goal list');
    if (places is! List? || (places != null && searchStatus != 'measured')) {
      _bad('searches');
    }
    return GapReport(
      asOf: _time(json['as_of'], 'as_of'),
      publicGoals: _int(goals['public'], 'public goals'),
      goals: list.map((e) {
        final goal = _map(e, 'goal');
        final title = goal['title'];
        final has = goal['has'];
        final people = goal['people'] == null
            ? null
            : _int(goal['people'], 'people');
        if (title is! String || has is! String) _bad('goal');
        if (people != null && (choiceStatus != 'measured' || people < 5)) {
          _bad('small group');
        }
        return (title: title, has: has, people: people);
      }).toList(),
      choiceStatus: choiceStatus,
      objectives: _int(objectives['total'], 'objectives'),
      incompleteObjectives: _int(objectives['incomplete'], 'incomplete'),
      missing: {
        for (final part in const ['teach', 'example', 'practice', 'check'])
          part: _int(missing[part], part),
      },
      openRequests: _int(requests['open'], 'open requests'),
      requestsToReview: _int(requests['to_review'], 'requests to review'),
      searchStatus: searchStatus,
      searches: places?.map((e) {
        final place = _map(e, 'place');
        final name = place['place'];
        final searches = AnalyticsCount.fromJson(place['searches']);
        final foundNothing = AnalyticsCount.fromJson(place['found_nothing']);
        if (name is! String || !searches.isMeasured || !foundNothing.isMeasured) {
          _bad('place');
        }
        return (
          place: name,
          searches: searches,
          foundNothing: foundNothing,
          share: _share(place['share']),
        );
      }).toList(),
      notMeasured: _unmeasured(json['not_measured']),
    );
  }

  final DateTime asOf;
  final int publicGoals;
  final List<GoalGap> goals;
  final String choiceStatus;
  final int objectives;
  final int incompleteObjectives;

  /// Objectives without teaching, an example, practice or six independent checks.
  final Map<String, int> missing;
  final int openRequests;
  final int requestsToReview;
  final String searchStatus;

  /// Null when withheld, or when one part rests on fewer than five people.
  final List<SearchGap>? searches;
  final List<UnmeasuredFact> notMeasured;
}

/// What people did in the seven days after choosing their first goal. Counts
/// people who had opted in before they chose, and who have all had seven days.
class FirstStepsReport {
  const FirstStepsReport({
    required this.status,
    required this.asOf,
    required this.firstDay,
    required this.lastDay,
    required this.notMeasured,
    this.choseGoal,
    this.steps,
    this.startedShare,
  });

  factory FirstStepsReport.fromJson(Map<String, dynamic> json) {
    final status = _cohortStatus(json['status']);
    final steps = json['steps'];
    if (steps is! List?) _bad('steps');
    if (status != 'measured' &&
        (json['chose_goal'] != null ||
            steps != null ||
            json['started_share'] != null)) {
      _bad('withheld report with figures');
    }
    final choseGoal = status == 'measured'
        ? AnalyticsCount.fromJson(json['chose_goal'])
        : null;
    if (steps != null && !choseGoal!.isMeasured) _bad('steps of a small group');
    return FirstStepsReport(
      status: status,
      asOf: _time(json['as_of'], 'as_of'),
      firstDay: _day(json['first_day'], 'first_day'),
      lastDay: _day(json['last_day'], 'last_day'),
      notMeasured: _unmeasured(json['not_measured']),
      choseGoal: choseGoal,
      steps: steps == null
          ? null
          : {
              for (final key in const [
                'started',
                'studied',
                'answered',
                'another_day',
              ])
                key: AnalyticsCount.fromJson(
                  steps.firstWhere(
                    (s) => _map(s, 'step')['key'] == key,
                    orElse: () => _bad(key),
                  ),
                ),
            },
      startedShare: _share(json['started_share']),
    );
  }

  final String status;
  final DateTime asOf;

  /// The UTC days on which the goals were chosen.
  final DateTime firstDay;
  final DateTime lastDay;
  final List<UnmeasuredFact> notMeasured;
  final AnalyticsCount? choseGoal;

  /// `started` (studied or answered), `studied`, `answered` and `another_day`.
  /// Null when fewer than five people chose a goal.
  final Map<String, AnalyticsCount>? steps;

  /// Null under 20 people.
  final double? startedShare;
}

/// Who could be counted. Guests are never counted.
class AnalyticsAccounts {
  const AnalyticsAccounts({
    required this.guests,
    required this.registered,
    required this.eligible,
    required this.optedIn,
  });

  factory AnalyticsAccounts.fromJson(Object? json) {
    final map = _map(json, 'accounts');
    return AnalyticsAccounts(
      guests: _int(map['guests'], 'guests'),
      registered: _int(map['registered'], 'registered'),
      eligible: _int(map['eligible'], 'eligible'),
      optedIn: AnalyticsCount.fromJson(map['opted_in']),
    );
  }

  final int guests;
  final int registered;
  final int eligible;
  final AnalyticsCount optedIn;
}

/// What the checks that run every morning found (ANA-403).
class DailyChecks {
  const DailyChecks({
    required this.status,
    required this.lastRunAt,
    required this.checks,
  });

  factory DailyChecks.fromJson(Object? json) {
    final map = _map(json, 'daily_checks');
    final checks = map['checks'];
    final lastRunAt = _timeOrNull(map['last_run_at'], 'last checks');
    if (checks is! List || checks.isEmpty != (lastRunAt == null)) {
      _bad('daily checks');
    }
    final parsed = checks.map((c) {
      final check = _map(c, 'check');
      final key = check['key'];
      if (key is! String) _bad('check');
      return (key: key, ok: _bool(check['ok'], 'check result'));
    }).toList();
    final status = map['status'];
    if (!const {'ok', 'problem', 'not_running'}.contains(status) ||
        (status == 'ok' && parsed.any((c) => !c.ok))) {
      _bad('daily checks status');
    }
    return DailyChecks(
      status: status! as String,
      lastRunAt: lastRunAt,
      checks: parsed,
    );
  }

  /// `ok`, `problem`, or `not_running`: never run, or not since yesterday.
  final String status;
  final DateTime? lastRunAt;
  final List<({String key, bool ok})> checks;
}

/// Whether the other reports can be trusted.
class OperationsReport {
  const OperationsReport({
    required this.asOf,
    required this.accounts,
    required this.switchOn,
    required this.noticeApproved,
    required this.noticeVersion,
    required this.noticeApprovedAt,
    required this.pipelineStatus,
    required this.eventsAccepted,
    required this.lateEvents,
    required this.clockAheadEvents,
    required this.lastReceivedAt,
    required this.failuresByFeature,
    required this.failuresByCause,
    required this.daysStored,
    required this.lastRefreshedAt,
    required this.keepDays,
    required this.cleanUpOverdue,
    required this.lastCleanUpAt,
    required this.dailyChecks,
    required this.managedAiOn,
    required this.managedAiRequests,
    required this.managedAiDailyLimit,
    required this.managedAiPausedUntil,
    required this.notMeasured,
  });

  factory OperationsReport.fromJson(Map<String, dynamic> json) {
    final collection = _map(json['collection'], 'collection');
    final pipeline = _map(json['pipeline'], 'pipeline');
    final daily = _map(json['daily_totals'], 'daily_totals');
    final retention = _map(json['retention'], 'retention');
    final ai = _map(json['managed_ai'], 'managed_ai');
    final status = _cohortStatus(pipeline['status']);
    final measured = status == 'measured';
    if (!measured && pipeline.length > 1) _bad('withheld pipeline with figures');
    final limit = ai['daily_limit'];
    return OperationsReport(
      asOf: _time(json['as_of'], 'as_of'),
      accounts: AnalyticsAccounts.fromJson(json['accounts']),
      switchOn: _bool(collection['switch_on'], 'switch_on'),
      noticeApproved: _bool(collection['notice_approved'], 'notice_approved'),
      noticeVersion: collection['notice_version'] as String?,
      noticeApprovedAt: _timeOrNull(
        collection['notice_approved_at'],
        'notice_approved_at',
      ),
      pipelineStatus: status,
      eventsAccepted: measured ? _int(pipeline['events_accepted'], 'events') : null,
      lateEvents: measured ? _int(pipeline['late_events'], 'late') : null,
      clockAheadEvents: measured
          ? _int(pipeline['clock_ahead_events'], 'clock ahead')
          : null,
      lastReceivedAt: _timeOrNull(pipeline['last_received_at'], 'last event'),
      failuresByFeature: measured
          ? AnalyticsBreakdown.fromJson(pipeline['failures_by_feature'])
          : null,
      failuresByCause: measured
          ? AnalyticsBreakdown.fromJson(pipeline['failures_by_cause'])
          : null,
      daysStored: _int(daily['days_stored'], 'days_stored'),
      lastRefreshedAt: _timeOrNull(daily['last_refreshed_at'], 'last refresh'),
      keepDays: _int(retention['keep_days'], 'keep_days'),
      cleanUpOverdue: _bool(retention['overdue'], 'overdue'),
      lastCleanUpAt: _timeOrNull(retention['last_run_at'], 'last clean-up'),
      dailyChecks: DailyChecks.fromJson(json['daily_checks']),
      managedAiOn: _bool(ai['switch_on'], 'managed AI switch'),
      managedAiRequests: _int(ai['requests'], 'managed AI requests'),
      managedAiDailyLimit: limit == null ? null : _int(limit, 'daily limit'),
      managedAiPausedUntil: _timeOrNull(ai['paused_until'], 'paused until'),
      notMeasured: _unmeasured(json['not_measured']),
    );
  }

  final DateTime asOf;
  final AnalyticsAccounts accounts;
  final bool switchOn;
  final bool noticeApproved;
  final String? noticeVersion;
  final DateTime? noticeApprovedAt;
  final String pipelineStatus;
  final int? eventsAccepted;
  final int? lateEvents;
  final int? clockAheadEvents;
  final DateTime? lastReceivedAt;
  final AnalyticsBreakdown? failuresByFeature;
  final AnalyticsBreakdown? failuresByCause;
  final int daysStored;
  final DateTime? lastRefreshedAt;
  final int keepDays;
  final bool cleanUpOverdue;

  /// The last clean-up that finished, or null when none has.
  final DateTime? lastCleanUpAt;

  /// It runs every day, so two days without one means it has stopped.
  bool get cleanUpLate =>
      lastCleanUpAt != null &&
      asOf.difference(lastCleanUpAt!) > const Duration(days: 2);
  final DailyChecks dailyChecks;
  final bool managedAiOn;
  final int managedAiRequests;
  final int? managedAiDailyLimit;
  final DateTime? managedAiPausedUntil;
  final List<UnmeasuredFact> notMeasured;
}
