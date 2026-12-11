import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/curriculum_node.dart';
import 'package:learning_pwa/models/goal_finder/basics_check.dart';
import 'package:learning_pwa/models/goal_finder/interest_quiz.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/goal_finder/our_checks.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/goal_finder/self_check.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';

QuestionMap _map() => QuestionMap.fromJson(
  jsonDecode(File('content/figure_it_out/question_map.json').readAsStringSync())
      as Map<String, dynamic>,
);

/// The ORVIS key (https://ipip.ori.org/newORVISKey.htm, checked
/// 2026-12-10): which item numbers belong to which scale. Our items must
/// each come from their own scale.
const _orvisKey = <OrvisArea, Set<int>>{
  OrvisArea.leadership: {1, 9, 17, 25, 33, 41, 49, 57, 65, 73, 81, 86},
  OrvisArea.organization: {2, 10, 18, 26, 34, 42, 50, 58, 66, 74, 82, 87, 90},
  OrvisArea.altruism: {3, 11, 19, 27, 35, 43, 51, 59, 67, 75, 83, 88, 91},
  OrvisArea.creativity: {4, 12, 20, 28, 36, 44, 52, 60, 68, 76, 84, 85, 89, 92},
  OrvisArea.analysis: {5, 13, 21, 29, 37, 45, 53, 61, 69, 77},
  OrvisArea.production: {6, 14, 22, 30, 38, 46, 54, 62, 70, 78},
  OrvisArea.adventure: {7, 15, 23, 31, 39, 47, 55, 63, 71, 79},
  OrvisArea.erudition: {8, 16, 24, 32, 40, 48, 56, 64, 72, 80},
};

/// Every item of [areas] answered [value], the rest [rest] (null: skipped).
QuizResult _answer(Map<OrvisArea, int> areas, {int? rest = 1}) => QuizResult({
  for (final i in quizItems)
    if (areas[i.area] ?? rest case final v?) i.id: v,
});

const _jobsJson = {
  'release': 'O*NET 31.0',
  'credit': 'credit',
  'skills': <String>[],
  'jobs': [
    {
      'code': '15-1252.00',
      'title': 'Software Developers',
      'skills': <int>[],
      'tasks': <String>[],
    },
    {
      'code': '15-1232.00',
      'title': 'Computer User Support Specialists',
      'skills': <int>[],
      'tasks': <String>[],
    },
    {
      'code': '43-9021.00',
      'title': 'Data Entry Keyers',
      'skills': <int>[],
      'tasks': <String>[],
    },
    {
      'code': '47-2031.00',
      'title': 'Carpenters',
      'skills': <int>[],
      'tasks': <String>[],
    },
    {
      'code': '29-1141.00',
      'title': 'Registered Nurses',
      'skills': <int>[],
      'tasks': <String>[],
    },
  ],
};

const _finderJson = {
  'release': 'O*NET 31.0',
  'credit': 'credit',
  'interest_areas': [
    'Realistic',
    'Investigative',
    'Artistic',
    'Social',
    'Enterprising',
    'Conventional',
  ],
  'jobs': [
    {
      'code': '15-1252.00',
      'zone': 4,
      'interests': [2, 7, 3, 1, 2, 5],
      'names': <String>[],
    },
    {
      'code': '15-1232.00',
      'zone': 3,
      'interests': [3, 5, 1, 3, 2, 5],
      'names': <String>[],
    },
    {
      'code': '43-9021.00',
      'zone': 2,
      'interests': [1, 2, 1, 1, 1, 7],
      'names': <String>[],
    },
    {
      'code': '47-2031.00',
      'zone': 2,
      'interests': [7, 2, 2, 1, 2, 3],
      'names': <String>[],
    },
    {
      'code': '29-1141.00',
      'zone': 4,
      'interests': [2, 4, 1, 7, 2, 3],
      'names': <String>[],
    },
  ],
};

