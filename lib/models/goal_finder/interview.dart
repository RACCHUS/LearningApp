import 'package:learning_pwa/models/goal_finder/question_map.dart';

/// What the learner gave for one question. Kept in memory on the device;
/// FIO-3 saves plans on the device. Nothing here is sent anywhere.
class InterviewAnswer {
  const InterviewAnswer({
    this.answerId,
    this.picks = const [],
    this.jobCode,
    this.targetId,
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

  /// The picked job's or goal's title, for the plan card.
  final String? title;

  /// pick_state: the two-letter code.
  final String? state;

  /// pick_date.
  final DateTime? date;
  final bool skipped;
  final bool notSure;

  bool get given => !skipped && !notSure;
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
