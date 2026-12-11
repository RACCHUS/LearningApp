import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/simulation_activity.dart';
import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';

/// The reports beside the Overview on `/admin/analytics` (ANA-108, ANA-204,
/// MKT-104). They show what the server answered and nothing else: no figure is added up,
/// filled in or estimated here.

String analyticsTime(DateTime t) {
  final utc = t.toUtc().toIso8601String();
  return '${utc.substring(0, 10)} ${utc.substring(11, 16)} UTC';
}

/// `12 searches by 7 people`, or why there is no number.
String analyticsCount(
  AnalyticsCount c,
  String one,
  String many, {
  String by = 'by',
}) {
  if (c.isWithheld) return 'Withheld (fewer than 5 people)';
  if (!c.isMeasured) return 'Not measured';
  if (c.count == 0) return 'None';
  return '${c.count} ${c.count == 1 ? one : many} $by ${c.people} people';
}

class AnalyticsSection extends StatelessWidget {
  const AnalyticsSection({
    super.key,
    required this.title,
    this.about,
    required this.children,
  });

  final String title;
  final String? about;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            if (about != null) ...[
              const SizedBox(height: 4),
              Text(about!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class AnalyticsFigure extends StatelessWidget {
  const AnalyticsFigure(this.label, this.value, {super.key, this.indent = false});

  final String label;
  final String value;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsets.only(left: indent ? 16 : 0, top: 4, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: indent
                    ? theme.textTheme.bodyMedium
                    : theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _shareText(double? share, String none) =>
    share == null ? none : '${(share * 100).toStringAsFixed(1)}%';

/// A total, then its parts, or why the parts are not shown.
List<Widget> _breakdown(
  AnalyticsBreakdown b,
  String label,
  String one,
  String many,
  Map<String, String> names, {
  String by = 'by',
}) {
  final total = b.total;
  return [
    AnalyticsFigure(label, analyticsCount(total, one, many, by: by)),
    if (total.isMeasured && total.count! > 0)
      if (b.parts case final parts?)
        for (final p in parts)
          AnalyticsFigure(
            names[p.key] ?? p.key,
            analyticsCount(p.count, one, many, by: by),
            indent: true,
          )
      else
        const AnalyticsFigure(
          'Split not shown',
          'One part rests on fewer than 5 people',
          indent: true,
        ),
  ];
}

class _NotMeasured extends StatelessWidget {
  const _NotMeasured(this.facts);

  final List<UnmeasuredFact> facts;

  @override
  Widget build(BuildContext context) => AnalyticsSection(
    title: 'Not measured',
    children: [
      for (final f in facts)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${f.measure}. ',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(text: f.reason),
              ],
            ),
          ),
        ),
    ],
  );
}

/// Says why a whole group of figures is missing. Null when it is not.
Widget? _missing(String status, String nothing) => switch (status) {
  'measured' => null,
  'small_cohort_suppressed' => const AnalyticsSection(
    title: 'Withheld',
    children: [
      Text('Fewer than five people are in this group, so no count is shown.'),
    ],
  ),
  _ => AnalyticsSection(title: 'No figures yet', children: [Text(nothing)]),
};

class _AsOf extends StatelessWidget {
  const _AsOf(this.asOf, this.who);

  final DateTime asOf;
  final String who;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      '$who Read from the server at ${analyticsTime(asOf)}.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

class _ScreenLink extends StatelessWidget {
  const _ScreenLink(this.label, this.path);

  final String label;
  final String path;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      onPressed: () => context.push(path),
      child: Text(label),
    ),
  );
}

const _linkKinds = {
  'issuer': 'Issuer or board',
  'regulator': 'Regulator',
  'preparation': 'Official preparation',
  'exam_reference': 'Exam references',
};

final _simulations = {
  for (final id in SimulationActivityRegistry.activities.keys)
    id: simulationActivityTitle(id),
};