CurriculumNode _node(
  String id,
  String title, {
  String? parent,
  int order = 0,
}) => CurriculumNode(
  id: id,
  targetVersionId: 'v1',
  parentId: parent,
  nodeType: parent == null ? 'domain' : 'objective',
  title: title,
  sortOrder: order,
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

/// Our own checks (figure-it-out plan §10, FIO-11).
void main() {
  group('the quick interest quiz (ORVIS, §10.1)', () {
    test('24 items, three per scale, each from its own ORVIS scale', () {
      expect(quizItems, hasLength(24));
      for (final area in OrvisArea.values) {
        final items = quizItems.where((i) => i.area == area).toList();
        expect(items, hasLength(3), reason: area.name);
        for (final i in items) {
          expect(_orvisKey[area], contains(i.orvis), reason: i.id);
        }
      }
      expect({for (final i in quizItems) i.id}, hasLength(24));
      expect({for (final i in quizItems) i.orvis}, hasLength(24));
    });

    test('the scales mix: no two in a row from the same scale', () {
      for (var i = 1; i < quizItems.length; i++) {
        expect(quizItems[i].area, isNot(quizItems[i - 1].area));
      }
    });

    test('spoken for the learner or for someone else', () {
      final item = quizItems.first;
      expect(item.spoken(), 'Would you like to lead a group of people?');
      expect(
        item.spoken(them: true),
        'Would they like to lead a group of '
        'people?',
      );
    });

    test('five faces, "Not sure" in the middle', () {
      expect([for (final f in quizFaces) f.value], [1, 2, 3, 4, 5]);
      expect(quizFaces[2].label, 'Not sure');
    });

    test('every scale maps to interest areas and to tiles in the map', () {
      final map = _map();
      for (final area in OrvisArea.values) {
        for (final r in orvisToRiasec[area]!.keys) {
          expect(map.interestAreas, contains(r));
        }
        expect(orvisToTiles[area], isNotEmpty);
        for (final id in orvisToTiles[area]!) {
          expect(map.tile(id), isNotNull, reason: id);
        }
      }
      // Every tile can come out of the quiz.
      final reachable = {for (final ids in orvisToTiles.values) ...ids};
      expect(reachable, {for (final t in map.tiles) t.id});
    });

    test('scale scores are the mean of the answered items; skips are left '
        'out', () {
      final r = QuizResult({'lead_group': 5, 'persuade': 3, 'plan_budget': 2});
      expect(r.areaScores[OrvisArea.leadership], 4);
      expect(r.areaScores[OrvisArea.organization], 2);
      expect(r.areaScores.containsKey(OrvisArea.altruism), isFalse);
      expect(r.answered, 3);
    });

    test('top areas: only above "Not sure", highest first, at most three', () {
      final r = _answer({
        OrvisArea.analysis: 5,
        OrvisArea.creativity: 4,
        OrvisArea.altruism: 4,
        OrvisArea.production: 4,
        OrvisArea.leadership: 3,
      });
      expect(r.topAreas(), [
        OrvisArea.analysis,
        OrvisArea.altruism,
        OrvisArea.creativity,
      ]);
      expect(r.nothingStoodOut, isFalse);
      expect(_answer({}, rest: 3).nothingStoodOut, isTrue);
      expect(QuizResult(const {}).nothingStoodOut, isTrue);
    });

    test('interest areas: weighted from the scales, unanswered left out', () {
      final r = _answer({
        OrvisArea.production: 5,
        OrvisArea.adventure: 2,
        OrvisArea.creativity: 4,
        OrvisArea.erudition: 1,
      }, rest: null);
      final riasec = r.riasec();
      // Realistic: production 5 (weight 1) and adventure 2 (weight 0.5).
      expect(riasec['Realistic'], closeTo(4, 0.001));
      // Artistic: creativity 4 (1) and words 1 (0.5).
      expect(riasec['Artistic'], closeTo(3, 0.001));
      // Investigative: only words and ideas, 1.
      expect(riasec['Investigative'], closeTo(1, 0.001));
      expect(riasec.containsKey('Social'), isFalse);
    });

    test('tiles: the closest scale wins, liked ones only, best first', () {
      final map = _map();
      final r = _answer({OrvisArea.adventure: 5, OrvisArea.altruism: 4});
      // Sports 5, nature 4.5 (adventure's second), caring 4.
      expect(
        [for (final t in r.tiles(map)) t.id],
        ['sports_fitness', 'nature_animals', 'caring'],
      );
      expect(_answer({}, rest: 2).tiles(map), isEmpty);
      expect(r.tiles(map, limit: 1).single.id, 'sports_fitness');
    });

    test('jobs: from O*NET interest scores, one per length of training, '
        'quickest first, never by pay', () {
      final words = OnetJobWords.fromJson(_jobsJson);
      final finder = JobFinderData.fromJson(_finderJson);
      final r = _answer({OrvisArea.analysis: 5, OrvisArea.organization: 5});
      expect(
        [for (final j in r.jobs(words, finder)) j.code],
        [
          '43-9021.00', // a few months to a year
          '15-1232.00', // 1 to 2 years
          '15-1252.00', // about 4 years
        ],
      );
      final hands = _answer({OrvisArea.production: 5});
      expect(hands.jobs(words, finder).first.code, '47-2031.00');
      expect(_answer({}, rest: 3).jobs(words, finder), isEmpty);
    });

    test('the credit names ORVIS and says it is not a test', () {
      expect(quizCredit, contains('Oregon Vocational Interest Scales'));
      expect(quizCredit, contains('ipip.ori.org'));
      expect(quizCredit, contains('not a test'));
    });
  });

  group('"Can you do this?" from the outline (§10.2)', () {
    final nodes = [
      _node('t2', 'Functions', order: 2),
      _node('t1', 'Equations', order: 1),
      _node('a', 'Solve linear equations', parent: 't1', order: 1),
      _node('b', 'Solve quadratics', parent: 't1', order: 2),
      _node('c', 'Graph a function', parent: 't2', order: 1),
      _node('t3', 'Review', order: 3),
    ];

    test('topics in outline order, each with its parts or itself', () {
      final list = SelfCheckList.fromNodes(nodes);
      expect(
        [for (final t in list.topics) t.title],
        ['Equations', 'Functions', 'Review'],
      );
      expect([for (final i in list.topics.first.items) i.id], ['a', 'b']);
      expect(list.topics.last.items.single.id, 't3');
      expect(list.items, hasLength(4));
    });

    test('a long outline becomes one tick per topic', () {
      final list = SelfCheckList.fromNodes(nodes, maxItems: 3);
      expect([for (final i in list.items) i.id], ['t1', 't2', 't3']);
      expect(SelfCheckList.fromNodes(const []).isEmpty, isTrue);
    });

    test('start with the first "Not yet", then the first "Not sure"', () {
      final list = SelfCheckList.fromNodes(nodes);
      final r = SelfCheckResult(list, {
        'a': CanDo.yes,
        'b': CanDo.yes,
        'c': CanDo.notSure,
        't3': CanDo.notYet,
      });
      expect(r.startWith?.id, 't3');
      expect(r.canDo, 2);
      expect(r.total, 4);
      expect([for (final t in r.known) t.id], ['t1']);
      expect([for (final t in r.toLearn) t.id], ['t2', 't3']);

      final unsure = SelfCheckResult(list, {'a': CanDo.yes});
      expect(unsure.startWith?.id, 't1', reason: 'unanswered is not sure');

      final all = SelfCheckResult(list, {
        for (final i in list.items) i.id: CanDo.yes,
      });
      expect(all.startWith, isNull);
      expect(all.canDo, 4);
    });
  });

  group('the basics check (§10.2)', () {
    test('nine items: three sounds, three letters, three numbers, each with '
        'exactly one right choice of three', () {
      for (final track in PreReaderTrack.values) {
        final items = basicsItemsFor(track);
        expect(items, hasLength(9));
        for (final area in BasicsArea.values) {
          expect(items.where((i) => i.area == area), hasLength(3));
        }
        for (final i in items) {
          expect(i.choices, hasLength(3), reason: i.id);
          expect(i.choices.where((c) => c.right), hasLength(1), reason: i.id);
        }
      }
    });

    test('the sound pictures come from the learner\'s track', () {
      final adult = basicsItemsFor(PreReaderTrack.adult).first;
      final youth = basicsItemsFor(PreReaderTrack.youth).first;
      expect(adult.choices.firstWhere((c) => c.right).spoken, 'Money');
      expect(youth.choices.firstWhere((c) => c.right).spoken, 'Monkey');
      expect(adult.choices.every((c) => c.picture), isTrue);
    });

    test('the right answer is not always in the same place', () {
      final places = {
        for (final i in basicsItemsFor(PreReaderTrack.adult))
          i.choices.indexWhere((c) => c.right),
      };
      expect(places, {0, 1, 2});
    });

    test('never a score: only where to start', () {
      final items = basicsItemsFor(PreReaderTrack.adult);
      int right(BasicsItem i) => i.choices.indexWhere((c) => c.right);
      int wrong(BasicsItem i) => (right(i) + 1) % 3;
      final allRight = BasicsResult(items, {
        for (final i in items) i.id: right(i),
      });
      expect(allRight.startWith, isEmpty);
      expect(allRight.lettersFirst, isFalse);

      final numbers = BasicsResult(items, {
        for (final i in items)
          i.id: i.area == BasicsArea.numbers ? wrong(i) : right(i),
      });
      expect(numbers.startWith, [BasicsArea.numbers]);
      expect(numbers.lettersFirst, isFalse);
      expect(numbers.numbersToo, isTrue);

      final sound = BasicsResult(items, {items.first.id: wrong(items.first)});
      expect(sound.startWith, [BasicsArea.sounds]);
      expect(sound.lettersFirst, isTrue);
      expect(
        BasicsResult(items, const {}).startWith,
        isEmpty,
        reason: 'skipped says nothing',
      );
    });

    test('no prompt names a level, a test or a score', () {
      for (final i in basicsItemsFor(PreReaderTrack.youth)) {
        expect(i.prompt.toLowerCase(), isNot(matches(r'level|test|score')));
      }
    });
  });

  group('when an outside site fails (§10.2)', () {
    test('ours for each outside tool we have one for', () {
      expect(ourCheckFor('interest_profiler'), OurCheck.interestQuiz);
      expect(ourCheckFor('my_level'), OurCheck.selfCheck);
      expect(ourCheckFor('basics'), OurCheck.basics);
      expect(ourCheckFor('my_next_move'), isNull);
    });

    test('broken, offline or "It didn\'t help": the outside card goes, '
        'ours stays', () {
      final fine = outsideOrOurs('interest_profiler');
      expect(fine.showOutside, isTrue);
      expect(fine.ours, OurCheck.interestQuiz);
      for (final choice in [
        outsideOrOurs('interest_profiler', linkBroken: true),
        outsideOrOurs('interest_profiler', online: false),
        outsideOrOurs('interest_profiler', didntHelp: true),
        outsideOrOurs('interest_profiler', child: true),
      ]) {
        expect(choice.showOutside, isFalse);
        expect(choice.ours, OurCheck.interestQuiz);
        expect(choice.isEmpty, isFalse);
      }
      expect(outsideOrOurs('my_next_move', linkBroken: true).isEmpty, isTrue);
    });

    test('ours open inside the app', () {
      expect(OurCheck.interestQuiz.route(), '/figure-it-out/quiz');
      expect(
        OurCheck.interestQuiz.route(child: true),
        '/figure-it-out/quiz?who=child',
      );
      expect(
        OurCheck.interestQuiz.route(forThem: true),
        '/figure-it-out/quiz?who=them',
      );
      expect(OurCheck.selfCheck.route(), isNull);
      expect(
        OurCheck.selfCheck.route(targetId: 'clep'),
        '/figure-it-out/self-check/clep',
      );
      expect(OurCheck.basics.route(), '/literacy/basics-check');
    });
  });

  group('the plan card offers the self-check', () {
    final map = _map();
    final engine = InterviewEngine(map);
    final goal = LearningTarget(
      id: 'clep',
      targetType: TargetType.standardizedExam,
      title: 'CLEP College Algebra',
      slug: 'clep',
      isOfficial: true,
      isPublic: true,
      createdAt: DateTime(2026, 12, 10),
      updatedAt: DateTime(2026, 12, 10),
    );

    InterviewState at(String level) {
      InterviewState tap(InterviewState s, String id) => engine.pickOne(
        s,
        engine.question(s).answers.firstWhere((a) => a.id == id),
      );
      var s = tap(InterviewState.start(map), 'know_credential');
      s = engine.answer(
        s,
        const InterviewAnswer(targetId: 'clep', title: 'CLEP College Algebra'),
      );
      s = tap(s, 'study');
      return tap(s, level);
    }

    test('for "I know a little", "I\'ve done some" and "I\'m close"', () {
      for (final level in ['know_little', 'done_some', 'close']) {
        final plan = PlanBuilder(engine).build(
          engine.soFar(at(level)),
          PlanFacts(goal: goal, goalHasContent: true),
        );
        final step = plan.steps[1];
        expect(step.label, contains('Can you do this?'), reason: level);
        expect(step.route, '/figure-it-out/self-check/clep');
      }
    });

    test('not for brand new or done it, nor a goal with nothing in it', () {
      for (final level in ['brand_new', 'done_it']) {
        final plan = PlanBuilder(engine).build(
          engine.soFar(at(level)),
          PlanFacts(goal: goal, goalHasContent: true),
        );
        expect(
          plan.steps.where((s) => s.label.contains('Can you do this?')),
          isEmpty,
        );
      }
      final empty = PlanBuilder(
        engine,
      ).build(engine.soFar(at('know_little')), PlanFacts(goal: goal));
      expect(
        empty.steps.where((s) => s.label.contains('Can you do this?')),
        isEmpty,
      );
    });
  });
}
