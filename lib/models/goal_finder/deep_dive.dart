/// "Help me dig into this" (figure-it-out plan §4, FIO-4): the deep dives
/// offered at a "Not sure", the hand-off cards for outside sites, and the
/// four ways back. Read from the same reviewed question map
/// (`content/figure_it_out/question_map.json`: `area_tiles`, `deep_dives`,
/// `hand_offs`), checked in CI by `tool/verify_figure_it_out.py`.
///
/// Plain Dart. Nothing here is sent anywhere: what the learner brings back
/// is a tap or a pick, kept in the run on this device.
library;

import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';

/// How the learner comes back from a hand-off (plan §4.3). Every card also
/// has "I didn't finish" and "It didn't help".
enum HandOffBack {
  /// Tap the Interest Profiler's six areas.
  areas,

  /// Pick a job from our list.
  job,

  /// Pick a goal or program from our list.
  goal,

  /// Tap our interest tiles (a helper, for a child).
  tiles,

  /// Nothing to bring back: carry on.
  none;

  static HandOffBack parse(String value) => switch (value) {
    'areas' => areas,
    'job' => job,
    'goal' => goal,
    'tiles' => tiles,
    'none' => none,
    _ => throw FormatException('Unknown way back $value'),
  };
}

/// One of the Interest Profiler's six areas, as a picture tile.
class AreaTile {
  const AreaTile({
    required this.id,
    required this.label,
    required this.detail,
    required this.spoken,
    required this.picture,
  });

  factory AreaTile.fromJson(Map<String, dynamic> json) => AreaTile(
    id: json['id'] as String,
    label: json['label'] as String,
    detail: json['detail'] as String,
    spoken: json['spoken'] as String,
    picture: json['picture'] as String,
  );

  /// The O*NET interest area name ("Social"), as in `interest_areas`.
  final String id;
  final String label;
  final String detail;
  final String spoken;
  final String picture;
}

/// The card for one outside site (plan §4.2).
class HandOff {
  const HandOff({
    required this.id,
    required this.name,
    required this.picture,
    required this.url,
    required this.about,
    required this.steps,
    required this.bringBack,
    required this.spoken,
    required this.back,
    required this.checkedOn,
    required this.checkedBy,
    required this.checkerLabel,
    required this.checkBy,
    this.helper = false,
    this.broken = false,
  });

  factory HandOff.fromJson(String id, Map<String, dynamic> json) => HandOff(
    id: id,
    name: json['name'] as String,
    picture: json['picture'] as String,
    url: Uri.parse(json['url'] as String),
    about: json['about'] as String,
    steps: [for (final s in json['steps'] as List) s as String],
    bringBack: json['bring_back'] as String,
    spoken: json['spoken'] as String,
    back: HandOffBack.parse(json['back'] as String),
    checkedOn: DateTime.parse(json['checked_on'] as String),
    checkedBy: json['checked_by'] as String,
    checkerLabel: json['checker_label'] as String,
    checkBy: DateTime.parse(json['check_by'] as String),
    helper: json['audience'] == 'helper',
    broken: json['broken'] == true,
  );

  final String id;

  /// The site's own name ("O*NET Interest Profiler").
  final String name;
  final String picture;
  final Uri url;

  /// What it is and who runs it.
  final String about;

  /// What to do there, at most three short steps.
  final List<String> steps;

  /// What to bring back.
  final String bringBack;
  final String spoken;
  final HandOffBack back;

  /// The freshness label (plan §4.2): checked on, by whom, check by.
  final DateTime checkedOn;

  /// "ai" or "person".
  final String checkedBy;
  final String checkerLabel;
  final DateTime checkBy;

  /// For the grown-up helping a child, never the child.
  final bool helper;

  /// Marked broken after a failed link check: hidden, and ours offered.
  final bool broken;
}

/// Where a deep-dive option leads.
enum DeepDiveOptionKind {
  /// A hand-off card for an outside site.
  handOff,

  /// A page in the app.
  inApp,

  /// One of our own checks (FIO-11); shown once the app has it.
  ours,
}

class DeepDiveOption {
  const DeepDiveOption({
    required this.kind,
    required this.id,
    required this.label,
    required this.spoken,
    required this.picture,
  });

  factory DeepDiveOption.fromJson(Map<String, dynamic> json) {
    final (kind, id) = switch (json) {
      {'hand_off': final String id} => (DeepDiveOptionKind.handOff, id),
      {'in_app': final String id} => (DeepDiveOptionKind.inApp, id),
      {'ours': final String id} => (DeepDiveOptionKind.ours, id),
      _ => throw const FormatException('A deep-dive option needs a kind'),
    };
    return DeepDiveOption(
      kind: kind,
      id: id,
      label: json['label'] as String,
      spoken: json['spoken'] as String,
      picture: json['picture'] as String,
    );
  }

  final DeepDiveOptionKind kind;

  /// The hand-off's id, the in-app page's id ("schools", "training",
  /// "paying", "job_page", "goal_check") or our check's id.
  final String id;