/// `16 listings, checked 2026-10-01 to 2026-11-02`.
String _linkSource(OfficialLinkSource s) {
  if (s.listings == 0) return 'None';
  String day(DateTime? t) => analyticsTime(t!).substring(0, 10);
  final oldest = day(s.oldestCheck);
  final newest = day(s.newestCheck);
  final when = oldest == newest ? oldest : '$oldest to $newest';
  return '${s.listings} ${s.listings == 1 ? 'listing' : 'listings'}, '
      'checked $when';
}

class UsageReportView extends StatelessWidget {
  const UsageReportView(this.report, {super.key});

  final UsageReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final missing = _missing(
      r.status,
      'Not measured. No events from opted-in people are stored for this '
      'period. This is not zero use of the app.',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AsOf(
          r.asOf,
          'Only people who opted in are counted. A count is shown when it is '
          'zero or rests on at least 5 people.',
        ),
        if (missing != null)
          missing
        else ...[
          AnalyticsSection(
            title: 'Where people go',
            children: [
              AnalyticsFigure('People active', '${r.activePeople}'),
              ..._breakdown(r.destinations!, 'Main screens opened', 'time', 'times', const {
                'learn': 'Learn',
                'library': 'Library',
                'progress': 'Progress',
              }),
            ],
          ),
          AnalyticsSection(
            title: 'Library searches',
            about: 'How many results a search had. The words are never recorded.',
            children: [
              ..._breakdown(r.searches!, 'Searches', 'search', 'searches', const {
                'none': 'Found nothing',
                'few': '1 to 5 results',
                'many': '6 or more results',
              }),
              AnalyticsFigure(
                'Share that found nothing',
                _shareText(r.noResultShare, 'Needs 20 people and the full split'),
              ),
            ],
          ),
          AnalyticsSection(
            title: 'What people open',
            about: 'Opening something is not evidence of learning.',
            children: [
              AnalyticsFigure(
                'Lessons',
                analyticsCount(r.lessonsOpened!, 'time', 'times'),
              ),
              AnalyticsFigure(
                'Lessons for a gap in outside study',
                analyticsCount(r.gapLessonsOpened!, 'time', 'times'),
              ),
              ..._breakdown(
                r.officialLinks!,
                'Official links',
                'time',
                'times',
                _linkKinds,
              ),
            ],
          ),
          AnalyticsSection(
            title: 'Official links: shown and opened',
            about: 'Seen by LearningApp. A link counts once for each person, '
                'when it was on the screen for at least a second.',
            children: [
              ..._breakdown(
                r.linkJourney!.shown,
                'Links shown',
                'link',
                'links',
                _linkKinds,
                by: 'to',
              ),
              ..._breakdown(
                r.linkJourney!.opened,
                'Of those, opened',
                'link',
                'links',
                _linkKinds,
              ),
              AnalyticsFigure(
                'Share of shown links opened',
                _shareText(r.linkJourney!.openedShare, 'Needs 20 people'),
              ),
            ],
          ),
          _afterLinks(r.linkJourney!.later),
          AnalyticsSection(
            title: 'Simulations',
            about: 'Started, and how they ended. Closing the tab leaves no '
                'ending. Finishing one is not evidence of learning.',
            children: [
              ..._breakdown(
                r.simulations!.started,
                'Started',
                'time',
                'times',
                _simulations,
              ),
              ..._breakdown(r.simulations!.ended, 'Ended', 'time', 'times', const {
                'completed': 'Finished',
                'left': 'Left before the end',
                'failed': 'Did not load or stopped working',
              }),
              ..._breakdown(
                r.simulations!.completed,
                'Finished, by simulation',
                'time',
                'times',
                _simulations,
              ),
              AnalyticsFigure(
                'Share of started simulations finished',
                _shareText(r.simulations!.completedShare, 'Needs 20 people'),
              ),
            ],
          ),
        ],
        AnalyticsSection(
          title: 'Where official links come from',
          about: 'Our own catalog today, not about people. Checked means we '
              'looked at the page on that day.',
          children: [
            for (final s in r.linkSources)
              AnalyticsFigure(_linkKinds[s.kind] ?? s.kind, _linkSource(s)),
          ],
        ),
        _NotMeasured(r.notMeasured),
      ],
    );
  }
}

