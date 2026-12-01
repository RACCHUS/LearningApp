import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/dashboard_progress_provider.dart';
import 'package:learning_pwa/services/progress/learner_activity_summary.dart';

const legacyA = '11111111-1111-4111-8111-111111111111';
const legacyB = '22222222-2222-4222-8222-222222222222';
const legacyC = '33333333-3333-4333-8333-333333333333';

void main() {
  group('ANA-002 dashboard progress from real sources', () {
    test('empty sources show zero counts and unmeasured time', () {
      final p = buildDashboardProgress(
        summary: const LearnerActivitySummary(),
        courseLessons: const {},
        studySets: const [],
        studySetSessions: 0,
        lessonTitles: const {},
      );
      expect(p.completedLessons, 0);
      expect(p.totalLessons, 0);
      expect(p.totalCourses, 0);
      expect(p.currentStreak, 0);
      expect(p.longestStreak, 0);
      expect(p.isStudyTimeMeasured, isFalse);
      expect(p.formattedTime, 'Not measured');
      expect(p.recentActivities, isEmpty);
    });

    test('lessons, courses, streak and time come from the inputs', () {
      final summary = LearnerActivitySummary(
        lessons: [
          LessonActivityState(
            contentKind: 'bundled_asset_lesson',
            contentId: 'prog_01_variables',
            completed: true,
            lastActivityAt: DateTime.utc(2026, 12, 1, 10),
          ),
          LessonActivityState(
            contentKind: 'legacy_lesson',
            contentId: legacyB,
            completed: false,
            lastActivityAt: DateTime.utc(2026, 11, 30, 10),
          ),
        ],
        measuredSeconds: 3900,
        currentStreak: 2,
        longestStreak: 5,
      );
      final p = buildDashboardProgress(
        summary: summary,
        courseLessons: {
          // Every lesson complete -> completed course.
          'course-done': {'prog_01_variables'},
          // One studied lesson, one not -> started, not complete.
          'course-open': {'prog_01_variables', legacyA},
          // No lesson studied -> not started.
          'course-untouched': {legacyC},
        },
        studySets: [
          (
            id: 's1',
            title: 'Set one',
            updatedAt: DateTime.utc(2026, 11, 30, 12),
          ),
        ],
        studySetSessions: 4,
        lessonTitles: const {'prog_01_variables': 'Variables'},
      );

      expect(p.completedLessons, 1);
      expect(p.totalLessons, 2);
      expect(p.completedCourses, 1);
      expect(p.totalCourses, 2);
      expect(p.currentStreak, 2);
      expect(p.longestStreak, 5);
      expect(p.formattedTime, '1h 5m');
      expect(p.totalStudySets, 1);
      expect(p.studySetSessionsCompleted, 4);

      expect(p.recentActivities.map((a) => a.title).toList(), [
        'Variables',
        'Set one',
        'Untitled lesson',
      ]);
      expect(p.recentActivities.first.progress, 1.0);
      // An unfinished lesson's partial progress is unknown, not invented.
      expect(p.recentActivities.last.progress, isNull);
    });

    test('formattedTime distinguishes zero, under a minute and unknown', () {
      expect(const DashboardProgress(totalStudySeconds: 0).formattedTime, '0m');
      expect(
        const DashboardProgress(totalStudySeconds: 30).formattedTime,
        '<1m',
      );
      expect(
        const DashboardProgress(totalStudySeconds: 3600).formattedTime,
        '1h',
      );
      expect(const DashboardProgress().formattedTime, 'Not measured');
    });

    test('recent activity is capped at ten, newest first', () {
      final summary = LearnerActivitySummary(
        lessons: [
          for (var i = 0; i < 12; i++)
            LessonActivityState(
              contentKind: 'bundled_asset_lesson',
              contentId: 'l$i',
              completed: false,
              lastActivityAt: DateTime.utc(2026, 11, 1 + i),
            ),
        ]..sort((a, b) => b.lastActivityAt.compareTo(a.lastActivityAt)),
      );
      final p = buildDashboardProgress(
        summary: summary,
        courseLessons: const {},
        studySets: const [],
        studySetSessions: 0,
        lessonTitles: const {},
      );
      expect(p.recentActivities, hasLength(10));
      expect(p.recentActivities.first.id, 'l11');
    });
  });

  group('ANA-004 course completion from course lessons', () {
    test('no course lessons means no started courses', () {
      final r = summarizeCourseCompletion(
        courseLessons: const {},
        lessons: [lesson(legacyA, completed: true)],
      );
      expect(r, (started: 0, completed: 0));
    });

    test('a course is complete only when all its lessons are', () {
      final r = summarizeCourseCompletion(
        courseLessons: {
          'c1': {legacyA, legacyB},
          'c2': {legacyA},
          'c3': {legacyC},
          'empty': <String>{},
        },
        lessons: [lesson(legacyA, completed: true), lesson(legacyB)],
      );
      expect(r, (started: 2, completed: 1));
    });

    test('un-completing a lesson re-opens its course', () {
      final r = summarizeCourseCompletion(
        courseLessons: {
          'c1': {legacyA},
        },
        lessons: [lesson(legacyA)],
      );
      expect(r, (started: 1, completed: 0));
    });
  });

  test(
    'ANA-002 guard: progress figures cannot come from random or mock data',
    () {
      expect(
        File('lib/services/progress_service.dart').existsSync(),
        isFalse,
        reason: 'the mock ProgressService was retired by ANA-002',
      );
      for (final path in [
        'lib/providers/dashboard_progress_provider.dart',
        'lib/services/progress/learner_activity_summary.dart',
        'lib/screens/progress/progress_dashboard_screen.dart',
        'lib/screens/progress/progress_screen.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, isNot(contains('Random(')), reason: path);
        expect(source, isNot(contains("import 'dart:math'")), reason: path);
        expect(source.toLowerCase(), isNot(contains('_getmock')), reason: path);
      }
    },
  );
}

LessonActivityState lesson(String id, {bool completed = false}) =>
    LessonActivityState(
      contentKind: 'legacy_lesson',
      contentId: id,
      completed: completed,
      lastActivityAt: DateTime.utc(2026, 12, 1),
    );
