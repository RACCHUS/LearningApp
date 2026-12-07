import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/daily_plan.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/services/next_action_engine.dart';
import 'package:learning_pwa/services/return_catch_up_policy.dart';

/// The engine is pure, so every precedence case is covered here without Hive,
/// Supabase, or a widget tree. Ship-gate items from §12 are marked SHIP GATE.
void main() {
  const engine = NextActionEngine();
  final now = DateTime(2026, 1, 1);

  LearningContext ctx({
    String id = 'c1',
    ContextRootType rootType = ContextRootType.course,
    String rootId = 'course-1',
    bool archived = false,
    int sortOrder = -1,
    DateTime? lastActive,
  }) {
    return LearningContext(
      id: id,
      userId: 'u1',
      label: 'Test context',
      rootType: rootType,
      rootId: rootId,
      isArchived: archived,
      sortOrder: sortOrder,
      lastActiveAt: lastActive ?? now,
    );
  }

  const lesson = LessonActivity(
    lessonId: 'l1',
    title: 'Provider Basics',
    courseId: 'course-1',
  );

  group('precedence', () {
    test('case 1 — no contexts yields ChooseSomething', () {
      final action = engine.resolve(contexts: const [], active: null);
      expect(action, isA<ChooseSomething>());
    });

    test('case 1 — archived-only contexts still yield ChooseSomething', () {
      final action = engine.resolve(
        contexts: [ctx(archived: true)],
        active: ContextSnapshot(context: ctx(archived: true)),
      );
      expect(action, isA<ChooseSomething>());
    });

    test('case 1 — empty catalog is carried through to the zero state', () {
      final action = engine.resolve(contexts: const [], catalogEmpty: true);
      expect((action as ChooseSomething).catalogEmpty, isTrue);
    });

    test('case 2 — partially completed activity outranks everything', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          resume: ResumePointer(
            contextId: 'c1',
            kind: ResumableKind.lesson,
            activityId: 'l1',
            itemIndex: 3,
            updatedAt: now,
          ),
          resumeActivity: lesson,
          resumeItemCount: 10,
          nextActivity: lesson,
          dueConceptIds: const ['a', 'b'],
          strugglingConceptIds: const ['x', 'y', 'z'],
        ),
      );
      expect(action, isA<ResumeActivity>());
      expect((action as ResumeActivity).itemIndex, 3);
    });

    test('case 2 — a finished activity does not count as resumable', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          resume: ResumePointer(
            contextId: 'c1',
            kind: ResumableKind.lesson,
            activityId: 'l1',
            itemIndex: 10,
            updatedAt: now,
          ),
          resumeActivity: lesson,
          resumeItemCount: 10,
          nextActivity: lesson,
        ),
      );
      expect(action, isA<StartActivity>());
    });

    test(
      'case 2 — an unresolvable resume target falls through, not breaks',
      () {
        final action = engine.resolve(
          contexts: [ctx()],
          active: ContextSnapshot(
            context: ctx(),
            resume: ResumePointer(
              contextId: 'c1',
              kind: ResumableKind.lesson,
              activityId: 'deleted-lesson',
              itemIndex: 2,
              updatedAt: now,
            ),
            resumeItemCount: 10,
            nextActivity: lesson,
          ),
        );
        expect(action, isA<StartActivity>());
      },
    );

    test('case 3 — remediation fires at the threshold', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          strugglingConceptIds: const ['x', 'y', 'z'],
        ),
      );
      expect(action, isA<ReinforceConcepts>());
    });

    test('case 3 — below the threshold new material still wins', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          strugglingConceptIds: const ['x', 'y'],
        ),
      );
      expect(action, isA<StartActivity>());
    });

    test('case 4 — next activity becomes the primary action', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(context: ctx(), nextActivity: lesson),
      );
      expect(action, isA<StartActivity>());
      expect((action as StartActivity).activity, lesson);
    });

    test('case 4 — StartActivity stays silent (trivial rationale)', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(context: ctx(), nextActivity: lesson),
      );
      expect(action.rationale, isNull);
    });

    test('case 5 — exhausted context with reviews yields ReviewOnly', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          dueConceptIds: const ['a', 'b', 'c'],
        ),
      );
      expect(action, isA<ReviewOnly>());
      expect((action as ReviewOnly).activity.count, 3);
    });

    test(
      'case 6 — exhausted context with nothing due yields ContextComplete',
      () {
        final action = engine.resolve(
          contexts: [ctx()],
          active: ContextSnapshot(context: ctx()),
        );
        expect(action, isA<ContextComplete>());
      },
    );
  });

  group('target exhaustion', () {
    test(
      'empty target does not claim learning was completed or ask every learner to edit it',
      () {
        final target = ctx(rootType: ContextRootType.target);
        final action =
            engine.resolve(
                  contexts: [target],
                  active: ContextSnapshot(
                    context: target,
                    totalActivityCount: 0,
                  ),
                )
                as ContextComplete;

        expect(action.rationale, 'No lessons are available for this goal yet.');
      },
    );

    test('target with completed activities reports completion', () {
      final target = ctx(rootType: ContextRootType.target);
      final action =
          engine.resolve(
                contexts: [target],
                active: ContextSnapshot(context: target, totalActivityCount: 2),
              )
              as ContextComplete;

      expect(action.rationale, "You've completed the learning material here.");
    });
  });

  group('A1 — reviews never supersede forward progress (when prioritiseNew is selected)', () {
    test('SHIP GATE: review is not primary while a lesson remains under prioritiseNew', () {
      for (final dueCount in [1, 20, 300]) {
        final action = engine.resolve(
          contexts: [ctx()],
          active: ContextSnapshot(
            context: ctx(),
            nextActivity: lesson,
            dueConceptIds: List.generate(dueCount, (i) => 'c$i'),
          ),
          reviewEmphasis: ReviewEmphasis.prioritiseNew,
        );
        expect(
          action,
          isA<StartActivity>(),
          reason: 'dueCount=$dueCount must not promote review under prioritiseNew',
        );
      }
    });

    test('under balanced policy, light backlog (< 5) does not supersede forward progress', () {
      for (final dueCount in [1, 2, 4]) {
        final action = engine.resolve(
          contexts: [ctx()],
          active: ContextSnapshot(
            context: ctx(),
            nextActivity: lesson,
            dueConceptIds: List.generate(dueCount, (i) => 'c$i'),
          ),
          reviewEmphasis: ReviewEmphasis.balanced,
        );
        expect(
          action,
          isA<StartActivity>(),
          reason: 'dueCount=$dueCount must not supersede forward progress under balanced',
        );
      }
    });

    test('SHIP GATE: review is not primary while an activity is resumable', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          resume: ResumePointer(
            contextId: 'c1',
            kind: ResumableKind.lesson,
            activityId: 'l1',
            itemIndex: 1,
            updatedAt: now,
          ),
          resumeActivity: lesson,
          resumeItemCount: 5,
          dueConceptIds: List.generate(500, (i) => 'c$i'),
        ),
        reviewEmphasis: ReviewEmphasis.prioritiseReviews,
      );
      expect(action, isA<ResumeActivity>());
    });

    test('under prioritiseNew no backlog size changes the outcome', () {
      NextAction at(int due) => engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          dueConceptIds: List.generate(due, (i) => 'c$i'),
        ),
        reviewEmphasis: ReviewEmphasis.prioritiseNew,
      );
      expect(at(0).runtimeType, at(1000).runtimeType);
    });
  });

  group('C1 — no state is reachable-but-terminal', () {
    test('SHIP GATE: ReviewOnly always carries a forward offer', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(context: ctx(), dueConceptIds: const ['a']),
      );
      expect((action as ReviewOnly).offer.label, isNotEmpty);
    });

    test('a completed course with perpetual reviews still offers a way on', () {
      // Reviews regenerate forever, so this is the steady state — not an edge.
      for (final due in [1, 50, 5000]) {
        final action = engine.resolve(
          contexts: [ctx()],
          active: ContextSnapshot(
            context: ctx(),
            dueConceptIds: List.generate(due, (i) => 'c$i'),
            forwardOffer: const ForwardOffer(label: 'Next: Advanced Dart'),
          ),
        );
        expect(action, isA<ReviewOnly>());
        expect((action as ReviewOnly).offer.label, 'Next: Advanced Dart');
      }
    });

    test('ContextComplete always carries a forward offer', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(context: ctx()),
      );
      expect((action as ContextComplete).offer.label, isNotEmpty);
    });
  });

  group('B2 — content neutrality across every rootType', () {
    for (final rootType in ContextRootType.values) {
      test('$rootType resolves a primary action with material available', () {
        final activity = rootType == ContextRootType.studySet
            ? const StudySetActivity(
                studySetId: 's1',
                title: 'Spanish Verbs',
                itemCount: 40,
              )
            : lesson;
        final action = engine.resolve(
          contexts: [ctx(rootType: rootType)],
          active: ContextSnapshot(
            context: ctx(rootType: rootType),
            nextActivity: activity,
          ),
        );
        expect(action, isA<StartActivity>());
      });

      test('$rootType never yields a null-ish action when exhausted', () {
        final action = engine.resolve(
          contexts: [ctx(rootType: rootType)],
          active: ContextSnapshot(context: ctx(rootType: rootType)),
        );
        expect(action, isA<ContextComplete>());
      });
    }

    test('SHIP GATE: a bare study set produces a valid primary action', () {
      const activity = StudySetActivity(
        studySetId: 's1',
        title: 'Spanish Verbs',
        itemCount: 40,
      );
      final context = ctx(rootType: ContextRootType.studySet, rootId: 's1');
      final action = engine.resolve(
        contexts: [context],
        active: ContextSnapshot(context: context, nextActivity: activity),
      );
      expect(action, isA<StartActivity>());
      expect((action as StartActivity).activity, isA<StudySetActivity>());
    });

    test('SHIP GATE: a bare lesson context needs no synthetic parent', () {
      const activity = LessonActivity(lessonId: 'l9', title: 'Big-O Notation');
      final context = ctx(rootType: ContextRootType.lesson, rootId: 'l9');
      final action = engine.resolve(
        contexts: [context],
        active: ContextSnapshot(context: context, nextActivity: activity),
      );
      expect(action, isA<StartActivity>());
      expect((activity).courseId, isNull);
    });
  });

  group('B4 — switcher ordering', () {
    test('SHIP GATE: pinned ascending, then lastActiveAt descending', () {
      final contexts = [
        ctx(id: 'recent', lastActive: DateTime(2026, 1, 5)),
        ctx(id: 'pin-b', sortOrder: 1, lastActive: DateTime(2020, 1, 1)),
        ctx(id: 'old', lastActive: DateTime(2025, 1, 1)),
        ctx(id: 'pin-a', sortOrder: 0, lastActive: DateTime(2019, 1, 1)),
      ];
      final ordered = engine.orderForSwitcher(contexts);
      expect(ordered.map((c) => c.id).toList(), [
        'pin-a',
        'pin-b',
        'recent',
        'old',
      ]);
    });

    test('archived contexts never appear', () {
      final ordered = engine.orderForSwitcher([
        ctx(id: 'live'),
        ctx(id: 'gone', archived: true),
      ]);
      expect(ordered.map((c) => c.id), ['live']);
    });
  });

  group('secondary review prompt', () {
    test('hidden when nothing is due', () {
      final action = StartActivity(activity: lesson);
      expect(engine.showSecondaryReviewPrompt(action, 0), isFalse);
    });

    test('shown alongside forward progress', () {
      final action = StartActivity(activity: lesson);
      expect(engine.showSecondaryReviewPrompt(action, 6), isTrue);
    });

    test('suppressed when review is already primary', () {
      const action = ReviewOnly(
        activity: ReviewActivity(conceptIds: ['a']),
        offer: ForwardOffer.browse,
      );
      expect(engine.showSecondaryReviewPrompt(action, 1), isFalse);
    });
  });

  group('personal overlay completion separation', () {
    test('10 completed official + 3 unfinished personal means official requirements are complete', () {
      final snapshot = ContextSnapshot(
        context: ctx(),
        officialRequiredCount: 10,
        completedOfficialRequiredCount: 10,
        totalActivityCount: 13,
      );
      expect(snapshot.officialRequirementsComplete, isTrue);
    });

    test('0 official requirements with personal lessons does not count as complete', () {
      final snapshot = ContextSnapshot(
        context: ctx(),
        officialRequiredCount: 0,
        completedOfficialRequiredCount: 0,
        totalActivityCount: 3,
      );
      expect(snapshot.officialRequirementsComplete, isFalse);
    });

    test('case 2 — explicit partial resume of a personal lesson outranks next official activity', () {
      const personalLesson = LessonActivity(
        lessonId: 'personal-1',
        title: 'My Notes',
      );
      const officialLesson = LessonActivity(
        lessonId: 'official-1',
        title: 'Official Topic 1',
      );

      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          resume: ResumePointer(
            contextId: 'c1',
            kind: ResumableKind.lesson,
            activityId: 'personal-1',
            itemIndex: 2,
            updatedAt: now,
          ),
          resumeActivity: personalLesson,
          resumeItemCount: 5,
          nextActivity: officialLesson,
          officialRequiredCount: 10,
          completedOfficialRequiredCount: 0,
        ),
      );

      expect(action, isA<ResumeActivity>());
      final resume = action as ResumeActivity;
      expect((resume.activity as LessonActivity).lessonId, 'personal-1');
      expect(resume.itemIndex, 2);
    });
  });

  group('review emphasis and daily plan policy', () {
    test('prioritiseReviews elevates due reviews over forward progress', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          dueConceptIds: const ['c1', 'c2'],
        ),
        reviewEmphasis: ReviewEmphasis.prioritiseReviews,
      );

      expect(action, isA<PrioritizedReview>());
      final prioritized = action as PrioritizedReview;
      expect(prioritized.activity.count, 2);
      expect(prioritized.forwardActivity, equals(lesson));
      expect(prioritized.rationale, contains('Reviews prioritized'));
    });

    test('prioritiseNew keeps forward progress as primary even when reviews are due', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          dueConceptIds: const ['c1', 'c2', 'c3', 'c4', 'c5', 'c6'],
        ),
        reviewEmphasis: ReviewEmphasis.prioritiseNew,
      );

      expect(action, isA<StartActivity>());
      expect((action as StartActivity).activity, equals(lesson));
    });

    test('balanced keeps forward progress for light due backlogs below threshold', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          dueConceptIds: const ['c1', 'c2', 'c3'], // 3 concepts < 5 threshold
        ),
        reviewEmphasis: ReviewEmphasis.balanced,
      );

      expect(action, isA<StartActivity>());
    });

    test('balanced elevates reviews when backlog reaches threshold', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          dueConceptIds: const ['c1', 'c2', 'c3', 'c4', 'c5'], // 5 concepts == threshold
        ),
        reviewEmphasis: ReviewEmphasis.balanced,
      );

      expect(action, isA<PrioritizedReview>());
      final prioritized = action as PrioritizedReview;
      expect(prioritized.activity.count, 5);
      expect(prioritized.forwardActivity, equals(lesson));
      expect(prioritized.rationale, contains('backlog'));
    });

    test('balanced elevates reviews when daily plan marks review as urgent', () {
      const plan = DailyPlan(
        targetDailyMinutes: 20,
        reviewMinutesBudget: 15,
        newMinutesBudget: 5,
        dueItemsCount: 3,
        recommendedReviewCount: 3,
        recommendedNewCount: 0,
        newItemsCap: 0,
        reviewEmphasis: ReviewEmphasis.balanced,
        rationale: 'Exam consolidation',
        isReviewUrgent: true,
        daysUntilExam: 4,
      );

      final action = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          dueConceptIds: const ['c1', 'c2'],
        ),
        reviewEmphasis: ReviewEmphasis.balanced,
        dailyPlan: plan,
      );

      expect(action, isA<PrioritizedReview>());
      final prioritized = action as PrioritizedReview;
      expect(prioritized.rationale, contains('Exam in 4 days'));
    });

    test('showSecondaryReviewPrompt is suppressed when PrioritizedReview is active', () {
      final action = PrioritizedReview(
        activity: const ReviewActivity(conceptIds: ['c1', 'c2']),
        forwardActivity: lesson,
      );
      expect(engine.showSecondaryReviewPrompt(action, 2), isFalse);
    });
  });

  group('suggestions from People (owner decision 2)', () {
    AssignedItem item({
      String id = 's1',
      String kind = 'course',
      String itemId = 'course-2',
      bool leads = false,
      bool done = false,
      DateTime? dueOn,
      DateTime? createdAt,
    }) =>
        AssignedItem(
          id: id,
          kind: kind,
          itemId: itemId,
          title: 'Fractions',
          fromName: 'Mum',
          leads: leads,
          done: done,
          dueOn: dueOn,
          createdAt: createdAt ?? now,
        );

    ContextSnapshot studying({bool halfDone = false, List<String> struggling = const []}) =>
        ContextSnapshot(
          context: ctx(),
          nextActivity: lesson,
          resume: halfDone
              ? ResumePointer(
                  contextId: 'c1',
                  kind: ResumableKind.lesson,
                  activityId: 'l1',
                  itemIndex: 2,
                  updatedAt: now,
                )
              : null,
          resumeActivity: halfDone ? lesson : null,
          resumeItemCount: 10,
          strugglingConceptIds: struggling,
        );

    test("an adult's suggestion never replaces the primary action", () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: studying(),
        assignments: [item()],
      );
      expect(action, isA<StartActivity>());
      expect(engine.suggestionLine(action, [item()], activeContext: ctx())?.id, 's1');
    });

    test("a parent's suggestion leads for their teen, after a half-done activity", () {
      final lead = item(leads: true);
      final resumed = engine.resolve(
        contexts: [ctx()],
        active: studying(halfDone: true),
        assignments: [lead],
      );
      expect(resumed, isA<ResumeActivity>());

      final action = engine.resolve(
        contexts: [ctx()],
        active: studying(struggling: const ['a', 'b', 'c']),
        assignments: [lead],
      );
      expect(action, isA<AssignedActivity>());
      expect(action.rationale, 'From Mum.');
      expect((action as AssignedActivity).item.route, '/course/course-2/outline');
      // The primary suggestion is not repeated as the quiet line.
      expect(engine.suggestionLine(action, [lead], activeContext: ctx()), isNull);
    });

    test('a leading suggestion the teen is already studying lets the context continue', () {
      final lead = item(leads: true, itemId: 'course-1');
      final action = engine.resolve(
        contexts: [ctx()],
        active: studying(),
        assignments: [lead],
      );
      expect(action, isA<StartActivity>());
      expect(engine.suggestionLine(action, [lead], activeContext: ctx()), isNull);
    });

    test("a parent's suggestion gives a teen with nothing started somewhere to go", () {
      final action = engine.resolve(contexts: const [], assignments: [item(leads: true)]);
      expect(action, isA<AssignedActivity>());
      expect(engine.resolve(contexts: const [], assignments: [item()]),
          isA<ChooseSomething>());
    });

    test('done suggestions are ignored', () {
      final action = engine.resolve(
        contexts: [ctx()],
        active: studying(),
        assignments: [item(leads: true, done: true)],
      );
      expect(action, isA<StartActivity>());
      expect(engine.suggestionLine(action, [item(done: true)]), isNull);
    });

    test('the nearest date comes first, then the oldest', () {
      final undated = item(id: 'old', createdAt: DateTime(2025, 1, 1));
      final later = item(id: 'later', dueOn: DateTime(2026, 3, 1));
      final sooner = item(id: 'sooner', dueOn: DateTime(2026, 2, 1));
      expect(NextActionEngine.firstAssignment([undated, later, sooner])?.id, 'sooner');
      expect(NextActionEngine.firstAssignment([undated, item(id: 'new')])?.id, 'old');
    });

    test('goals, courses and lessons open their own pages', () {
      expect(item(kind: 'target', itemId: 't').route, '/target/t');
      expect(item(kind: 'lesson', itemId: 'l').route, '/lesson/l');
    });
  });

  group('§5.2.2 catch-up after a break', () {
    final due = [for (var i = 0; i < 30; i++) 'c$i'];
    final byNeed = due.reversed.toList();
    final plan = ReturnCatchUpPolicy.plan(byNeed)!;
    ContextSnapshot snap({LearningActivity? next = lesson}) => ContextSnapshot(
          context: ctx(),
          nextActivity: next,
          dueConceptIds: due,
          dueConceptIdsByNeed: byNeed,
        );

    test('without a plan the engine is unchanged', () {
      final a = engine.resolve(contexts: [ctx()], active: snap());
      expect(a, isA<PrioritizedReview>());
      expect((a as PrioritizedReview).activity.conceptIds, due);
      expect(a.rationale, 'Review backlog needs attention.');
    });

    test('a review card offers only the short batch, with a welcome back', () {
      final a = engine.resolve(contexts: [ctx()], active: snap(), catchUp: plan);
      expect(a, isA<PrioritizedReview>());
      final r = a as PrioritizedReview;
      expect(r.activity.conceptIds, byNeed.take(10).toList());
      expect(r.forwardActivity, lesson, reason: 'the way forward stays');
      expect(r.rationale, kCatchUpRationale);
    });

    test('a finished context offers the short batch and keeps its way on', () {
      final a = engine.resolve(
        contexts: [ctx()],
        active: snap(next: null),
        catchUp: plan,
      );
      expect(a, isA<ReviewOnly>());
      expect((a as ReviewOnly).activity.count, 10);
      expect(a.offer, isNotNull);
      expect(a.rationale, kCatchUpRationale);
    });

    test('missed concepts after a break come one short batch at a time', () {
      final missed = ContextSnapshot(
        context: ctx(),
        nextActivity: lesson,
        dueConceptIds: due,
        dueConceptIdsByNeed: byNeed,
        strugglingConceptIds: due,
      );
      final before = engine.resolve(contexts: [ctx()], active: missed);
      expect((before as ReinforceConcepts).activity.count, 30,
          reason: 'without a plan the engine is unchanged');
      final after =
          engine.resolve(contexts: [ctx()], active: missed, catchUp: plan);
      expect(after, isA<ReinforceConcepts>());
      expect((after as ReinforceConcepts).activity.conceptIds,
          due.take(10).toList());
      expect(after.rationale, 'You missed these last time.');
    });

    test("the learner's forward choice still leads when they prefer new "
        'material', () {
      final a = engine.resolve(
        contexts: [ctx()],
        active: snap(),
        reviewEmphasis: ReviewEmphasis.prioritiseNew,
        catchUp: plan,
      );
      expect(a, isA<StartActivity>());
    });

    test('a half-done activity still comes first', () {
      final a = engine.resolve(
        contexts: [ctx()],
        active: ContextSnapshot(
          context: ctx(),
          resume: ResumePointer(
            contextId: 'c1',
            kind: ResumableKind.lesson,
            activityId: 'l1',
            itemIndex: 2,
            updatedAt: now,
          ),
          resumeActivity: lesson,
          resumeItemCount: 5,
          dueConceptIds: due,
        ),
        catchUp: plan,
      );
      expect(a, isA<ResumeActivity>());
    });
  });
}