Widget _afterLinks(AfterOfficialLinks? later) => AnalyticsSection(
  title: 'In the 7 days after opening an official link',
  about: later == null
      ? null
      : 'Links opened from ${analyticsTime(later.from)} to '
            '${analyticsTime(later.to)}, so each has had 7 days. This does '
            'not show what people did on the other site, or that the link '
            'helped.',
  children: later == null
      ? const [Text('Not measured yet. Nothing recorded is 7 days old.')]
      : [
          AnalyticsFigure(
            'Links opened',
            analyticsCount(later.opened, 'time', 'times'),
          ),
          AnalyticsFigure(
            'Came back to LearningApp',
            analyticsCount(later.returned, 'time', 'times'),
          ),
          AnalyticsFigure(
            'Opened a lesson (activity)',
            analyticsCount(later.openedLesson, 'time', 'times'),
            indent: true,
          ),
          AnalyticsFigure(
            'Answered a question we scored',
            analyticsCount(later.answered, 'time', 'times'),
            indent: true,
          ),
          AnalyticsFigure(
            'Share that came back',
            _shareText(later.returnedShare, 'Needs 20 people'),
          ),
        ],
);

String _points(double change) {
  final sign = change > 0 ? '+' : change < 0 ? '−' : '';
  return '$sign${(change.abs() * 100).toStringAsFixed(1)}';
}

/// One comparison: who could be compared, how many went up or down, and the
/// averages once they say something about a group.
List<Widget> _comparison(ScoreComparison c, String first, String second) {
  final nobody = c.compared.isMeasured && c.compared.count == 0;
  return [
    AnalyticsFigure(
      'Could be compared',
      analyticsCount(c.compared, 'objective', 'objectives'),
    ),
    if (c.directions case final d? when !nobody) ...[
      AnalyticsFigure('Scored higher', '${d.higher} people', indent: true),
      AnalyticsFigure('Scored the same', '${d.same} people', indent: true),
      AnalyticsFigure('Scored lower', '${d.lower} people', indent: true),
    ] else if (c.compared.isMeasured && !nobody)
      const AnalyticsFigure(
        'Higher, same or lower',
        'Not shown: one part rests on fewer than 5 people',
        indent: true,
      ),
    if (c.averages case final a?) ...[
      AnalyticsFigure(first, _shareText(a.first, '')),
      AnalyticsFigure(second, _shareText(a.second, '')),
      AnalyticsFigure('Change', '${_points(a.change)} points'),
      AnalyticsFigure(
        'Plausible range',
        '${_points(a.low)} to ${_points(a.high)} points',
        indent: true,
      ),
      if (a.low <= 0 && a.high >= 0)
        const Text('The range includes zero, so this may be no change at all.'),
    ] else if (!nobody)
      const AnalyticsFigure('Average scores', 'Needs 20 people'),
  ];
}

List<Widget> _learningChange(LearningChange c) => [
  AnalyticsSection(
    title: 'Scores before and after the lessons',
    about: 'The same people on the same objective, with different questions of '
        'the same type and difficulty that are not in the lessons. Only first '
        'answers count. Objectives finished in the last ${c.days} days, '
        'whatever period is chosen above. It does not show that the lessons '
        'caused the change.',
    children: [
      AnalyticsFigure(
        'Finished all lessons',
        // Fewer than five finished, or fewer than five more than those compared.
        c.finished.isWithheld && (c.after.compared.count ?? 0) > 0
            ? 'Withheld (fewer than 5 other people)'
            : analyticsCount(c.finished, 'objective', 'objectives'),
      ),
      ..._comparison(
        c.after,
        'Average before finishing',
        'Average in the ${c.firstWeekDays} days after',
      ),
    ],
  ),
  AnalyticsSection(
    title: 'Did it last?',
    about: 'The same comparison: the first ${c.firstWeekDays} days after '
        'finishing, then day ${c.firstWeekDays} to ${c.laterUntilDays}.',
    children: _comparison(
      c.later,
      'Average in the first ${c.firstWeekDays} days',
      'Average later',
    ),
  ),
];

