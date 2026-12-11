import 'package:learning_pwa/models/goal_finder/question_map.dart';

/// What the learner gave for one question. Kept in memory, and on the
/// device when the learner saves the plan (FIO-3). Nothing here is sent
/// anywhere.
class InterviewAnswer {
  const InterviewAnswer({
    this.answerId,
    this.picks = const [],
    this.jobCode,
    this.targetId,
    this.topicId,
    this.title,
    this.state,
    this.date,
    this.skipped = false,
    this.notSure = false,
  });

  const InterviewAnswer.skipped() : this(skipped: true);
  const InterviewAnswer.notSure() : this(notSure: true);

  /// pick_one: the answer's id.
  final String? answerId;

  /// pick_tiles, pick_many, pick_topics: the picked ids.
  final List<String> picks;

  /// A job picked by search or from suggestions.
  final String? jobCode;

  /// A goal picked by search or from suggestions.
  final String? targetId;

  /// A topic directory entry picked by search (FIO-10).
  final String? topicId;

  /// The picked job's, goal's or topic's name, for the plan card.
  final String? title;

  /// pick_state: the two-letter code.
  final String? state;

  /// pick_date.
  final DateTime? date;
  final bool skipped;
  final bool notSure;

  bool get given => !skipped && !notSure;

  Map<String, dynamic> toJson() => {
    if (answerId != null) 'answer': answerId,
    if (picks.isNotEmpty) 'picks': picks,
    if (jobCode != null) 'job': jobCode,
    if (targetId != null) 'goal': targetId,
    if (topicId != null) 'topic': topicId,
    if (title != null) 'title': title,
    if (state != null) 'state': state,
    if (date != null) 'date': _day(date!),
    if (skipped) 'skipped': true,
    if (notSure) 'not_sure': true,
  };