  /// May hold `{title}`: the job or goal picked so far.
  final String label;
  final String spoken;
  final String picture;

  String labelFor(String? title) => label.replaceAll('{title}', title ?? '');
}

/// One thing the learner may be unsure about (plan §4.1 table).
class DeepDiveTopic {
  const DeepDiveTopic({
    required this.id,
    required this.label,
    required this.spoken,
    required this.picture,
    required this.offeredAt,
    required this.options,
    this.helper = false,
  });

  factory DeepDiveTopic.fromJson(String id, Map<String, dynamic> json) =>
      DeepDiveTopic(
        id: id,
        label: json['label'] as String,
        spoken: json['spoken'] as String,
        picture: json['picture'] as String,
        offeredAt: [for (final q in json['offered_at'] as List) q as String],
        options: [
          for (final o in json['options'] as List)
            DeepDiveOption.fromJson(o as Map<String, dynamic>),
        ],
        helper: json['helper'] == true,
      );

  final String id;
  final String label;
  final String spoken;
  final String picture;

  /// The questions whose "Not sure" offers it.
  final List<String> offeredAt;
  final List<DeepDiveOption> options;

  /// For a grown-up choosing for a child: the only kind offered there.
  final bool helper;
}

/// What can be offered right now, from outside the plain-Dart model: which
/// in-app pages are switched on, which of our own checks exist, and the job
/// or goal picked so far.
class DigContext {
  const DigContext({
    this.inAppOn = const {},
    this.ours = const {},
    this.jobCode,
    this.targetId,
    this.child = false,
  });

  /// In-app page ids whose switches are on ("schools", "training",
  /// "paying"). "job_page" and "goal_check" need a picked job or goal.
  final Set<String> inAppOn;

  /// Our own checks the app has (FIO-11).
  final Set<String> ours;
  final String? jobCode;
  final String? targetId;

  /// Choosing for a child under 13: only helper topics, never a page or
  /// site meant for the learner themself (plan §13.5).
  final bool child;
}

class DeepDiveMap {
  const DeepDiveMap({
    required this.areaTiles,
    required this.topics,
    required this.handOffs,
  });

  /// The deep-dive part of the question map; empty when it has none.
  factory DeepDiveMap.fromJson(Map<String, dynamic> json) => DeepDiveMap(
    areaTiles: [
      for (final t in json['area_tiles'] as List? ?? const [])
        AreaTile.fromJson(t as Map<String, dynamic>),
    ],
    topics: [
      for (final e
          in (json['deep_dives'] as Map<String, dynamic>? ?? {}).entries)
        DeepDiveTopic.fromJson(e.key, e.value as Map<String, dynamic>),
    ],
    handOffs: {
      for (final e
          in (json['hand_offs'] as Map<String, dynamic>? ?? {}).entries)
        e.key: HandOff.fromJson(e.key, e.value as Map<String, dynamic>),
    },
  );

  final List<AreaTile> areaTiles;
  final List<DeepDiveTopic> topics;
  final Map<String, HandOff> handOffs;

  /// Whether [option] can be offered now.
  bool available(DeepDiveOption option, DigContext ctx) =>
      switch (option.kind) {
        DeepDiveOptionKind.handOff => switch (handOffs[option.id]) {
          null => false,
          final h => !h.broken && (!ctx.child || h.helper),
        },
        DeepDiveOptionKind.ours => !ctx.child && ctx.ours.contains(option.id),
        DeepDiveOptionKind.inApp =>
          !ctx.child &&
              switch (option.id) {
                'job_page' => ctx.jobCode != null,
                'goal_check' => ctx.targetId != null,
                final id => ctx.inAppOn.contains(id),
              },
      };

  /// The options of [topic] that can be offered now. Ours come first
  /// (plan §4.1: "Quick (here)" next to "Official"), in the map's order.
  List<DeepDiveOption> optionsFor(DeepDiveTopic topic, DigContext ctx) => [
    for (final o in topic.options)
      if (available(o, ctx)) o,
  ];

  /// What a "Not sure" at [questionId] can dig into: only topics with
  /// something to offer now. On the child path only helper topics.
  List<DeepDiveTopic> topicsAt(String questionId, DigContext ctx) => [
    for (final t in topics)
      if (t.offeredAt.contains(questionId) &&
          t.helper == ctx.child &&
          optionsFor(t, ctx).isNotEmpty)
        t,
  ];

  HandOff? handOff(String id) => handOffs[id];

  /// Our interest tiles for the areas the learner tapped, best first
  /// (plan §4.3: "Tap what you got"): tiles whose first area is a tapped
  /// one, then tiles that have it second, taking turns between the areas,
  /// up to [max].
  List<String> tilesForAreas(QuestionMap map, List<String> areas, int max) {
    final picked = <String>[];
    for (final primary in [true, false]) {
      final queues = [
        for (final area in areas)
          [
            for (final t in map.tiles)
              if (primary
                  ? t.interests.first == area
                  : t.interests.skip(1).contains(area))
                t.id,
          ],
      ];
      var round = 0;
      while (picked.length < max && queues.any((q) => round < q.length)) {
        for (final q in queues) {
          if (round < q.length && !picked.contains(q[round])) {
            picked.add(q[round]);
            if (picked.length >= max) break;
          }
        }
        round++;
      }
    }
    return picked.take(max).toList();
  }
}

