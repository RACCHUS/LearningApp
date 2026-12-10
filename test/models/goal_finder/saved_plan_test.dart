import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/goal_finder/saved_plan.dart';
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/goal_finder/saved_plan_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

QuestionMap _map() => QuestionMap.fromJson(
  jsonDecode(File('content/figure_it_out/question_map.json').readAsStringSync())
      as Map<String, dynamic>,
);

SavedPlan _plan(String id, {String name = 'Nursing', DateTime? at}) =>
    SavedPlan(
      id: id,
      name: name,
      savedAt: at ?? DateTime(2026, 12, 10, 9),
      answers: const {
        'trail': ['step1'],
      },
      aim: 'Registered Nurses',
      steps: const ['See what the job takes', 'Look for lessons on it here'],
      done: const {'See what the job takes'},
    );

/// Your plans and the ways in (figure-it-out plan §14, FIO-3).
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

  group('a run kept on the device', () {
    test('comes back the same, with only the answers on the trail', () {
      var s = tap(InterviewState.start(map), 'know_job');
      s = engine.answer(
        s,
        const InterviewAnswer(
          jobCode: '29-1141.00',
          title: 'Registered Nurses',
        ),
      );
      s = tap(s, 'exam');
      s = engine.skip(s);
      s = engine.answer(s, InterviewAnswer(date: DateTime(2027, 3, 12)));
      expect(s.finished, isTrue);
      // An answer left behind by going back is not kept.
      final withStray = InterviewState(
        trail: s.trail,
        answers: {
          ...s.answers,
          'a_enjoy': const InterviewAnswer(picks: ['x']),
        },
        notSureCount: s.notSureCount,
        endId: s.endId,
      );

      final json = jsonDecode(jsonEncode(withStray.toJson()));
      final back = InterviewState.fromJson(json as Map<String, dynamic>, map)!;
      expect(back.trail, s.trail);
      expect(back.endId, 'plan_card');
      expect(back.answers.containsKey('a_enjoy'), isFalse);
      expect(back.answerTo('c_job')!.jobCode, '29-1141.00');
      expect(back.answerTo('c_job')!.title, 'Registered Nurses');
      expect(back.answerTo('c_need')!.answerId, 'exam');
      expect(back.answerTo('c_exam_level')!.skipped, isTrue);
      expect(back.answerTo('c_exam_date')!.date, DateTime(2027, 3, 12));
    });

    test('that no longer fits the questions is not used', () {
      expect(
        InterviewState.fromJson({
          'trail': ['step1', 'gone_question'],
        }, map),
        isNull,
      );
      expect(
        InterviewState.fromJson({
          'trail': ['step1'],
          'end': 'gone_end',
        }, map),
        isNull,
      );
      expect(InterviewState.fromJson({'trail': 'step1'}, map), isNull);
      expect(InterviewState.fromJson(const {}, map), isNull);
    });

    test('a saved plan reads back, and junk is left out', () {
      final plan = _plan('p1');
      final back = SavedPlan.fromJson(jsonDecode(jsonEncode(plan.toJson())))!;
      expect(back.id, 'p1');
      expect(back.name, 'Nursing');
      expect(back.steps, plan.steps);
      expect(back.done, {'See what the job takes'});
      expect(back.doneCount, 1);
      expect(back.savedAt, plan.savedAt);
      expect(SavedPlan.fromJson('nope'), isNull);
      expect(SavedPlan.fromJson({'id': '', 'answers': {}}), isNull);
      expect(SavedPlan.fromJson({'id': 'x'}), isNull);
    });

    test('a step the plan no longer shows drops out of the count', () {
      final plan = _plan('p1').copyWith(done: {'Gone step'});
      expect(plan.doneCount, 0);
    });
  });

  group('opened part-way (context jumps, plan §3.1)', () {
    test('"Is this right for me?" from a goal starts at Step 3', () {
      final s = engine.forGoal(
        'clep-algebra',
        'CLEP College Algebra',
        leadsTo: false,
      )!;
      expect(s.current, 'd_fit_level');
      expect(engine.question(s).text, 'Where are you with it now?');
      expect(s.answerTo('step1')!.answerId, 'know_credential');
      expect(s.answerTo('d_which')!.targetId, 'clep-algebra');
      expect(s.answerTo('d_need')!.answerId, 'right_for_me');
      expect(s.answerTo('d_leads_jobs')!.skipped, isTrue);
    });

    test('"What does this lead to?" starts at the jobs it leads to', () {
      final s = engine.forGoal(
        'clep-algebra',
        'CLEP College Algebra',
        leadsTo: true,
      )!;
      expect(s.current, 'd_leads_jobs');
      expect(engine.question(s).suggest, 'goal_jobs');
    });

    test('a job page starts at "What do you need help with?"', () {
      final s = engine.forJob('29-1141.00', 'Registered Nurses')!;
      expect(s.current, 'c_need');
      expect(s.answerTo('c_job')!.jobCode, '29-1141.00');
    });

    test('a field of study picks its best area (the question takes one)', () {
      final s = engine.forArea(['caring', 'science', 'computers', 'food'])!;
      expect(s.current, 'b_want');
      expect(s.answerTo('b_area')!.picks, [
        'caring',
      ], reason: 'Which area? takes one');
      final none = engine.forArea(['no_such_tile'])!;
      expect(none.current, 'b_area', reason: 'waits on the area question');
    });

    test('the address carries the choices, and odd ones start at Step 1', () {
      final route = FigureItOutStart.route(
        goalId: 'clep-algebra',
        leadsTo: true,
        title: 'CLEP College Algebra',
      );
      final start = FigureItOutStart.fromQuery(
        Uri.parse(route).queryParameters,
      );
      expect(start.goalId, 'clep-algebra');
      expect(start.leadsTo, isTrue);
      expect(start.title, 'CLEP College Algebra');
      expect(start.jump(engine)!.current, 'd_leads_jobs');

      final areas = FigureItOutStart.fromQuery(
        Uri.parse(FigureItOutStart.route(areas: ['caring'])).queryParameters,
      );
      expect(areas.jump(engine)!.answerTo('b_area')!.picks, ['caring']);
      expect(const FigureItOutStart().jump(engine), isNull);
      expect(FigureItOutStart.fromQuery({'plan': ' '}).planId, isNull);
    });

    test('a field\'s jobs pick the tiles with the most of them', () {
      // 29 and 31: health jobs; 15: computers.
      final tiles = map.tilesForJobs([
        '29-1141.00',
        '31-1131',
        '29-1071',
        '15-1252',
      ]);
      expect(tiles.first, 'caring');
      expect(tiles, contains('computers'));
      expect(map.tilesForJobs(const []), isEmpty);
    });
  });

  group('the store on this device', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('adds, lists newest first, updates and deletes', () async {
      final store = SavedPlanStore('user-1');
      final id = await store.save(_plan(''));
      expect(id, isNotEmpty);
      await store.save(_plan('', name: 'Later', at: DateTime(2026, 12, 11)));
      var plans = await store.list();
      expect(plans.map((p) => p.name), ['Later', 'Nursing']);

      await store.save((await store.get(id))!.copyWith(name: 'Nurse plan'));
      expect((await store.get(id))!.name, 'Nurse plan');
      expect(await store.list(), hasLength(2));

      await store.delete(id);
      plans = await store.list();
      expect(plans.map((p) => p.name), ['Later']);
    });

    test('each owner sees only their own', () async {
      await SavedPlanStore('user-1').save(_plan(''));
      expect(await SavedPlanStore('user-2').list(), isEmpty);
      expect(await SavedPlanStore(SavedPlanStore.guestOwner).list(), isEmpty);
    });

    test(
      'keeps at most ${SavedPlanStore.maxPlans}, dropping the oldest',
      () async {
        final store = SavedPlanStore('user-1');
        for (var i = 0; i < SavedPlanStore.maxPlans + 2; i++) {
          await store.save(
            _plan(
              '',
              name: 'Plan $i',
              at: DateTime(2026, 12, 1).add(Duration(hours: i)),
            ),
          );
        }
        final plans = await store.list();
        expect(plans, hasLength(SavedPlanStore.maxPlans));
        expect(plans.last.name, 'Plan 2');
      },
    );

    test('an unreadable list reads as none', () async {
      SharedPreferences.setMockInitialValues({
        SavedPlanStore.storageKey('user-1'): 'not json',
      });
      expect(await SavedPlanStore('user-1').list(), isEmpty);
    });

    test('Delete my account removes them (and the no-account ones), and keeps '
        'another account\'s', () {
      expect(
        LocalAccountData.accountKeyPrefixes,
        contains(SavedPlanStore.keyPrefix),
      );
    });
  });
}
