import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';

QuestionMap _map() => QuestionMap.fromJson(
  jsonDecode(File('content/figure_it_out/question_map.json').readAsStringSync())
      as Map<String, dynamic>,
);

LearningTarget _goal(String id, String title) => LearningTarget(
  id: id,
  targetType: TargetType.standardizedExam,
  title: title,
  slug: id,
  isOfficial: true,
  isPublic: true,
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

const _nurse = OnetJob(
  code: '29-1141.00',
  title: 'Registered Nurses',
  skills: [],
  tasks: ['Record patients\' medical information and vital signs.'],
);

/// The interview follows content/figure_it_out/question_map.json
/// (figure-it-out plan §3, FIO-2).
void main() {
  late QuestionMap map;
  late InterviewEngine engine;

  setUp(() {
    map = _map();
    engine = InterviewEngine(map);
  });

  InterviewState tap(InterviewState s, String answerId) {
    final q = engine.question(s);
    return engine.pickOne(s, q.answers.firstWhere((a) => a.id == answerId));
  }

  group('the map', () {
    test('reads every question, with templates filled in', () {
      expect(map.questions, hasLength(46));
      expect(map.tiles, hasLength(13));
      final level = map.questions['c_overview_level']!;
      expect(level.template, 'level');
      expect(level.kind, QuestionKind.pickOne);
      expect(level.answers.map((a) => a.next).toSet(), {'end:plan_card'});
      expect(
        map.questions['a_have']!.answers.every((a) => a.next == null),
        isTrue,
      );
    });

    test('Step 1 has the eight cards in the plan order', () {
      expect(map.questions[map.start]!.answers.map((a) => a.id), [
        'no_idea',
        'know_area',
        'know_job',
        'know_credential',
        'in_program',
        'one_thing',
        'for_someone',
        'read_write',
      ]);
    });
  });

  group('moving through', () {
    test('the job path ends on the plan card in six questions or fewer', () {
      var s = InterviewState.start(map);
      s = tap(s, 'know_job');
      expect(s.current, 'c_job');
      s = engine.answer(
        s,
        const InterviewAnswer(
          jobCode: '29-1141.00',
          title: 'Registered Nurses',
        ),
      );
      s = tap(s, 'training');
      s = tap(s, 'brand_new');
      s = engine.answer(s, const InterviewAnswer(picks: ['experience']));
      expect(s.current, 'c_training_state');
      s = engine.answer(s, const InterviewAnswer(state: 'OH'));
      expect(s.finished, isTrue);
      expect(s.endId, 'plan_card');
      expect(s.trail.length, lessThanOrEqualTo(map.maxTaps));
    });

    test('Skip goes where the map says', () {
      var s = tap(InterviewState.start(map), 'no_idea');
      s = engine.skip(s);
      expect(s.current, 'a_for');
      expect(s.answers['a_enjoy']!.skipped, isTrue);
    });

    test('"Not sure" twice stops asking and shows the plan', () {
      var s = tap(InterviewState.start(map), 'know_area');
      s = engine.notSure(s);
      expect(s.finished, isFalse);
      expect(s.current, 'b_want');
      s = engine.notSure(s);
      expect(s.finished, isTrue);
      expect(s.endId, 'plan_card');
    });

    test('"Not sure" at the directions offers the deep dive', () {
      var s = tap(InterviewState.start(map), 'no_idea');
      s = engine.answer(s, const InterviewAnswer(picks: ['caring']));
      s = tap(s, 'job');
      s = engine.notSure(s);
      expect(s.endId, 'deep_dive');
    });

    test('"Show me what you\'ve got so far" ends at once', () {
      var s = tap(InterviewState.start(map), 'know_job');
      s = engine.soFar(s);
      expect(s.endId, 'plan_card');
    });

    test('Back steps out of the plan, then question by question', () {
      var s = tap(InterviewState.start(map), 'know_area');
      s = engine.notSure(s);
      s = engine.notSure(s);
      expect(s.finished, isTrue);
      s = engine.back(s)!;
      expect(s.finished, isFalse);
      expect(s.current, 'b_want');
      expect(s.notSureCount, 1, reason: 'the one before b_want still counts');
      s = engine.back(s)!;
      expect(s.current, 'b_area');
      expect(s.notSureCount, 0);
      s = engine.back(s)!;
      expect(s.current, 'step1');
      expect(engine.back(s), isNull);
    });

    test('answers left behind by Back are not used', () {
      var s = tap(InterviewState.start(map), 'no_idea');
      s = engine.answer(s, const InterviewAnswer(picks: ['science']));
      s = engine.back(s)!;
      expect(engine.tiles(s), isEmpty);
      expect(s.answers['a_enjoy']!.picks, [
        'science',
      ], reason: 'kept to pre-fill');
    });

    test('the book card ends at the pictures path', () {
      final s = tap(InterviewState.start(map), 'read_write');
      expect(s.endId, 'pictures_path');
      expect(map.ends['pictures_path']!.route, '/literacy/who');
    });
  });

  group('choosing for a child', () {
    test('a child under 13 ends on the child plan, even from "so far"', () {
      var s = tap(InterviewState.start(map), 'for_someone');
      s = tap(s, 'child');
      expect(engine.forChild(s), isFalse);
      s = tap(s, 'age_6_8');
      expect(engine.forChild(s), isTrue);
      expect(engine.underEighteen(s), isTrue);
      final early = engine.soFar(s);
      expect(early.endId, 'plan_card_child');
      s = engine.answer(s, const InterviewAnswer(picks: ['nature_animals']));
      s = tap(s, 'brand_new');
      expect(s.endId, 'plan_card_child');
    });

    test('a teen is under 18 but not on the child path', () {
      var s = tap(InterviewState.start(map), 'for_someone');
      s = tap(s, 'child');
      s = tap(s, 'age_13_17');
      expect(s.current, 'g_teen_enjoy');
      expect(engine.forChild(s), isFalse);
      expect(engine.underEighteen(s), isTrue);
    });
  });

  group('the plan card', () {
    late PlanBuilder builder;
    setUp(() => builder = PlanBuilder(engine));

    test('a goal with lessons starts where the level says', () {
      var s = tap(InterviewState.start(map), 'know_credential');
      s = engine.answer(
        s,
        const InterviewAnswer(targetId: 'clep', title: 'CLEP College Algebra'),
      );
      s = tap(s, 'study');
      s = tap(s, 'know_little');
      s = engine.answer(s, InterviewAnswer(date: DateTime(2027, 3, 12)));
      final plan = builder.build(
        s,
        PlanFacts(
          goal: _goal('clep', 'CLEP College Algebra'),
          goalHasContent: true,
        ),
      );
      expect(plan.noLessons, isFalse);
      expect(plan.aim, 'CLEP College Algebra');
      expect(plan.steps.first.label, contains('short check'));
      expect(plan.steps.first.route, '/target/clep');
      expect(plan.steps.last.label, 'Your date: 12 March 2027');
      expect(plan.startingPoint, 'I know a little');
      expect(plan.why, 'You picked "What to study for it".');
    });

    test('a goal with nothing to study gets the no-lessons ending', () {
      var s = tap(InterviewState.start(map), 'know_credential');
      s = engine.answer(
        s,
        const InterviewAnswer(targetId: 'x', title: 'Food handler card'),
      );
      s = engine.soFar(s);
      final plan = builder.build(
        s,
        PlanFacts(goal: _goal('x', 'Food handler card')),
      );
      expect(plan.noLessons, isTrue);
      expect(plan.steps.map((p) => p.label), [
        'Look for something close in Library',
        'Make your own',
      ]);
      expect(plan.steps.first.route, '/library?search=Food+handler+card');
    });

    test('a job: its page first, apprenticeships ahead of schools with work '
        'experience, and plain words for how long', () {
      var s = tap(InterviewState.start(map), 'know_job');
      s = engine.answer(
        s,
        const InterviewAnswer(
          jobCode: '29-1141.00',
          title: 'Registered Nurses',
        ),
      );
      s = tap(s, 'training');
      s = tap(s, 'brand_new');
      s = engine.answer(
        s,
        const InterviewAnswer(picks: ['experience', 'some_college']),
      );
      s = engine.answer(s, const InterviewAnswer(state: 'OH'));
      final plan = builder.build(
        s,
        const PlanFacts(
          job: _nurse,
          jobEntry: JobFinderEntry(
            code: '29-1141.00',
            zone: 4,
            interests: [2, 4, 1, 6, 2, 4],
            names: [],
          ),
          schoolsOn: true,
          trainingOn: true,
        ),
      );
      expect(plan.aim, 'Registered Nurses');
      expect(plan.aimDetail, contains('about 4 years'));
      expect(plan.steps.map((p) => p.route), [
        '/taxonomy/occupation/29-1141.00',
        '/training-apprenticeships',
        '/schools-programs',
        '/library?type=exam',
        '/library?search=Registered+Nurses',
      ]);
      expect(plan.steps[2].detail, contains('Ohio'));
    });

    test('switched-off pages are left out', () {
      var s = tap(InterviewState.start(map), 'know_job');
      s = engine.answer(
        s,
        const InterviewAnswer(
          jobCode: '29-1141.00',
          title: 'Registered Nurses',
        ),
      );
      s = tap(s, 'licence');
      s = engine.soFar(s);
      final plan = builder.build(s, const PlanFacts(job: _nurse));
      expect(
        plan.steps.map((p) => p.route),
        isNot(contains('/schools-programs')),
      );
      expect(
        plan.steps.map((p) => p.route),
        isNot(contains('/training-apprenticeships')),
      );
    });

    test('a child plan never opens a job page or Make your own', () {
      var s = tap(InterviewState.start(map), 'for_someone');
      s = tap(s, 'child');
      s = tap(s, 'age_9_12');
      s = engine.answer(s, const InterviewAnswer(picks: ['science']));
      s = engine.soFar(s);
      final none = builder.build(s, const PlanFacts(job: _nurse));
      expect(none.noLessons, isTrue);
      expect(none.steps.map((p) => p.route), ['/library']);
      final some = builder.build(
        s,
        PlanFacts(areaGoals: [_goal('bio', 'Biology')]),
      );
      expect(some.steps.first.route, '/target/bio');
      expect(some.aimDetail, 'Something to explore together');
    });

    test('"why this fits" uses only the learner\'s own answers', () {
      var s = tap(InterviewState.start(map), 'no_idea');
      s = engine.answer(s, const InterviewAnswer(picks: ['caring', 'science']));
      s = tap(s, 'job');
      s = engine.soFar(s);
      final plan = builder.build(
        s,
        PlanFacts(areaGoals: [_goal('bio', 'Biology')]),
      );
      expect(
        plan.why,
        'You said you like caring for people and science. '
        'You picked "Earn more or get a job".',
      );
      expect(plan.aim, 'Caring for people and Science');
    });
  });

  group('job suggestions', () {
    test('only the picked groups, best interest fit first, never by pay', () {
      final words = OnetJobWords(
        release: 'O*NET 31.0',
        credit: 'c',
        jobs: const [
          OnetJob(
            code: '29-1141.00',
            title: 'Registered Nurses',
            skills: [],
            tasks: [],
          ),
          OnetJob(
            code: '29-1071.00',
            title: 'Physician Assistants',
            skills: [],
            tasks: [],
          ),
          OnetJob(
            code: '47-2111.00',
            title: 'Electricians',
            skills: [],
            tasks: [],
          ),
        ],
      );
      final finder = JobFinderData(
        release: 'O*NET 31.0',
        credit: 'c',
        interestAreas: map.interestAreas,
        byCode: const {
          '29-1141.00': JobFinderEntry(
            code: '29-1141.00',
            zone: 3,
            interests: [2, 4, 1, 6, 2, 4],
            names: [],
          ),
          '29-1071.00': JobFinderEntry(
            code: '29-1071.00',
            zone: 5,
            interests: [2, 6, 1, 7, 2, 3],
            names: [],
          ),
          '47-2111.00': JobFinderEntry(
            code: '47-2111.00',
            zone: 3,
            interests: [7, 3, 1, 1, 2, 3],
            names: [],
          ),
        },
      );
      final jobs = suggestJobs(words, finder, [
        map.tile('caring')!,
      ], map.interestAreas);
      expect(jobs.map((j) => j.title), [
        'Physician Assistants',
        'Registered Nurses',
      ]);
    });

    test('job zones in plain words', () {
      expect(
        [for (var z = 1; z <= 5; z++) jobZoneInWords(z)],
        [
          'a few months or less',
          'a few months to a year',
          '1 to 2 years',
          'about 4 years',
          'more than 4 years',
        ],
      );
    });
  });
}
