/// Our own checks, so no outside site is needed (figure-it-out plan §10,
/// FIO-11). Every outside tool the interview may send a learner to has one
/// of ours next to it, and ours is what stays when the outside one can't be
/// used:
/// - the monthly link check has marked it broken (its hand-off card is
///   hidden and ours is offered);
/// - the learner says "It didn't help" (ours is offered);
/// - the device is offline (ours still works; outside cards are hidden).
///
/// The hand-off cards themselves come with FIO-4; this is the rule they
/// follow, kept in one place so every card follows it the same way.
library;

/// One of our own checks.
enum OurCheck {
  /// The quick interest quiz (§10.1), next to the O*NET Interest Profiler.
  interestQuiz(
    label: 'Quick (here, about 5 minutes)',
    detail: 'Our own short quiz. A quick guide, not a test.',
  ),

  /// "Can you do this?" from the goal's outline (§10.2), next to a goal's
  /// own short check or an outside practice site.
  selfCheck(
    label: 'Can you do this? (here)',
    detail: "Tick what you can already do in the goal's outline.",
  ),

  /// The basics check (§10.2), inside the pictures path.
  basics(
    label: 'The basics (here)',
    detail: 'Pictures and sound: letters, sounds and numbers.',
  );

  const OurCheck({required this.label, required this.detail});

  final String label;
  final String detail;

  /// Where it opens. [targetId] is needed for [selfCheck].
  String? route({String? targetId, bool forThem = false, bool child = false}) =>
      switch (this) {
        interestQuiz =>
          child
              ? '/figure-it-out/quiz?who=child'
              : forThem
              ? '/figure-it-out/quiz?who=them'
              : '/figure-it-out/quiz',
        selfCheck =>
          targetId == null
              ? null
              : '/figure-it-out/self-check/${Uri.encodeComponent(targetId)}',
        basics => '/literacy/basics-check',
      };
}

/// Ours for an outside tool, by the hand-off's id in the question map, or
/// null when we have none of our own for it (then "It didn't help" goes
/// back to the quick options, plan §4.3).
OurCheck? ourCheckFor(String handOffId) => switch (handOffId) {
  'interest_profiler' || 'onet_interest_profiler' => OurCheck.interestQuiz,
  'bls_k12_careers' => OurCheck.interestQuiz,
  'my_level' || 'practice_site' => OurCheck.selfCheck,
  'basics' || 'reading_check' => OurCheck.basics,
  _ => null,
};

/// What to show for one outside step.
class OutsideStepChoice {
  const OutsideStepChoice({required this.showOutside, this.ours});

  /// Show the outside hand-off card.
  final bool showOutside;

  /// Show ours, too (or instead, when [showOutside] is false).
  final OurCheck? ours;

  /// Nothing at all to offer: the step is left out of the plan.
  bool get isEmpty => !showOutside && ours == null;
}

/// The rule (plan §4.1, §10.2): the outside card shows only when it isn't
/// marked broken, the device is online, and the learner hasn't said it
/// didn't help. Ours is always offered next to it when we have one; a
/// child's plan never shows the outside card (plan §13.5).
OutsideStepChoice outsideOrOurs(
  String handOffId, {
  bool linkBroken = false,
  bool online = true,
  bool didntHelp = false,
  bool child = false,
}) {
  final ours = ourCheckFor(handOffId);
  return OutsideStepChoice(
    showOutside: !linkBroken && online && !didntHelp && !child,
    ours: ours,
  );
}
