import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/services/analytics/lesson_comparisons.dart';
import 'package:learning_pwa/widgets/analytics/product_analytics_report_views.dart';

/// The Comparisons tab of `/admin/analytics` (ANA-205): what is compared, how far
/// it is, and the result once it may be seen.
class LessonComparisonsView extends StatelessWidget {
  const LessonComparisonsView(
    this.data, {
    super.key,
    required this.service,
    required this.onChanged,
  });

  final LessonComparisons data;
  final LessonComparisonService service;

  /// Called after one was started or stopped, so that the list is read again.
  final VoidCallback onChanged;

  Future<void> _change(
    BuildContext context, {
    required String title,
    required String text,
    required String action,
    required Future<void> Function() run,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (agreed != true) return;
    try {
      await run();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('That did not work. Nothing was changed.')),
      );
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnalyticsSection(
          title: 'Lesson comparisons',
          about:
              'People who opted in and have not opened the lesson before get '
              'one of two reviewed versions, picked at random. Both groups get '
              'the same questions, and only first answers count. Scores stay '
              'hidden until the planned number of people is reached or the '
              'comparison is over, because stopping when it looks good finds '
              'differences that are not there. The period above does not apply.',
          children: [
            AnalyticsFigure('Switch', data.switchOn ? 'On' : 'Off'),
            if (!data.switchOn)
              const Text(
                'While it is off, every lesson opens as published and nobody '
                'joins a comparison.',
              ),
            if (data.comparisons.isEmpty)
              const Text('No comparison has been written.'),
          ],
        ),
        for (final c in data.comparisons) _comparison(context, c),
        Text(
          'Read from the server at ${analyticsTime(data.asOf)}.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  String _state(LessonComparison c) {
    if (c.startedAt == null) return 'Not started';
    if (c.givesOut(data.asOf)) {
      return data.switchOn ? 'Running' : 'Started, but the switch is off';
    }
    return c.status == ComparisonStatus.waiting
        ? 'Closed; the last answers may still come'
        : 'Over';
  }

  Widget _comparison(BuildContext context, LessonComparison c) {
    final error = Theme.of(context).colorScheme.error;
    Widget warning(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: TextStyle(color: error)),
    );
    return AnalyticsSection(
      title: c.question,
      about: c.difference,
      children: [
        AnalyticsFigure('Lesson', c.lessonTitle),
        AnalyticsFigure('Reviewed by', c.reviewedBy),
        AnalyticsFigure(
          'Decided by',
          'first answers to ${c.questions} '
              '${c.questions == 1 ? 'question' : 'questions'}, '
              'within ${c.answerDays} days of opening the lesson',
        ),
        AnalyticsFigure('Planned', '${c.peoplePerGroup} people in each group'),
        AnalyticsFigure('State', _state(c)),
        if (c.startedAt case final started?) ...[
          AnalyticsFigure('Started', analyticsTime(started)),
          AnalyticsFigure(
            c.stoppedAt == null ? 'Ends at the latest' : 'Stopped',
            analyticsTime(c.stoppedAt ?? c.endsAt!),
          ),
          AnalyticsFigure('Opened the lesson', _people(c.opened.people, c.opened.isWithheld)),
          AnalyticsFigure(
            'Answered, and had their ${c.answerDays} days',
            _people(c.answered.people, c.answered.isWithheld),
          ),
        ],
        if (c.lessonChanged)
          warning(
            'The published lesson was changed or withdrawn after the other '
            'version was written. Everyone gets the published lesson.',
          ),
        if (c.otherClearlyWorse)
          warning(
            'People who get the other version score clearly lower. '
            'Stop this comparison.',
          ),
        if (c.uneven)
          warning(
            'The groups differ in size more than chance explains. Do not trust '
            'the result until the reason is known.',
          ),
        ..._result(c),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (c.startedAt == null && !c.lessonChanged)
              FilledButton(
                onPressed: () => _change(
                  context,
                  title: 'Start this comparison?',
                  text:
                      'From now on, people who opted in and open '
                      '“${c.lessonTitle}” for the first time get one of the two '
                      'versions at random, for 180 days at most. It cannot be '
                      'started a second time.',
                  action: 'Start',
                  run: () => service.start(c.id),
                ),
                child: const Text('Start'),
              ),
            if (c.startedAt != null && c.stoppedAt == null)
              OutlinedButton(
                onPressed: () => _change(
                  context,
                  title: 'Stop this comparison?',
                  text:
                      'Everyone gets the published lesson again. It cannot be '
                      'started a second time. Stopping before the planned number '
                      'of people makes the result less certain.',
                  action: 'Stop',
                  run: () => service.stop(c.id),
                ),
                child: const Text('Stop'),
              ),
            TextButton(
              onPressed: () => context.push('/lesson/${c.lessonId}'),
              child: const Text('Open the lesson'),
            ),
          ],
        ),
      ],
    );
  }

  String _people(int? people, bool withheld) => withheld
      ? 'Withheld (fewer than 5 people)'
      : people == 0
      ? 'Nobody yet'
      : '$people people';

  List<Widget> _result(LessonComparison c) {
    final r = c.result;
    if (r == null) {
      return [
        if (c.status == ComparisonStatus.waiting)
          const AnalyticsFigure('Scores', 'Hidden until the end'),
        if (c.status == ComparisonStatus.tooFew)
          const AnalyticsFigure('Scores', 'Never shown: under 20 people in a group'),
      ];
    }
    String percent(double? share) => share == null
        ? 'Not shown (a few people)'
        : '${(share * 100).toStringAsFixed(0)}%';
    String points(double change) {
      final sign = change > 0 ? '+' : change < 0 ? '−' : '';
      return '$sign${(change.abs() * 100).toStringAsFixed(1)}';
    }

    List<Widget> group(String name, ComparisonGroup g) => [
      AnalyticsFigure('$name: average score', percent(g.score)),
      AnalyticsFigure('People counted', '${g.people}', indent: true),
      AnalyticsFigure('Answered a question', percent(g.answeredShare), indent: true),
      AnalyticsFigure('Finished the lesson', percent(g.finishedShare), indent: true),
    ];

    return [
      ...group('Published version', r.published),
      ...group('Other version', r.other),
      AnalyticsFigure('Difference', '${points(r.change)} points'),
      AnalyticsFigure(
        'Plausible range',
        '${points(r.low)} to ${points(r.high)} points',
        indent: true,
      ),
      Text(
        r.low > 0
            ? 'The other version taught more, as far as these questions show. '
                  'Publish it as the next version of the lesson.'
            : r.high < 0
            ? 'The published version taught more, as far as these questions '
                  'show. Keep it.'
            : 'The range includes zero: no clear difference. Keep the published '
                  'version.',
        key: const Key('comparison_verdict'),
      ),
      if (c.status == ComparisonStatus.fewerThanPlanned)
        const Text(
          'Fewer people than planned, so a difference is easier to miss and '
          'less certain when it is found.',
        ),
      const Text(
        'Compare the shares who answered. If they differ much, the people who '
        'answered may not be alike, and the difference may come from that.',
      ),
    ];
  }
}