/// Whether people who chose a goal then started on it.
class FirstStepsReportView extends StatelessWidget {
  const FirstStepsReportView(this.report, {super.key});

  final FirstStepsReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    String day(DateTime t) => analyticsTime(t).substring(0, 10);
    String people(AnalyticsCount c) => c.isWithheld
        ? 'Withheld (a group under 5 people)'
        : c.people == 0
        ? 'Nobody'
        : '${c.people} people';
    final missing = _missing(
      r.status,
      'Not measured. Nobody has opted in, so nobody is followed here. This is '
      'not zero new learners.',
    );
    final chosen = r.firstDay == r.lastDay
        ? 'on ${day(r.firstDay)}'
        : 'from ${day(r.firstDay)} to ${day(r.lastDay)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AsOf(
          r.asOf,
          'Only people who opted in before they chose their first goal are '
          'counted.',
        ),
        if (missing != null)
          missing
        else
          AnalyticsSection(
            title: 'In the 7 days after choosing a first goal',
            about: 'First goals chosen $chosen, so everyone has had 7 days. The '
                'day of choosing is the first.',
            children: [
              AnalyticsFigure('Chose a first goal', people(r.choseGoal!)),
              if (r.steps case final steps?) ...[
                AnalyticsFigure(
                  'Studied or answered a question',
                  people(steps['started']!),
                ),
                AnalyticsFigure(
                  'Studied a lesson (activity)',
                  people(steps['studied']!),
                  indent: true,
                ),
                AnalyticsFigure(
                  'Answered a question we scored',
                  people(steps['answered']!),
                  indent: true,
                ),
                AnalyticsFigure(
                  'Did so on another day too',
                  people(steps['another_day']!),
                ),
                AnalyticsFigure(
                  'Share that started',
                  _shareText(
                    r.startedShare,
                    'Needs 20 people and no small group',
                  ),
                ),
              ],
            ],
          ),
        _NotMeasured(r.notMeasured),
      ],
    );
  }
}

class LearningReportView extends StatelessWidget {
  const LearningReportView(this.report, {super.key});

