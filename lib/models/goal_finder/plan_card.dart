import 'package:learning_pwa/models/companion/best_free_ways.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/goal_finder/topic_directory.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';

/// One step of a plan. Every route is inside the app; outside sites are only
/// reached from the pages it opens, never from a child's plan.
class PlanStep {
  const PlanStep({required this.label, this.detail, this.route});

  final String label;
  final String? detail;

  /// Null for a note with nothing to open ("Your date: ...").
  final String? route;
}

/// The plan card (figure-it-out plan §3.7) and its endings (§5.1, §5.2).
class PlanCard {
  const PlanCard({
    required this.aim,
    this.aimDetail,
    this.why,
    this.startingPoint,
    required this.steps,
    required this.noLessons,
  });

  /// What you're aiming for, in plain words.
  final String aim;
  final String? aimDetail;

  /// Why this fits, from the learner's own answers only.
  final String? why;

  /// Where you're starting (Step 3).
  final String? startingPoint;

  /// Two to five steps; the first is **Start here**.
  final List<PlanStep> steps;

  /// Nothing to study here yet: the "nothing good and free yet" ending.
  final bool noLessons;
}

/// The topic directory page for an entry (FIO-10).
String topicRoute(String id) =>
    '/figure-it-out/topic/${Uri.encodeComponent(id)}';

/// O*NET Job Zone in plain words (plan §3.4 B).
String jobZoneInWords(int zone) => switch (zone) {
  1 => 'a few months or less',
  2 => 'a few months to a year',
  3 => '1 to 2 years',
  4 => 'about 4 years',
  _ => 'more than 4 years',
};

/// The facts a plan is made from. The screen looks them up (the job lists
/// on the device, the public catalog); building the plan is plain Dart.
class PlanFacts {
  const PlanFacts({
    this.job,
    this.jobEntry,
    this.goal,
    this.goalHasContent = false,
    this.areaGoals = const [],
    this.searchWords,
    this.schoolsOn = false,
    this.trainingOn = false,
    this.bestFreeWay,
    this.topic,
  });

  final OnetJob? job;
  final JobFinderEntry? jobEntry;

  /// The goal the learner picked, if any.
  final LearningTarget? goal;
  final bool goalHasContent;

  /// Goals with something to study in the picked areas.
  final List<LearningTarget> areaGoals;

  /// What the learner searched for, for "Search Library" on the no-lessons
  /// ending. Kept on the device only.
  final String? searchWords;
  final bool schoolsOn;
  final bool trainingOn;

  /// The top of "Best free ways to learn this" for the goal the plan starts
  /// with (FIO-9; null while that switch is off or nothing free is known).
  /// When it is an outside course, **Start here** is that course.
  final FreeWay? bestFreeWay;

  /// The topic directory entry the learner picked (FIO-10). Its goal of
  /// ours, if any, comes in [goal].
  final DirectoryEntry? topic;
}

class PlanBuilder {
  const PlanBuilder(this.engine);

  final InterviewEngine engine;

  QuestionMap get map => engine.map;

  /// The job or goal picked on the trail (the last one wins).
  ({String? jobCode, String? targetId, String? title}) picked(
    InterviewState s,
  ) {
    String? jobCode, targetId, title;
    for (final e in s.onTrail) {
      if (e.value.jobCode != null) {
        jobCode = e.value.jobCode;
        targetId = null;
        title = e.value.title;
      } else if (e.value.targetId != null) {
        targetId = e.value.targetId;
        jobCode = null;
        title = e.value.title;
      }
    }
    return (jobCode: jobCode, targetId: targetId, title: title);
  }

  /// The topic directory entry picked on the trail (FIO-10), when it is the
  /// last thing picked.
  String? pickedTopic(InterviewState s) {
    String? topicId;
    for (final e in s.onTrail) {
      if (e.value.topicId != null) {
        topicId = e.value.topicId;
      } else if (e.value.jobCode != null || e.value.targetId != null) {
        topicId = null;
      }
    }
    return topicId;
  }

  /// What it's for and what they need: the answers to the questions the
  /// map marks as purpose questions, in order.
  List<MapAnswer> purposes(InterviewState s) => [
    for (final e in s.onTrail)
      if (map.questions[e.key]!.purpose)
        if (engine.pickedAnswer(s, e.key) case final a?) a,
  ];

