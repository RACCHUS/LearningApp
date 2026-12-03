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

    test('content is there when nobody opted in', () {
      final r = LearningReport.fromJson(answer('learning_empty'));
      expect(r.status, 'not_measured');
      expect(r.scoredQuestions, isNull);
      expect(r.content.objectives, greaterThan(0));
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