  final LearningReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final c = r.content;
    final missing = _missing(
      r.status,
      'Not measured. Nobody has opted in, so no study, answer or goal is '
      'counted here. This is not zero learning.',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AsOf(
          r.asOf,
          'Figures about people count only those who opted in, and never show '
          'one person\'s score.',
        ),
        if (missing != null)
          missing
        else ...[
          AnalyticsSection(
            title: 'Scored by LearningApp',
            about: 'Evidence: the server marked these answers.',
            children: [
              AnalyticsFigure(
                'Questions answered',
                analyticsCount(r.scoredQuestions!, 'question', 'questions'),
              ),
              AnalyticsFigure(
                'Timed exams finished',
                analyticsCount(r.timedExamsFinished!, 'exam', 'exams'),
              ),
            ],
          ),
          ..._learningChange(r.learningChange!),
          AnalyticsSection(
            title: 'Marked by the person',
            about: 'Not evidence: someone said they finished.',
            children: [
              AnalyticsFigure(
                'Lessons marked complete',
                analyticsCount(r.lessonsMarkedComplete!, 'lesson', 'lessons'),
              ),
            ],
          ),
          AnalyticsSection(
            title: 'Activity',
            about: 'Not evidence: time and choices only.',
            children: [
              AnalyticsFigure(
                'Study time',
                analyticsCount(r.studyMinutes!, 'minute', 'minutes'),
              ),
              ..._breakdown(r.goalsCreated!, 'Goals chosen', 'goal', 'goals', const {
                'target': 'Catalog goal',
                'path': 'Career path',
                'course': 'Course',
                'module': 'Module',
                'lesson': 'Lesson',
                'concept': 'Topic',
                'studySet': 'Study set',
              }),
            ],
          ),
        ],
        AnalyticsSection(
          title: 'Our content today',
          about: 'Public goals only. These figures are not about people.',
          children: [
            AnalyticsFigure(
              'Goals with a curriculum',
              '${c.goalsWithCurriculum} of ${c.goals}',
            ),
            AnalyticsFigure(
              'Objectives with a lesson',
              '${c.objectivesWithLesson} of ${c.objectives}',
            ),
            AnalyticsFigure(
              'Objectives with ${c.checksPerObjective} or more independent checks',
              '${c.objectivesWithChecks} of ${c.objectives}',
            ),
            AnalyticsFigure(
              'Objectives whose checks can be compared before and after',
              '${c.objectivesComparable} of ${c.objectives}',
            ),
            AnalyticsFigure(
              'Lessons with a recorded source',
              '${c.lessonsWithSource} of ${c.lessons}',
            ),
            AnalyticsFigure(
              'Curricula with a review date',
              '${c.goalsWithReviewDate} of ${c.goalsWithCurriculum}',
            ),
            AnalyticsFigure('Reviews overdue', '${c.goalsReviewOverdue}'),
            const _ScreenLink('Open the coverage matrix', '/admin/coverage'),
            const _ScreenLink('Open curriculum freshness', '/admin/freshness'),
            const _ScreenLink('Open learner signals', '/admin/learner-signals'),
          ],
        ),
        _NotMeasured(r.notMeasured),
      ],
    );
  }
}

/// What to build next: goals without a curriculum, objectives missing a part,
/// requests, and where searches come up empty.
class GapReportView extends StatelessWidget {
  const GapReportView(this.report, {super.key});

  final GapReport report;

  static const _has = {
    'nothing': 'Nothing yet',
    'outline': 'Outline only',
    'lessons': 'Lessons, no objectives',
  };
  static const _places = {
    'library': 'Everything in Library',
    'library_goal': 'Goals only',
  };