  PlanCard build(InterviewState s, PlanFacts facts) {
    final child = engine.forChild(s);
    final level = engine.templateAnswer(s, 'level')?.answerId;
    final have = engine.templateAnswer(s, 'have')?.picks ?? const <String>[];
    final state = engine.templateAnswer(s, 'state')?.state;
    final date = engine.templateAnswer(s, 'date')?.date;
    final purposeIds = {for (final p in purposes(s)) p.id};
    final tiles = engine.tiles(s);

    final steps = <PlanStep>[];
    String aim;
    String? aimDetail;
    var noLessons = false;

    final goal = facts.goal;
    final job = facts.job;
    final topic = facts.topic;
    if (topic != null) {
      aim = topic.name;
      aimDetail = topic.kindLabel;
      if (goal != null && facts.goalHasContent) {
        steps.add(_goalStep(goal, level, facts.bestFreeWay));
        steps.addAll(_selfCheck(goal, level));
      } else if (topic.route != null) {
        steps.add(
          PlanStep(
            label: 'Practise in LearningApp: ${topic.routeTitle}',
            route: topic.route,
          ),
        );
      }
      // Outside links live on the topic page, never on a child's plan.
      if (!child && topic.freeWays.isNotEmpty) {
        final first = topic.freeWays.first;
        steps.add(
          steps.isEmpty
              ? PlanStep(
                  label:
                      'Start with ${first.title} from ${first.source.publisher}',
                  detail:
                      "It's first on the ${topic.name} page, with the "
                      'other free ways.',
                  route: topicRoute(topic.id),
                )
              : PlanStep(
                  label: 'Other free ways to learn it',
                  route: topicRoute(topic.id),
                ),
        );
      }
      noLessons = steps.isEmpty;
    } else if (goal != null) {
      aim = goal.title;
      aimDetail = goal.targetType.displayName;
      if (facts.goalHasContent || facts.bestFreeWay != null) {
        steps.add(_goalStep(goal, level, facts.bestFreeWay));
        if (facts.goalHasContent) steps.addAll(_selfCheck(goal, level));
      } else {
        noLessons = true;
      }
    } else if (job != null && !child) {
      aim = job.title;
      final zone = facts.jobEntry?.zone;
      aimDetail = [
        if (job.tasks.isNotEmpty) "What you'd do: ${job.tasks.first}",
        if (zone != null) 'Usually takes ${jobZoneInWords(zone)} to get into.',
      ].join('\n');
      steps.add(
        PlanStep(
          label: 'See what the job takes',
          detail:
              'Its page shows the work, programs that teach it, and '
              'licences or certifications it may need.',
          route: '/taxonomy/occupation/${job.code}',
        ),
      );
    } else if (tiles.isNotEmpty) {
      aim = _join([for (final t in tiles) t.label]);
      aimDetail = child
          ? 'Something to explore together'
          : 'An area to explore';
      if (facts.areaGoals.isNotEmpty) {
        steps.add(_goalStep(facts.areaGoals.first, level, facts.bestFreeWay));
        steps.addAll(_selfCheck(facts.areaGoals.first, level));
        for (final g in facts.areaGoals.skip(1).take(2)) {
          steps.add(
            PlanStep(label: 'Or: ${g.title}', route: '/target/${g.id}'),
          );
        }
      } else {
        noLessons = true;
      }
    } else {
      final words = facts.searchWords;
      aim = words == null || words.isEmpty ? 'Something to start with' : words;
      noLessons = facts.areaGoals.isEmpty;
      if (!noLessons) {
        steps.add(_goalStep(facts.areaGoals.first, level, facts.bestFreeWay));
      }
    }

    if (!noLessons && !child) {
      final wantsTraining = purposeIds.intersection(const {
        'training',
        'licence',
        'where',
        'credential',
        'degree',
      }).isNotEmpty;
      final training = facts.trainingOn
          ? PlanStep(
              label: 'Training and apprenticeships',
              detail: 'Earn while you learn, where it fits.',
              route: '/training-apprenticeships',
            )
          : null;
      final schools = facts.schoolsOn
          ? PlanStep(
              label: 'Schools and programs',
              detail: state == null
                  ? 'Cost, length and how people do afterwards.'
                  : 'In ${_stateName(state)} and nearby. Cost, length and how '
                        'people do afterwards.',
              route: '/schools-programs',
            )
          : null;
      if (wantsTraining) {
        // Work experience points to apprenticeships ahead of degrees (§3.5).
        final ordered = have.contains('experience')
            ? [training, schools]
            : [schools, training];
        steps.addAll(ordered.whereType<PlanStep>());
      }
      if (have.contains('some_college') || purposeIds.contains('credit')) {
        steps.add(
          const PlanStep(
            label: 'You may get credit for what you know',
            detail: 'Exams like CLEP turn what you know into college credit.',
            route: '/library?type=exam',
          ),
        );
      }
      if (job != null && goal == null) {
        steps.add(
          PlanStep(
            label: purposeIds.contains('exam')
                ? 'Find the exam to study for'
                : 'Look for lessons on it here',
            route: '/library?search=${Uri.encodeQueryComponent(job.title)}',
          ),
        );
      }
    }
    if (date != null && !noLessons) {
      steps.add(PlanStep(label: 'Your date: ${_date(date)}'));
    }

    if (noLessons) {
      // Ending 5.2: say it plainly, then what's close and how to make it.
      final words =
          facts.topic?.name ??
          facts.searchWords ??
          facts.goal?.title ??
          (child ? null : facts.job?.title);
      steps.clear();
      if (topic != null && !child) {
        // The topic page still names its official credential and offers
        // "Ask us to add this" (plan §7).
        steps.add(
          PlanStep(label: 'About ${topic.name}', route: topicRoute(topic.id)),
        );
      }
      steps.add(
        PlanStep(
          label: 'Look for something close in Library',
          route: words == null || words.isEmpty
              ? '/library'
              : '/library?search=${Uri.encodeQueryComponent(words)}',
        ),
      );
      if (!child) {
        steps.add(
          const PlanStep(
            label: 'Make your own',
            detail: 'Write the lesson you need, for yourself or to share.',
            route: '/create-lesson',
          ),
        );
      }
    }

    return PlanCard(
      aim: aim,
      aimDetail: aimDetail,
      why: _why(tiles, purposes(s)),
      startingPoint: _level(level),
      steps: steps.take(5).toList(),
      noLessons: noLessons,
    );
  }

