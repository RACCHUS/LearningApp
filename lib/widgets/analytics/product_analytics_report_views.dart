import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';

/// The three reports beside the Overview on `/admin/analytics` (ANA-108).
/// They show what the server answered and nothing else: no figure is added up,
/// filled in or estimated here.

String analyticsTime(DateTime t) {
  final utc = t.toUtc().toIso8601String();
  return '${utc.substring(0, 10)} ${utc.substring(11, 16)} UTC';
}

/// `12 searches by 7 people`, or why there is no number.
String analyticsCount(AnalyticsCount c, String one, String many) {
  if (c.isWithheld) return 'Withheld (fewer than 5 people)';
  if (!c.isMeasured) return 'Not measured';
  if (c.count == 0) return 'None';
  return '${c.count} ${c.count == 1 ? one : many} by ${c.people} people';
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

/// A total, then its parts, or why the parts are not shown.
List<Widget> _breakdown(
  AnalyticsBreakdown b,
  String label,
  String one,
  String many,
  Map<String, String> names,
) {
  final total = b.total;
  return [
    AnalyticsFigure(label, analyticsCount(total, one, many)),
    if (total.isMeasured && total.count! > 0)
      if (b.parts case final parts?)
        for (final p in parts)
          AnalyticsFigure(
            names[p.key] ?? p.key,
            analyticsCount(p.count, one, many),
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
                r.noResultShare == null
                    ? 'Needs 20 people and the full split'
                    : '${(r.noResultShare! * 100).toStringAsFixed(1)}%',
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
              ..._breakdown(r.officialLinks!, 'Official links', 'time', 'times', const {
                'issuer': 'Issuer or board',
                'regulator': 'Regulator',
                'preparation': 'Official preparation',
                'exam_reference': 'Exam references',
              }),
            ],
          ),
        ],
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
          'a score.',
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
              'when the Overview is opened.',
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
