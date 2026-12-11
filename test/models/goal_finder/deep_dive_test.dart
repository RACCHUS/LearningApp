import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/deep_dive.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/pending_hand_off.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/goal_finder/pending_hand_off_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Deep dives, hand-off cards and the four ways back (figure-it-out plan §4,
/// FIO-4), read from the shipped question map.
void main() {
  final json =
      jsonDecode(
            File('content/figure_it_out/question_map.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final map = QuestionMap.fromJson(json);
  final dives = DeepDiveMap.fromJson(json);
  final engine = InterviewEngine(map);
  final resume = DigResume(engine, dives);

  MapAnswer pick(String question, String answer) =>
      map.questions[question]!.answers.firstWhere((a) => a.id == answer);

  /// "I have no idea yet", computers, "Earn more or get a job": at the
  /// directions.
  InterviewState atDirections() {
    var s = InterviewState.start(map);
    s = engine.pickOne(s, pick('step1', 'no_idea'));
    s = engine.answer(s, const InterviewAnswer(picks: ['computers']));
    s = engine.pickOne(s, pick('a_for', 'job'));
    expect(s.current, 'a_direction');
    return s;
  }

  List<String> ids(List<DeepDiveTopic> topics) => [
    for (final t in topics) t.id,
  ];

  group('the map', () {
    test('has the six areas, every deep dive and every card', () {
      expect([for (final a in dives.areaTiles) a.id], map.interestAreas);
      expect(ids(dives.topics), [
        'suits_me',
        'work_values',
        'job_real',
        'where_study',
        'licence',
        'afford',
        'child_likes',
        'my_level',
      ]);
      final profiler = dives.handOff('interest_profiler')!;
      expect(profiler.url.toString(), 'https://www.onetinterestprofiler.org/');
      expect(profiler.back, HandOffBack.areas);
      expect(profiler.steps, hasLength(lessThanOrEqualTo(3)));
      expect(profiler.about, contains("LearningApp doesn't run this site"));
      expect(profiler.checkBy.isAfter(profiler.checkedOn), isTrue);
      expect(dives.handOff('bls_k12')!.helper, isTrue);
      expect(dives.handOff('student_aid')!.back, HandOffBack.none);
    });

    test('a map without deep dives has none', () {
      final empty = DeepDiveMap.fromJson(const {});
      expect(empty.topics, isEmpty);
      expect(empty.topicsAt('a_direction', const DigContext()), isEmpty);
    });
  });

  group('what a "Not sure" can dig into', () {
    test('only what is there now: outside cards, pages that are on, our '
        'own checks once the app has them', () {
      expect(ids(dives.topicsAt('a_direction', const DigContext())), [
        'suits_me',
        'job_real',
      ]);
      expect(
        ids(
          dives.topicsAt(
            'a_direction',
            const DigContext(ours: {'interest_quiz', 'work_values'}),
          ),
        ),
        ['suits_me', 'work_values', 'job_real'],
      );
      final suits = dives.topics.firstWhere((t) => t.id == 'suits_me');
      expect(
        [for (final o in dives.optionsFor(suits, const DigContext())) o.id],
        ['interest_profiler'],
      );
      expect(
        [
          for (final o in dives.optionsFor(
            suits,
            const DigContext(ours: {'interest_quiz'}),
          ))
            o.id,
        ],
        ['interest_quiz', 'interest_profiler'],
        reason: 'ours first, next to the official one (plan §4.1)',
      );
      final where = dives.topics.firstWhere((t) => t.id == 'where_study');
      expect(
        [
          for (final o in dives.optionsFor(
            where,
            const DigContext(inAppOn: {'schools'}),
          ))
            o.id,
        ],
        ['schools', 'training_finder', 'apprenticeship_finder'],
      );
    });

    test('the job page and the short check need a job or goal picked', () {
      expect(ids(dives.topicsAt('c_need', const DigContext())), [
        'job_real',
        'where_study',
        'licence',
      ]);
      final licence = dives.topics.firstWhere((t) => t.id == 'licence');
      expect(
        [for (final o in dives.optionsFor(licence, const DigContext())) o.id],
        ['licence_finder'],
      );
      expect(
        [
          for (final o in dives.optionsFor(
            licence,
            const DigContext(jobCode: '29-1141.00'),
          ))
            o.id,
        ],
        ['job_page', 'licence_finder'],
      );
      expect(dives.topicsAt('e_trouble', const DigContext()), isEmpty);
      expect(
        ids(dives.topicsAt('e_trouble', const DigContext(targetId: 'g1'))),
        ['my_level'],
      );
      final level = dives.topics.firstWhere((t) => t.id == 'my_level');
      expect(
        level.options.first.labelFor('CLEP College Algebra'),
        'The short check for CLEP College Algebra (here)',
      );
    });

    test('a card marked broken is hidden', () {
      final raw = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
      (raw['hand_offs'] as Map)['interest_profiler']['broken'] = true;
      final broken = DeepDiveMap.fromJson(raw);
      expect(ids(broken.topicsAt('a_direction', const DigContext())), [
        'job_real',
      ]);
    });

    test('choosing for a child: only the helper\'s card, never a page or '
        'site for the learner', () {
      const child = DigContext(child: true, inAppOn: {'schools'});
      expect(ids(dives.topicsAt('g_child_enjoy', child)), ['child_likes']);
      expect(dives.topicsAt('a_direction', child), isEmpty);
      expect(dives.topicsAt('g_child_enjoy', const DigContext()), isEmpty);
    });
  });

  group('tapping the Interest Profiler\'s areas', () {
    test('become our tiles, first areas first, taking turns', () {
      expect(dives.tilesForAreas(map, ['Social'], 3), [
        'caring',
        'community',
        'teaching_kids',
      ]);
      expect(dives.tilesForAreas(map, ['Realistic', 'Social'], 3), [
        'build_fix',
        'caring',
        'food',
      ]);
      expect(dives.tilesForAreas(map, ['Conventional'], 3), [
        'computers',
        'money_business',
      ], reason: 'no tile has it first, so those with it second');
      expect(dives.tilesForAreas(map, ['Social'], 1), ['caring']);
    });
  });

  group('coming back puts the answer into the run', () {
    test('areas: the tiles answer changes and the unsure question is asked '
        'again', () {
      final s = resume.apply(
        atDirections(),
        'a_direction',
        const DigAreas(['Social']),
      );
      expect(s.current, 'a_direction');
      expect(s.answers['a_enjoy']!.picks, [
        'caring',
        'community',
        'teaching_kids',
      ]);
      expect(s.answerTo('a_for')!.answerId, 'job', reason: 'kept');
    });

    test('areas at the tiles question itself answer it', () {
      var s = InterviewState.start(map);
      s = engine.pickOne(s, pick('step1', 'know_area'));
      final next = resume.apply(
        s,
        'b_area',
        const DigAreas(['Investigative', 'Social']),
      );
      expect(next.current, 'b_want');
      expect(next.answerTo('b_area')!.picks, [
        'computers',
      ], reason: 'the first Investigative tile; max 1');
    });

    test('tiles a helper tapped', () {
      var s = InterviewState.start(map);
      s = engine.pickOne(s, pick('step1', 'for_someone'));
      s = engine.pickOne(s, pick('g_who', 'child'));
      s = engine.pickOne(s, pick('g_age', 'age_6_8'));
      final next = resume.apply(
        s,
        'g_child_enjoy',
        const DigTiles(['nature_animals', 'nope', 'art_music']),
      );
      expect(next.current, 'g_child_level');
      expect(next.answerTo('g_child_enjoy')!.picks, [
        'nature_animals',
        'art_music',
      ]);
    });

    test('a job: answers a job question, or starts at the job', () {
      var s = InterviewState.start(map);
      s = engine.pickOne(s, pick('step1', 'know_job'));
      final answered = resume.apply(
        s,
        'c_job',
        const DigJob('47-2111.00', 'Electricians'),
      );
      expect(answered.current, 'c_need');
      expect(answered.answerTo('c_job')!.jobCode, '47-2111.00');

      final directions = resume.apply(
        atDirections(),
        'a_direction',
        const DigJob('47-2111.00', 'Electricians'),
      );
      expect(directions.current, 'a_level');
      expect(directions.answerTo('a_direction')!.title, 'Electricians');

      final nurse = engine.forJob('29-1141.00', 'Registered Nurses')!;
      final moved = resume.apply(
        nurse,
        'c_need',
        const DigJob('47-2111.00', 'Electricians'),
      );
      expect(moved.current, 'c_need');
      expect(moved.answerTo('c_job')!.title, 'Electricians');
    });

    test('a goal: answers a goal question, or asks where they are with it', () {
      var s = InterviewState.start(map);
      s = engine.pickOne(s, pick('step1', 'know_credential'));
      final answered = resume.apply(
        s,
        'd_which',
        const DigGoal('g1', 'Nursing'),
      );
      expect(answered.current, 'd_need');
      final jumped = resume.apply(
        engine.forJob('29-1141.00', 'RN')!,
        'c_need',
        const DigGoal('g1', 'Nursing'),
      );
      expect(jumped.current, 'd_fit_level');
      expect(jumped.answerTo('d_which')!.targetId, 'g1');
    });

    test('nothing to bring back: carry on where they were', () {
      final s = atDirections();
      final same = resume.apply(s, 'a_direction', const DigNothing());
      expect(same.current, 'a_direction');
      expect(same.trail, s.trail);
    });

    test('from a finished run: back at the question, its "Not sure" '
        'undone', () {
      final ended = resume.bestOptions(atDirections(), 'a_direction');
      expect(ended.finished, isTrue);
      expect(ended.answerTo('a_direction')!.notSure, isTrue);
      expect(ended.notSureCount, 1);
      final back = resume.at(ended, 'a_direction');
      expect(back.finished, isFalse);
      expect(back.current, 'a_direction');
      expect(back.notSureCount, 0);
      expect(resume.at(ended, 'b_area'), same(ended), reason: 'not on it');
    });
  });

  group('the pending hand-off', () {
    final pending = PendingHandOff(
      handOffId: 'interest_profiler',
      questionId: 'a_direction',
      run: const {
        'trail': ['step1'],
      },
      wentAt: DateTime.utc(2026, 12, 10, 9),
      planId: 'p1',
    );

    test('round-trips, and rejects anything else', () {
      final back = PendingHandOff.fromJson(
        jsonDecode(jsonEncode(pending.toJson())),
      )!;
      expect(back.handOffId, 'interest_profiler');
      expect(back.questionId, 'a_direction');
      expect(back.planId, 'p1');
      expect(back.asked, isFalse);
      expect(back.wentAt.toUtc(), pending.wentAt);
      expect(PendingHandOff.fromJson('nope'), isNull);
      expect(PendingHandOff.fromJson({'hand_off': 'x'}), isNull);
    });

    test('kept per owner on this device, removed with the account', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final mine = PendingHandOffStore('u1', prefs: prefs);
      final guest = PendingHandOffStore('guest', prefs: prefs);
      await mine.write(pending);
      expect((await mine.read())!.handOffId, 'interest_profiler');
      expect(await guest.read(), isNull);
      await mine.clear();
      expect(await mine.read(), isNull);
      await prefs.setString(PendingHandOffStore.storageKey('u1'), '{bad');
      expect(await mine.read(), isNull);
      expect(
        LocalAccountData.accountKeyPrefixes,
        contains(PendingHandOffStore.keyPrefix),
      );
    });

    test('"What did you find?" is asked on one visit only', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = PendingHandOffStore('guest', prefs: prefs);
      await store.write(pending);
      ProviderContainer visit({bool on = true}) {
        final c = ProviderContainer(
          overrides: [
            goalFinderEnabledProvider.overrideWithValue(on),
            pendingHandOffStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(c.dispose);
        return c;
      }

      expect(
        await visit(on: false).read(pendingHandOffProvider.future),
        isNull,
      );
      expect(
        (await visit().read(pendingHandOffProvider.future))!.asked,
        isFalse,
      );
      expect(
        (await visit().read(pendingHandOffProvider.future))!.asked,
        isTrue,
      );
    });
  });
}