  static InterviewAnswer fromJson(Map<String, dynamic> json) {
    String? text(String key) =>
        json[key] is String ? json[key] as String : null;
    return InterviewAnswer(
      answerId: text('answer'),
      picks: [
        for (final p
            in json['picks'] is List ? json['picks'] as List : const [])
          if (p is String) p,
      ],
      jobCode: text('job'),
      targetId: text('goal'),
      topicId: text('topic'),
      title: text('title'),
      state: text('state'),
      date: DateTime.tryParse(text('date') ?? ''),
      skipped: json['skipped'] == true,
      notSure: json['not_sure'] == true,
    );
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Where a run is. Immutable; every step makes a new one.
class InterviewState {
  const InterviewState({
    required this.trail,
    this.answers = const {},
    this.notSureCount = 0,
    this.endId,
  });

  factory InterviewState.start(QuestionMap map) =>
      InterviewState(trail: [map.start]);

  /// The questions shown so far, the current one last.
  final List<String> trail;

  /// Answers by question id. Answers for questions that are no longer on
  /// the trail (the learner went back) are kept to pre-fill, never used.
  final Map<String, InterviewAnswer> answers;
  final int notSureCount;

  /// Set when the run has ended.
  final String? endId;

  String get current => trail.last;
  bool get finished => endId != null;

  /// Answers given on the current trail, in order. The question on screen
  /// isn't answered yet: its kept answer only pre-fills it.
  Iterable<MapEntry<String, InterviewAnswer>> get onTrail sync* {
    final answered = finished ? trail : trail.sublist(0, trail.length - 1);
    for (final id in answered) {
      final a = answers[id];
      if (a != null) yield MapEntry(id, a);
    }
  }

  InterviewAnswer? answerTo(String questionId) {
    for (final e in onTrail) {
      if (e.key == questionId) return e.value;
    }
    return null;
  }

  /// Only the answers on the trail are kept: the rest only pre-filled.
  Map<String, dynamic> toJson() => {
    'trail': trail,
    'answers': {
      for (final id in trail)
        if (answers[id] case final a?) id: a.toJson(),
    },
    'not_sure': notSureCount,
    if (endId != null) 'end': endId,
  };

  /// A stored run, or null when it no longer fits [map] (a question was
  /// renamed or removed since it was saved).
  static InterviewState? fromJson(Map<String, dynamic> json, QuestionMap map) {
    final rawTrail = json['trail'];
    if (rawTrail is! List || rawTrail.isEmpty) return null;
    final trail = [
      for (final t in rawTrail)
        if (t is String) t,
    ];
    if (trail.length != rawTrail.length ||
        trail.first != map.start ||
        trail.any((t) => !map.questions.containsKey(t))) {
      return null;
    }
    final end = json['end'] is String ? json['end'] as String : null;
    if (end != null && !map.ends.containsKey(end)) return null;
    final rawAnswers = json['answers'] is Map ? json['answers'] as Map : {};
    return InterviewState(
      trail: trail,
      answers: {
        for (final e in rawAnswers.entries)
          if (e.key is String && e.value is Map)
            e.key as String: InterviewAnswer.fromJson(
              Map<String, dynamic>.from(e.value as Map),
            ),
      },
      notSureCount: json['not_sure'] is int ? json['not_sure'] as int : 0,
      endId: end,
    );
  }
}

/// Follows the question map. "Not sure" twice stops asking (plan §3.1).
class InterviewEngine {
  const InterviewEngine(this.map);

  final QuestionMap map;

  /// Two "Not sure" answers end the run with what we have.
  static const notSureLimit = 2;

  MapQuestion question(InterviewState s) => map.questions[s.current]!;

  /// The learner answered the current question.
  InterviewState answer(InterviewState s, InterviewAnswer a, {String? next}) {
    final q = question(s);
    final target = next ?? q.next;
    if (target == null) {
      throw StateError('${q.id}: an answer needs somewhere to go');
    }
    return _go(s, {...s.answers, q.id: a}, target, s.notSureCount);
  }

  InterviewState pickOne(InterviewState s, MapAnswer a) =>
      answer(s, InterviewAnswer(answerId: a.id), next: a.next);

  InterviewState skip(InterviewState s) {
    final q = question(s);
    return _go(
      s,
      {...s.answers, q.id: const InterviewAnswer.skipped()},
      q.skip ?? q.soFar,
      s.notSureCount,
    );
  }

  InterviewState notSure(InterviewState s) {
    final q = question(s);
    final count = s.notSureCount + 1;
    final target = count >= notSureLimit
        ? q.soFar
        : (q.notSure ?? q.skip ?? q.soFar);
    return _go(
      s,
      {...s.answers, q.id: const InterviewAnswer.notSure()},
      target,
      count,
    );
  }

  /// Opened from a goal page (plan §3.1, context jump): Step 1 and Step 2
  /// are answered. [leadsTo] false is "Is this right for me?", which starts
  /// at Step 3; true is "What does this lead to?", which starts at the jobs
  /// it leads to. Null when the map has no such path.
  InterviewState? forGoal(
    String targetId,
    String title, {
    required bool leadsTo,
  }) => _jump([
    ('know_credential', null),
    (null, InterviewAnswer(targetId: targetId, title: title)),
    ('right_for_me', null),
    if (!leadsTo) (null, const InterviewAnswer.skipped()),
  ]);

  /// Opened from a job page: "I know the job I want", with the job picked.
  InterviewState? forJob(String code, String title) => _jump([
    ('know_job', null),
    (null, InterviewAnswer(jobCode: code, title: title)),
  ]);

  /// Opened from a field of study: "I know the area I like", with the
  /// [tileIds] that fit it picked (up to the question's limit). With none,
  /// it waits on the area question.
  InterviewState? forArea(List<String> tileIds) {
    final known = [
      for (final id in tileIds)
        if (map.tile(id) != null) id,
    ];
    final start = _jump([('know_area', null)]);
    if (start == null || known.isEmpty) return start;
    final max = question(start).max ?? known.length;
    return _jump([
      ('know_area', null),
      (null, InterviewAnswer(picks: known.take(max).toList())),
    ]);
  }

  /// Plays answers from the start: a pick_one answer id, or an answer for
  /// any other kind ("skipped" uses Skip). Null if one doesn't fit.
  InterviewState? _jump(List<(String?, InterviewAnswer?)> steps) {
    var s = InterviewState.start(map);
    try {
      for (final (pick, given) in steps) {
        if (s.finished) return null;
        final q = question(s);
        if (pick != null) {
          final a = q.answers.where((a) => a.id == pick).firstOrNull;
          if (a == null || q.kind != QuestionKind.pickOne) return null;
          s = pickOne(s, a);
        } else if (given!.skipped) {
          s = skip(s);
        } else {
          s = answer(s, given);
        }
      }
    } on StateError {
      return null;
    }
    return s.finished ? null : s;
  }

  /// "Show me what you've got so far".
  InterviewState soFar(InterviewState s) =>
      _go(s, s.answers, question(s).soFar, s.notSureCount);

  /// Back one question (or out of the ending). Null at the first question.
  InterviewState? back(InterviewState s) {
    if (s.finished) {
      return InterviewState(
        trail: s.trail,
        answers: s.answers,
        notSureCount: _notSures(
          s.answers,
          s.trail.sublist(0, s.trail.length - 1),
        ),
      );
    }
    if (s.trail.length <= 1) return null;
    final trail = s.trail.sublist(0, s.trail.length - 1);
    return InterviewState(
      trail: trail,
      answers: s.answers,
      notSureCount: _notSures(s.answers, trail.sublist(0, trail.length - 1)),
    );
  }

  InterviewState _go(
    InterviewState s,
    Map<String, InterviewAnswer> answers,
    String target,
    int notSures,
  ) {
    if (target.startsWith('end:')) {
      return InterviewState(
        trail: s.trail,
        answers: answers,
        notSureCount: notSures,
        endId: target.substring(4),
      );
    }
    if (!map.questions.containsKey(target)) {
      throw StateError('Unknown question $target');
    }
    return InterviewState(
      trail: [...s.trail, target],
      answers: answers,
      notSureCount: notSures,
    );
  }

  static int _notSures(
    Map<String, InterviewAnswer> answers,
    List<String> ids,
  ) => ids.where((id) => answers[id]?.notSure == true).length;

  /// The learner is choosing for a child under 13: the child rules apply
  /// (no outside links, no pay, plan_card_child).
  bool forChild(InterviewState s) {
    if (s.endId != null && map.ends[s.endId]?.forChild == true) return true;
    for (final e in s.onTrail) {
      final q = map.questions[e.key]!;
      for (final a in q.answers) {
        if (a.id == e.value.answerId && a.child) return true;
      }
    }
    return false;
  }

  /// Under 18 (a child or a teen): never any pay.
  bool underEighteen(InterviewState s) {
    if (forChild(s)) return true;
    for (final e in s.onTrail) {
      final q = map.questions[e.key]!;
      for (final a in q.answers) {
        if (a.id == e.value.answerId && a.teen) return true;
      }
    }
    return false;
  }

  /// Interest tiles picked on the trail, in the order picked.
  List<InterestTile> tiles(InterviewState s) => [
    for (final e in s.onTrail)
      if (map.questions[e.key]!.kind == QuestionKind.pickTiles)
        for (final id in e.value.picks)
          if (map.tile(id) case final tile?) tile,
  ];

  /// The answer given to a template question ("level", "have", ...).
  InterviewAnswer? templateAnswer(InterviewState s, String template) {
    for (final e in s.onTrail) {
      if (map.questions[e.key]!.template == template && e.value.given) {
        return e.value;
      }
    }
    return null;
  }

  /// The map answer picked for a pick_one question on the trail.
  MapAnswer? pickedAnswer(InterviewState s, String questionId) {
    final a = s.answerTo(questionId);
    if (a == null || a.answerId == null) return null;
    for (final m in map.questions[questionId]!.answers) {
      if (m.id == a.answerId) return m;
    }
    return null;
  }
}
