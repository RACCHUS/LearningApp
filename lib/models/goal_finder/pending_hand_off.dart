/// A hand-off the learner went to and hasn't come back from yet
/// (figure-it-out plan §4.3, "Remembering the hand-off"): which site, the
/// question they were unsure at, and the run so far. Kept on this device
/// only, so it works for visitors and guests; nothing here is sent.
class PendingHandOff {
  const PendingHandOff({
    required this.handOffId,
    required this.questionId,
    required this.run,
    required this.wentAt,
    this.planId,
    this.asked = false,
  });

  final String handOffId;
  final String questionId;

  /// The run, as `InterviewState.toJson`.
  final Map<String, dynamic> run;
  final DateTime wentAt;

  /// The saved plan it was opened from, if any (Your plans shows it there).
  final String? planId;

  /// "What did you find?" was shown once, on an earlier visit.
  final bool asked;

  PendingHandOff copyWith({bool? asked}) => PendingHandOff(
    handOffId: handOffId,
    questionId: questionId,
    run: run,
    wentAt: wentAt,
    planId: planId,
    asked: asked ?? this.asked,
  );

  Map<String, dynamic> toJson() => {
    'hand_off': handOffId,
    'question': questionId,
    'run': run,
    'went_at': wentAt.toUtc().toIso8601String(),
    if (planId != null) 'plan': planId,
    if (asked) 'asked': true,
  };

  /// Null for anything that isn't a stored hand-off.
  static PendingHandOff? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final handOff = json['hand_off'];
    final question = json['question'];
    final run = json['run'];
    if (handOff is! String || question is! String || run is! Map) return null;
    return PendingHandOff(
      handOffId: handOff,
      questionId: question,
      run: Map<String, dynamic>.from(run),
      wentAt:
          DateTime.tryParse(json['went_at'] as String? ?? '')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      planId: json['plan'] is String ? json['plan'] as String : null,
      asked: json['asked'] == true,
    );
  }
}