  PlanStep _goalStep(LearningTarget goal, String? level, [FreeWay? best]) {
    // Start here is the top of the goal's best free ways (§6.3): an outside
    // course when it scores better than ours. Its link is on the goal page.
    if (best != null && !best.ours && level != 'done_it') {
      final why = best.reasons.take(3).join(' · ');
      return PlanStep(
        label: 'Start with ${best.title} from ${best.publisher}',
        detail:
            "${why[0].toUpperCase()}${why.substring(1)}. It's first on the "
            '${goal.title} page, with the other free ways.',
        route: '/target/${goal.id}',
      );
    }
    final route = level == 'done_it' ? '/review' : '/target/${goal.id}';
    final label = switch (level) {
      'brand_new' => 'Start ${goal.title} from the beginning',
      'know_little' => 'Take the short check for ${goal.title}, if it has one',
      'done_some' =>
        'Take the short check for ${goal.title} first, then the gaps',
      'close' =>
        "See what's left in ${goal.title} and practise the weak topics",
      'done_it' => 'Refresh what you know with review',
      _ => 'Open ${goal.title}',
    };
    return PlanStep(label: label, route: route);
  }

  /// "Can you do this?" from the goal's outline (FIO-11, plan §10.2), for
  /// learners who know some of it: it offers the short check where there
  /// is one, and otherwise the list stands in for it.
  List<PlanStep> _selfCheck(LearningTarget goal, String? level) =>
      const {'know_little', 'done_some', 'close'}.contains(level)
      ? [
          PlanStep(
            label: 'Can you do this? Tick what you know in ${goal.title}',
            detail:
                'A quick list from its outline, to see where to start. '
                'Your own word, kept on this device.',
            route:
                '/figure-it-out/self-check/${Uri.encodeComponent(goal.id)}',
          ),
        ]
      : const [];

  String? _why(List<InterestTile> tiles, List<MapAnswer> purposes) {
    final parts = <String>[
      if (tiles.isNotEmpty)
        'You said you like ${_join([for (final t in tiles) _lower(t.label)])}.',
      if (purposes.isNotEmpty) 'You picked "${purposes.last.label}".',
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  String? _level(String? level) {
    if (level == null) return null;
    for (final q in map.questions.values) {
      if (q.template != 'level') continue;
      for (final a in q.answers) {
        if (a.id == level) return a.label;
      }
    }
    return null;
  }

  static String _lower(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  static String _join(List<String> items) => switch (items.length) {
    0 => '',
    1 => items.first,
    _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
  };

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _date(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year}';

  static String _stateName(String code) => PathwayTexts.states[code] ?? code;
}

/// Jobs in the picked areas for the job ideas (plan §3.4 B): the best
/// interest fit for each length of training, quickest first, so a learner
/// sees a few months, a year or two and a degree side by side instead of
/// only the longest paths (which usually fit interests best). Then the best
/// fits left. Never sorted by pay.
List<OnetJob> suggestJobs(
  OnetJobWords words,
  JobFinderData? finder,
  List<InterestTile> tiles,
  List<String> interestAreas, {
  int limit = 3,
}) {
  final groups = {for (final t in tiles) ...t.jobGroups};
  final wanted = {
    for (final t in tiles)
      for (final i in t.interests) interestAreas.indexOf(i),
  }..remove(-1);
  double fit(OnetJob job) {
    final entry = finder?.byCode[job.code];
    if (entry == null || wanted.isEmpty) return 0;
    var sum = 0.0;
    for (final i in wanted) {
      sum += entry.interests[i];
    }
    return sum / wanted.length;
  }

  final jobs =
      [
        for (final j in words.jobs)
          if (groups.contains(j.code.substring(0, 2))) j,
      ]..sort((a, b) {
        final byFit = fit(b).compareTo(fit(a));
        return byFit != 0 ? byFit : a.title.compareTo(b.title);
      });
  const bands = [
    {1, 2},
    {3},
    {4, 5},
  ];
  final picked = <OnetJob>[];
  for (final band in bands) {
    for (final j in jobs) {
      if (band.contains(finder?.byCode[j.code]?.zone)) {
        picked.add(j);
        break;
      }
    }
  }
  for (final j in jobs) {
    if (picked.length >= limit) break;
    if (!picked.contains(j)) picked.add(j);
  }
  return picked.take(limit).toList();
}
