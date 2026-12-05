import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';

/// Answers captured from the real functions, over the fixtures of
/// `supabase/tests/ana_108_admin_surfaces_test.sql`.
Map<String, dynamic> answer(String name) {
  final all = jsonDecode(
    File('test/fixtures/analytics/ana_108_reports.json').readAsStringSync(),
  );
  return (all as Map)[name] as Map<String, dynamic>;
}

void main() {
  group('usage', () {
    test('full answer', () {
      final r = UsageReport.fromJson(answer('usage_full'));
      expect(r.status, 'measured');
      expect(
        {for (final p in r.searches!.parts!) p.key: p.count.people},
        {'none': 5, 'few': 5, 'many': 16},
      );
      expect(r.noResultShare, 0.185);
      expect(r.officialLinks!.total.isWithheld, isTrue);
      expect(r.gapLessonsOpened!.count, 0);
      expect(r.notMeasured, hasLength(3));
    });

    test('official links: shown, opened and the seven days after', () {
      final r = UsageReport.fromJson(answer('usage_full'));
      final j = r.linkJourney!;
      expect(j.shown.total.count, 34);
      expect(j.opened.parts!.first.count.people, 7);
      expect(j.openedShare, 0.353);
      expect(j.later!.returned.count, 12);
      expect(j.later!.returnedShare, 0.462);
      expect(j.later!.answered.isWithheld, isTrue);
      expect(j.later!.to.difference(j.later!.from), const Duration(days: 7));
      expect(r.linkSources.map((s) => s.listings), [1, 0, 1, 0]);
      expect(r.linkSources[2].newestCheck, DateTime.utc(2001, 2, 5));
    });

    test('nothing is seven days old: unknown, not zero', () {
      final r = UsageReport.fromJson(answer('usage_part_withheld'));
      expect(r.linkJourney!.later, isNull);
      expect(r.linkJourney!.openedShare, isNull);
      expect(r.linkJourney!.opened.total.isWithheld, isTrue);
    });

    test('where links come from is there without any figures', () {
      final r = UsageReport.fromJson(answer('usage_empty'));
      expect(r.linkJourney, isNull);
      expect(r.linkSources, hasLength(4));
      expect(
        () => UsageReport.fromJson(answer('usage_empty')..remove('link_sources')),
        throwsFormatException,
      );
      expect(
        () => UsageReport.fromJson(answer('usage_full')..remove('link_journey')),
        throwsFormatException,
      );
    });

    test('simulations: started, how they ended and which were finished', () {
      final r = UsageReport.fromJson(answer('usage_full')).simulations!;
      expect(r.started.total.count, 43);
      expect({for (final p in r.ended.parts!) p.key: p.count.count}, {
        'completed': 6,
        'left': 5,
        'failed': 0,
      });
      expect(r.completed.total.people, 6);
      expect(r.completedShare, 0.14);
      final part = UsageReport.fromJson(answer('usage_part_withheld'));
      expect(part.simulations!.completed.parts, isNull);
      expect(part.simulations!.completedShare, isNull);
      expect(
        () => UsageReport.fromJson(answer('usage_full')..remove('simulations')),
        throwsFormatException,
      );
    });

    test('a withheld part leaves the total and hides every part', () {
      final r = UsageReport.fromJson(answer('usage_part_withheld'));
      expect(r.searches!.total.count, 12);
      expect(r.searches!.parts, isNull);
      expect(r.noResultShare, isNull);
    });

    test('nothing recorded and a small group carry no figures', () {
      for (final name in ['usage_empty', 'usage_small']) {
        final r = UsageReport.fromJson(answer(name));
        expect(r.status, isNot('measured'));
        expect(r.activePeople, isNull);
        expect(r.searches, isNull);
      }
    });

    test('refuses figures in a withheld report', () {
      expect(
        () => UsageReport.fromJson(answer('usage_small')..['active_people'] = 3),
        throwsFormatException,
      );
    });

    test('refuses a missing figure rather than showing zero', () {
      expect(
        () => UsageReport.fromJson(answer('usage_full')..remove('lessons_opened')),
        throwsFormatException,
      );
    });
  });

  group('learning', () {
    test('full answer keeps evidence, marks and activity apart', () {
      final r = LearningReport.fromJson(answer('learning_full'));
      expect(r.scoredQuestions!.count, 10);
      expect(r.lessonsMarkedComplete!.count, 5);
      expect(r.studyMinutes!.count, 18);
      expect(r.timedExamsFinished!.count, 0);
      expect(r.goalsCreated!.parts, hasLength(7));
    });

    test('before and after, and a part that is not shown', () {
      final c = LearningReport.fromJson(answer('learning_full')).learningChange!;
      expect(c.finished.isWithheld, isTrue);
      expect(c.after.compared.people, 20);
      expect(c.after.averages!.change, 0.475);
      expect(c.after.directions, (higher: 15, same: 0, lower: 5));
      expect(c.later.compared.people, 8);
      expect(c.later.averages, isNull);
      expect(c.later.directions, isNull);
    });

    test('an answer that says more than it may is refused', () {
      void refused(void Function(Map<String, dynamic> after) change) {
        final json = answer('learning_full');
        change((json['learning_change'] as Map)['after'] as Map<String, dynamic>);
        expect(() => LearningReport.fromJson(json), throwsFormatException);
      }

      // Averages of fewer than 20 people.
      refused((a) => a
        ..['compared'] = {'status': 'measured', 'people': 19, 'count': 21}
        ..['directions'] = {'higher': 14, 'same': 0, 'lower': 5});
      // A direction that rests on three people.
      refused((a) => a['directions'] = {'higher': 17, 'same': 0, 'lower': 3});
      // Directions that are not about the people compared.
      refused((a) => a['directions'] = {'higher': 15, 'same': 5, 'lower': 5});
      // Directions beside a withheld number of people.
      refused((a) => a
        ..['compared'] = {'status': 'withheld'}
        ..['averages'] = null);
      refused((a) => (a['averages'] as Map)['first'] = 1.2);
      refused((a) => (a['averages'] as Map)['low'] = 0.6);
      refused((a) => a.remove('compared'));
      expect(
        () => LearningReport.fromJson(
          answer('learning_full')..remove('learning_change'),
        ),
        throwsFormatException,
      );
      expect(
        () => LearningReport.fromJson(
          answer('learning_small')
            ..['learning_change'] = answer('learning_full')['learning_change'],
        ),
        throwsFormatException,
      );
    });

    test('content is there when nobody opted in', () {
      final r = LearningReport.fromJson(answer('learning_empty'));
      expect(r.status, 'not_measured');
      expect(r.scoredQuestions, isNull);
      expect(r.content.objectives, greaterThan(0));
      expect(r.content.objectivesComparable, greaterThan(0));
    });
  });

  group('operations', () {
    test('full answer', () {
      final r = OperationsReport.fromJson(answer('operations_full'));
      expect(r.eventsAccepted, 62);
      expect(r.lateEvents, 5);
      expect(r.accounts.optedIn.people, 30);
      expect(r.cleanUpOverdue, isFalse);
      expect(r.failuresByCause!.total.count, 11);
      expect(r.lastCleanUpAt, DateTime.utc(2026, 12, 2, 5, 20, 0, 123, 450));
      expect(r.cleanUpLate, isFalse);
    });

    test('daily checks: passed, failed and never run', () {
      final json = answer('operations_full');
      final r = OperationsReport.fromJson(json).dailyChecks;
      expect(r.status, 'ok');
      expect(r.checks, hasLength(8));
      final never = OperationsReport.fromJson(answer('operations_empty'));
      expect(never.dailyChecks.status, 'not_running');
      expect(never.dailyChecks.lastRunAt, isNull);

      // A failed check can never read as "all passed".
      final checks = json['daily_checks'] as Map;
      (checks['checks'] as List).first['ok'] = false;
      expect(() => OperationsReport.fromJson(json), throwsFormatException);
      checks['status'] = 'problem';
      expect(OperationsReport.fromJson(json).dailyChecks.checks.first.ok, isFalse);
      json.remove('daily_checks');
      expect(() => OperationsReport.fromJson(json), throwsFormatException);
    });

    test('a clean-up that stopped is late; one that never ran is not', () {
      final json = answer('operations_full');
      (json['retention'] as Map)['last_run_at'] = '2026-11-30T05:20:00+00:00';
      expect(OperationsReport.fromJson(json).cleanUpLate, isTrue);
      final never = OperationsReport.fromJson(answer('operations_empty'));
      expect(never.lastCleanUpAt, isNull);
      expect(never.cleanUpLate, isFalse);
    });

    test('a small group shows neither counts nor the last event', () {
      final r = OperationsReport.fromJson(answer('operations_small'));
      expect(r.eventsAccepted, isNull);
      expect(r.lastReceivedAt, isNull);
      expect(r.accounts.optedIn.isWithheld, isTrue);
      final leaking = answer('operations_small');
      (leaking['pipeline'] as Map)['events_accepted'] = 2;
      expect(() => OperationsReport.fromJson(leaking), throwsFormatException);
    });
  });

  group('gaps', () {
    Map<String, dynamic> gaps(String name) =>
        (jsonDecode(
                  File(
                    'test/fixtures/analytics/ana_204_gaps.json',
                  ).readAsStringSync(),
                )
                as Map)[name]
            as Map<String, dynamic>;

    test('full answer', () {
      final r = GapReport.fromJson(gaps('full'));
      expect(r.goals.first, (title: 'ANA-204 nothing', has: 'nothing', people: 7));
      expect(r.goals.where((g) => g.people != null), hasLength(1));
      expect(r.missing.keys, ['teach', 'example', 'practice', 'check']);
      expect((r.openRequests, r.requestsToReview), (2, 1));
      expect(r.searches!.first.foundNothing.count, 6);
      expect(r.searches!.first.share, 0.231);
      expect(r.searches!.last.share, isNull);
    });

    test('content is there when nobody opted in or searched', () {
      final r = GapReport.fromJson(gaps('empty'));
      expect(r.choiceStatus, 'not_measured');
      expect(r.searchStatus, 'not_measured');
      expect(r.searches, isNull);
      expect(r.goals, isNotEmpty);
    });

    test('refuses a goal chosen by one to four people', () {
      final json = gaps('full');
      ((json['goals'] as Map)['without_curriculum'] as List)[1]['people'] = 3;
      expect(() => GapReport.fromJson(json), throwsFormatException);
    });

    test('refuses choices or searches in a withheld report', () {
      final goals = gaps('small');
      ((goals['goals'] as Map)['without_curriculum'] as List)[0]['people'] = 7;
      expect(() => GapReport.fromJson(goals), throwsFormatException);
      final searches = gaps('small');
      (searches['searches'] as Map)['places'] =
          (gaps('full')['searches'] as Map)['places'];
      expect(() => GapReport.fromJson(searches), throwsFormatException);
    });

    test('refuses a missing figure rather than showing zero', () {
      final json = gaps('full');
      ((json['objectives'] as Map)['missing'] as Map).remove('check');
      expect(() => GapReport.fromJson(json), throwsFormatException);
    });
  });

  group('first steps', () {
    Map<String, dynamic> steps(String name) =>
        (jsonDecode(
                  File(
                    'test/fixtures/analytics/mkt_104_first_steps.json',
                  ).readAsStringSync(),
                )
                as Map)[name]
            as Map<String, dynamic>;

    test('full answer, with the days of choosing kept in UTC', () {
      final r = FirstStepsReport.fromJson(steps('full'));
      expect(r.choseGoal!.people, 24);
      expect(
        {for (final e in r.steps!.entries) e.key: e.value.people},
        {'started': 9, 'studied': 9, 'answered': 7, 'another_day': 9},
      );
      expect(r.startedShare, 0.375);
      expect(r.firstDay, DateTime.utc(2026, 11, 20));
      expect(r.lastDay, DateTime.utc(2026, 11, 26));
      expect(r.notMeasured, hasLength(3));
    });

    test('a withheld step leaves the others', () {
      final r = FirstStepsReport.fromJson(steps('part_withheld'));
      expect(r.steps!['answered']!.isWithheld, isTrue);
      expect(r.steps!['studied']!.people, 5);
      expect(r.startedShare, isNull);
    });

    test('nobody, too few opted in and too few chose carry no steps', () {
      for (final name in ['empty', 'small']) {
        final r = FirstStepsReport.fromJson(steps(name));
        expect(r.choseGoal, isNull);
        expect(r.steps, isNull);
      }
      final few = FirstStepsReport.fromJson(steps('few_chose'));
      expect(few.choseGoal!.isWithheld, isTrue);
      expect(few.steps, isNull);
    });

    test('refuses figures that should have been withheld', () {
      expect(
        () => FirstStepsReport.fromJson(
          steps('small')..['chose_goal'] = steps('full')['chose_goal'],
        ),
        throwsFormatException,
      );
      expect(
        () => FirstStepsReport.fromJson(
          steps('few_chose')..['steps'] = steps('full')['steps'],
        ),
        throwsFormatException,
      );
    });

    test('refuses a missing step or day rather than guessing', () {
      final json = steps('full');
      (json['steps'] as List).removeLast();
      expect(() => FirstStepsReport.fromJson(json), throwsFormatException);
      expect(
        () => FirstStepsReport.fromJson(steps('full')..remove('last_day')),
        throwsFormatException,
      );
    });
  });

  test('a count resting on one to four people is refused', () {
    expect(
      () => AnalyticsCount.fromJson({'status': 'measured', 'people': 3, 'count': 9}),
      throwsFormatException,
    );
    expect(
      () => AnalyticsCount.fromJson({'status': 'withheld', 'count': 9}),
      throwsFormatException,
    );
  });
}