  @override
  Widget build(BuildContext context) {
    final r = report;
    final choices = switch (r.choiceStatus) {
      'measured' =>
        'How many people chose a goal is shown from 5 people who opted in.',
      'small_cohort_suppressed' =>
        'How many people chose each is withheld: fewer than 5 have opted in.',
      _ => 'How many people chose each is not measured: nobody has opted in.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AsOf(r.asOf, 'What learners look for and do not find.'),
        AnalyticsSection(
          title: 'Goals without a full curriculum',
          about: 'Public goals a learner can choose today. $choices',
          children: [
            AnalyticsFigure('Goals', '${r.goals.length} of ${r.publicGoals}'),
            for (final g in r.goals)
              AnalyticsFigure(
                g.title,
                '${_has[g.has] ?? g.has}'
                '${g.people == null ? '' : ', chosen by ${g.people} people'}',
                indent: true,
              ),
          ],
        ),
        AnalyticsSection(
          title: 'Objectives missing something',
          about: 'In goals that have a curriculum. Not about people.',
          children: [
            AnalyticsFigure(
              'Objectives',
              '${r.incompleteObjectives} of ${r.objectives}',
            ),
            if (r.incompleteObjectives > 0)
              for (final (part, label) in const [
                ('teach', 'No teaching'),
                ('example', 'No block marked as an example'),
                ('practice', 'No practice'),
                ('check', 'Fewer than 6 independent checks'),
              ])
                AnalyticsFigure(label, '${r.missing[part]}', indent: true),
            const _ScreenLink('Open the coverage matrix', '/admin/coverage'),
          ],
        ),
        AnalyticsSection(
          title: 'Requests',
          about: 'Topics people asked for on the Wanted Board.',
          children: [
            AnalyticsFigure('Open', '${r.openRequests}'),
            AnalyticsFigure('Waiting for review', '${r.requestsToReview}'),
            const _ScreenLink('Open the Wanted Board', '/community/wanted'),
            const _ScreenLink(
              'Open Ask us to add this requests',
              '/admin/goal-requests',
            ),
          ],
        ),
        AnalyticsSection(
          title: 'Searches that found nothing',
          about: 'Opted-in people only. The words are never recorded.',
          children: [
            if (r.searchStatus == 'small_cohort_suppressed')
              const Text('Withheld. Fewer than five people searched.')
            else if (r.searchStatus != 'measured')
              const Text(
                'Not measured. No searches are stored for this period. This is '
                'not zero searches.',
              )
            else if (r.searches case final places?)
              for (final p in places) ...[
                AnalyticsFigure(
                  _places[p.place] ?? p.place,
                  analyticsCount(p.searches, 'search', 'searches'),
                ),
                if (p.searches.count! > 0) ...[
                  AnalyticsFigure(
                    'Found nothing',
                    analyticsCount(p.foundNothing, 'search', 'searches'),
                    indent: true,
                  ),
                  AnalyticsFigure(
                    'Share',
                    _shareText(p.share, 'Needs 20 people'),
                    indent: true,
                  ),
                ],
              ]
            else
              const Text(
                'Not shown. One part rests on fewer than 5 people, and the '
                'others would give it away.',
              ),
          ],
        ),
        _NotMeasured(r.notMeasured),
      ],
    );
  }
}

/// Guests, registered, eligible and opted-in, never added together.
class AnalyticsAccountsSection extends StatelessWidget {
  const AnalyticsAccountsSection(this.accounts, {super.key});

  final AnalyticsAccounts accounts;

  @override
  Widget build(BuildContext context) => AnalyticsSection(
    title: 'Accounts',
    about: 'All accounts, not only recent ones. Guests are never counted in '
        'the reports.',
    children: [
      AnalyticsFigure('Guests', '${accounts.guests}'),
      AnalyticsFigure('Registered', '${accounts.registered}'),
      AnalyticsFigure('Reviewed as eligible', '${accounts.eligible}'),
      AnalyticsFigure(
        'Opted in',
        accounts.optedIn.isMeasured
            ? '${accounts.optedIn.people}'
            : 'Withheld (fewer than 5 people)',
      ),
    ],
  );
}

const _dailyChecks = {
  'clean_up_ran': 'The 90-day clean-up ran',
  'nothing_too_old': 'Nothing is kept for longer than 90 days',
  'only_opted_in': 'Only people who opted in are recorded',
  'totals_match': 'Stored daily totals include every event',
  'totals_possible': 'Stored daily totals are possible',
  'study_time_matches': 'Study time matches its records',
  'events_arriving': 'Events are arriving',
  'room_left': 'The database has room left',
};

/// `All passed`, or what is wrong.
String _checksSummary(DailyChecks c) => switch (c.status) {
  'ok' => 'All passed',
  'problem' => 'Something is wrong. See below',
  _ when c.lastRunAt == null => 'Have not run yet',
  _ => 'They have stopped running',
};

class OperationsReportView extends StatelessWidget {
  const OperationsReportView(this.report, {super.key});