/// What the learner brought back.
sealed class DigResult {
  const DigResult();
}

/// The Interest Profiler's areas they tapped, best first (O*NET names).
class DigAreas extends DigResult {
  const DigAreas(this.areas);
  final List<String> areas;
}

/// Our interest tiles they tapped.
class DigTiles extends DigResult {
  const DigTiles(this.tileIds);
  final List<String> tileIds;
}

class DigJob extends DigResult {
  const DigJob(this.code, this.title);
  final String code;
  final String title;
}

class DigGoal extends DigResult {
  const DigGoal(this.targetId, this.title);
  final String targetId;
  final String title;
}

/// Nothing to bring back: carry on where they were.
class DigNothing extends DigResult {
  const DigNothing();
}

/// Puts what the learner brought back into the run (plan §4.3).
class DigResume {
  const DigResume(this.engine, this.dives);

  final InterviewEngine engine;
  final DeepDiveMap dives;

  QuestionMap get map => engine.map;

  /// The run as it was when they were unsure at [questionId]: back at that
  /// question, unanswered. A run that never reached it is left as it is.
  InterviewState at(InterviewState s, String questionId) {
    final i = s.trail.lastIndexOf(questionId);
    if (i < 0) return s;
    final trail = s.trail.sublist(0, i + 1);
    return InterviewState(
      trail: trail,
      answers: s.answers,
      notSureCount: trail
          .sublist(0, trail.length - 1)
          .where((id) => s.answers[id]?.notSure == true)
          .length,
    );
  }

  /// "Show me the best few options": the run ends where they were unsure,
  /// with that "Not sure" kept, so the plan can still offer to dig in.
  InterviewState bestOptions(InterviewState s, String questionId) {
    final here = at(s, questionId);
    if (here.finished) return here;
    return engine.soFar(
      InterviewState(
        trail: here.trail,
        answers: {...here.answers, questionId: const InterviewAnswer.notSure()},
        notSureCount: here.notSureCount + 1,
      ),
    );
  }

  /// The run once [result] is in, from the question where they were unsure.
  InterviewState apply(InterviewState s, String questionId, DigResult result) {
    final here = at(s, questionId);
    if (here.finished) return here;
    final q = engine.question(here);
    switch (result) {
      case DigNothing():
        return here;
      case DigAreas(:final areas):
        final tiles = _tilesQuestion(here);
        if (tiles == null) return here;
        return _withTiles(
          here,
          tiles,
          dives.tilesForAreas(map, areas, tiles.max ?? 1),
        );
      case DigTiles(:final tileIds):
        final tiles = _tilesQuestion(here);
        if (tiles == null) return here;
        final known = [
          for (final id in tileIds)
            if (map.tile(id) != null) id,
        ];
        return _withTiles(here, tiles, known.take(tiles.max ?? 1).toList());
      case DigJob(:final code, :final title):
        final takesJob =
            (q.kind == QuestionKind.search && q.search.contains('jobs')) ||
            (q.kind == QuestionKind.suggestions &&
                q.suggest != 'goals' &&
                q.suggest != 'credentials');
        if (takesJob) {
          return engine.answer(
            here,
            InterviewAnswer(jobCode: code, title: title),
          );
        }
        return engine.forJob(code, title) ?? here;
      case DigGoal(:final targetId, :final title):
        final takesGoal =
            (q.kind == QuestionKind.search &&
                q.search.any((k) => k != 'jobs')) ||
            (q.kind == QuestionKind.suggestions &&
                (q.suggest == 'goals' || q.suggest == 'credentials'));
        if (takesGoal) {
          return engine.answer(
            here,
            InterviewAnswer(targetId: targetId, title: title),
          );
        }
        return engine.forGoal(targetId, title, leadsTo: false) ?? here;
    }
  }

  /// The tiles question to fill: the one on screen, or the last one before.
  MapQuestion? _tilesQuestion(InterviewState s) {
    for (final id in s.trail.reversed) {
      final q = map.questions[id]!;
      if (q.kind == QuestionKind.pickTiles) return q;
    }
    return null;
  }

  InterviewState _withTiles(
    InterviewState s,
    MapQuestion tiles,
    List<String> picks,
  ) {
    if (picks.isEmpty) return s;
    final answer = InterviewAnswer(picks: picks);
    // On screen: answer it and go on. Earlier: change that answer and ask
    // the question they were unsure about again, with the new tiles.
    if (tiles.id == s.current) return engine.answer(s, answer);
    return InterviewState(
      trail: s.trail,
      answers: {...s.answers, tiles.id: answer},
      notSureCount: s.notSureCount,
    );
  }
}