  final OperationsReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final missing = _missing(
      r.pipelineStatus,
      'Not measured. No events arrived in this period, so there is nothing to '
      'check.',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AsOf(r.asOf, 'Whether the other reports can be trusted.'),
        AnalyticsSection(
          title: 'Collecting',
          children: [
            AnalyticsFigure('Product analytics switch', r.switchOn ? 'On' : 'Off'),
            AnalyticsFigure(
              'Privacy notice',
              r.noticeApproved
                  ? 'Approved (${r.noticeVersion})'
                  : 'Not approved: nothing is collected',
            ),
            if (r.noticeApprovedAt case final at?)
              AnalyticsFigure('Approved at', analyticsTime(at)),
            AnalyticsFigure(
              'Events older than ${r.keepDays} days',
              r.cleanUpOverdue ? 'Present: the clean-up is overdue' : 'None',
            ),
            AnalyticsFigure(
              'Last daily clean-up',
              switch (r.lastCleanUpAt) {
                null => 'Has not run yet',
                final at when r.cleanUpLate =>
                  '${analyticsTime(at)}: it has stopped running',
                final at => analyticsTime(at),
              },
            ),
          ],
        ),
        AnalyticsSection(
          title: 'Daily checks',
          about: 'Run every morning. GitHub emails the owner when one fails or '
              'when they stop.',
          children: [
            AnalyticsFigure('Result', _checksSummary(r.dailyChecks)),
            if (r.dailyChecks.lastRunAt case final at?)
              AnalyticsFigure('Last run', analyticsTime(at)),
            for (final c in r.dailyChecks.checks)
              AnalyticsFigure(
                _dailyChecks[c.key] ?? c.key,
                c.ok ? 'Yes' : 'No: needs looking into',
                indent: true,
              ),
          ],
        ),
        AnalyticsAccountsSection(r.accounts),
        if (missing != null)
          missing
        else ...[
          AnalyticsSection(
            title: 'Events received',
            children: [
              AnalyticsFigure('Accepted', '${r.eventsAccepted}'),
              AnalyticsFigure('More than an hour late', '${r.lateEvents}'),
              AnalyticsFigure('Device clock ahead', '${r.clockAheadEvents}'),
              AnalyticsFigure(
                'Last received',
                r.lastReceivedAt == null
                    ? 'Not measured'
                    : analyticsTime(r.lastReceivedAt!),
              ),
            ],
          ),
          AnalyticsSection(
            title: 'Failures people met',
            about: 'Where something failed to load and the kind of failure. '
                'Error text is never recorded.',
            children: [
              ..._breakdown(r.failuresByFeature!, 'By feature', 'failure', 'failures', const {
                'library_search': 'Library search',
                'library_catalog': 'Library lists',
                'goal': 'Goal',
                'lesson': 'Lesson',
                'progress': 'Progress',
              }),
              ..._breakdown(r.failuresByCause!, 'By cause', 'failure', 'failures', const {
                'offline': 'No connection',
                'timeout': 'Took too long',
                'denied': 'Not allowed',
                'not_found': 'Not found',
                'server': 'Server problem',
                'unknown': 'Unknown',
              }),
            ],
          ),
        ],
        AnalyticsSection(
          title: 'Daily totals',
          about: 'Kept after the events behind them are deleted. They refresh '
              'every morning and when the Overview is opened.',
          children: [
            AnalyticsFigure('Days stored', '${r.daysStored}'),
            AnalyticsFigure(
              'Last refreshed',
              r.lastRefreshedAt == null
                  ? 'Never'
                  : analyticsTime(r.lastRefreshedAt!),
            ),
          ],
        ),
        AnalyticsSection(
          title: 'Managed AI',
          about: 'Requests counted by the server, not a cost.',
          children: [
            AnalyticsFigure('Switch', r.managedAiOn ? 'On' : 'Off'),
            AnalyticsFigure('Requests in this period', '${r.managedAiRequests}'),
            if (r.managedAiDailyLimit case final limit?)
              AnalyticsFigure('Limit for everyone, per day', '$limit'),
            if (r.managedAiPausedUntil case final until?)
              AnalyticsFigure('Paused until', analyticsTime(until)),
            const _ScreenLink('Open recorded bills', '/admin/support'),
          ],
        ),
        _NotMeasured(r.notMeasured),
      ],
    );
  }
}
