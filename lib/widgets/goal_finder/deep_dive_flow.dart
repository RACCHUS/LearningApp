import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/deep_dive.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/pending_hand_off.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/services/goal_finder/pending_hand_off_store.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/goal_finder/hand_off_views.dart';

/// One of our own checks (FIO-11), shown inside a deep dive. It calls
/// [onResult] with what the learner found ([DigAreas] for an interest quiz).
typedef OwnCheckBuilder =
    Widget Function(BuildContext context, ValueChanged<DigResult> onResult);

/// The in-app pages a deep dive can open (plan §4.1, "In, then out").
String? digInAppRoute(String id, {String? jobCode, String? targetId}) =>
    switch (id) {
      'schools' => '/schools-programs',
      'training' => '/training-apprenticeships',
      'paying' => '/paying-for-school',
      'job_page' => jobCode == null ? null : '/taxonomy/occupation/$jobCode',
      'goal_check' => targetId == null ? null : '/target/$targetId',
      _ => null,
    };

/// The deep dive's own switches: which in-app pages are on.
Set<String> digInAppOn(WidgetRef ref) => {
  if (ref.watch(schoolsProgramsEnabledProvider)) 'schools',
  if (ref.watch(pathwayDirectoryEnabledProvider)) ...['training', 'paying'],
};

/// Whether a "Not sure" at the question on screen has anything to dig into.
List<DeepDiveTopic> digTopicsFor(
  WidgetRef ref,
  InterviewEngine engine,
  DeepDiveMap dives,
  InterviewState s,
  String questionId, {
  Set<String> ours = const {},
  Map<String, String> ownCheckRoutes = const {},
}) {
  final picked = PlanBuilder(engine).picked(s);
  return dives.topicsAt(
    questionId,
    DigContext(
      inAppOn: digInAppOn(ref),
      ours: {
        ...ours,
        ...ownChecksAvailable(ownCheckRoutes, targetId: picked.targetId),
      },
      jobCode: picked.jobCode,
      targetId: picked.targetId,
      child: engine.forChild(s),
    ),
  );
}

/// The ids of our own check screens that can open now: one that needs the
/// goal (`{targetId}` in its route) only once a goal is picked.
Iterable<String> ownChecksAvailable(
  Map<String, String> routes, {
  String? targetId,
}) => [
  for (final e in routes.entries)
    if (!e.value.contains('{targetId}') || targetId != null) e.key,
];

enum DigStart {
  /// "Not sure? That's fine.": best options, dig in, or keep going.
  choose,

  /// Straight to "What are you unsure about?".
  topics,
}

/// "Help me dig into this" (figure-it-out plan §4, FIO-4): what the learner
/// is unsure about, the hand-off card for an outside site, and the four ways
/// back. It never changes the run until the learner brings something back;
/// then [onDone] gets the run with it in. Behind `learning.goal_finder`.
class DeepDiveFlow extends ConsumerStatefulWidget {
  const DeepDiveFlow({
    super.key,
    required this.engine,
    required this.dives,
    required this.state,
    required this.questionId,
    required this.onBestOptions,
    required this.onDone,
    required this.onClose,
    this.onKeepGoing,
    this.start = DigStart.choose,
    this.returnTo,
    this.planId,
    this.ownChecks = const {},
    this.ownCheckRoutes = const {},
  });

  final InterviewEngine engine;
  final DeepDiveMap dives;

  /// The run, at the question they were unsure at (or past it).
  final InterviewState state;
  final String questionId;

  /// "Show me the best few options": the plan with what we have.
  final VoidCallback onBestOptions;

  /// The usual "Not sure" (on to the next question). Null where that would
  /// only end the run: the best options already do.
  final VoidCallback? onKeepGoing;
  final ValueChanged<InterviewState> onDone;

  /// Back to where they were.
  final VoidCallback onClose;
  final DigStart start;

  /// Opens at "I'm back: what did you find?" for this hand-off.
  final String? returnTo;

  /// The saved plan the run is kept as, if any.
  final String? planId;

  /// Our own checks the app has (FIO-11), by id.
  final Map<String, OwnCheckBuilder> ownChecks;

  /// Our own checks that are screens of their own (FIO-11), by id: the
  /// route, where `{targetId}` is the goal picked so far. The screen pops
  /// the interest tile ids the learner got (or nothing), which come back
  /// like a helper's tapped tiles.
  final Map<String, String> ownCheckRoutes;

  @override
  ConsumerState<DeepDiveFlow> createState() => _DeepDiveFlowState();
}

enum _Stage { choose, topics, options, card, back, ours }

class _DeepDiveFlowState extends ConsumerState<DeepDiveFlow> {
  late _Stage _stage;
  DeepDiveTopic? _topic;
  HandOff? _handOff;
  String? _ours;

  DeepDiveMap get dives => widget.dives;
  InterviewEngine get engine => widget.engine;

  @override
  void initState() {
    super.initState();
    final back = widget.returnTo == null
        ? null
        : dives.handOff(widget.returnTo!);
    if (back != null) {
      _handOff = back;
      _stage = _Stage.back;
    } else {
      _stage = widget.start == DigStart.choose ? _Stage.choose : _Stage.topics;
    }
  }

  ({String? jobCode, String? targetId, String? title}) get _picked =>
      PlanBuilder(engine).picked(widget.state);

  DigContext get _ctx => DigContext(
    inAppOn: digInAppOn(ref),
    ours: {
      ...widget.ownChecks.keys,
      ...ownChecksAvailable(widget.ownCheckRoutes, targetId: _picked.targetId),
    },
    jobCode: _picked.jobCode,
    targetId: _picked.targetId,
    child: engine.forChild(widget.state),
  );

  List<DeepDiveTopic> get _topics => dives.topicsAt(widget.questionId, _ctx);

  PendingHandOffStore get _store => ref.read(pendingHandOffStoreProvider);

  void _bump() => ref.read(pendingHandOffRevisionProvider.notifier).state++;

  void _pickTopic(DeepDiveTopic t) {
    final options = dives.optionsFor(t, _ctx);
    if (options.length == 1) {
      _pickOption(options.single, topic: t);
    } else {
      setState(() {
        _topic = t;
        _stage = _Stage.options;
      });
    }
  }

  void _pickOption(DeepDiveOption o, {DeepDiveTopic? topic}) {
    switch (o.kind) {
      case DeepDiveOptionKind.handOff:
        setState(() {
          _topic = topic ?? _topic;
          _handOff = dives.handOff(o.id);
          _stage = _Stage.card;
        });
      case DeepDiveOptionKind.ours
          when widget.ownCheckRoutes.containsKey(o.id) &&
              !widget.ownChecks.containsKey(o.id):
        _openOwnCheck(widget.ownCheckRoutes[o.id]!);
      case DeepDiveOptionKind.ours:
        setState(() {
          _topic = topic ?? _topic;
          _ours = o.id;
          _stage = _Stage.ours;
        });
      case DeepDiveOptionKind.inApp:
        final route = digInAppRoute(
          o.id,
          jobCode: _picked.jobCode,
          targetId: _picked.targetId,
        );
        if (route != null) context.push(route);
    }
  }

  Future<void> _openOwnCheck(String route) async {
    final picked = await context.push<List<String>>(
      route.replaceAll(
        '{targetId}',
        Uri.encodeComponent(_picked.targetId ?? ''),
      ),
    );
    if (picked != null && picked.isNotEmpty && mounted) {
      await _result(DigTiles(picked));
    }
  }

  Future<void> _go() async {
    final h = _handOff!;
    // Remembered before the tab opens: they may never come back to this one.
    await _store.write(
      PendingHandOff(
        handOffId: h.id,
        questionId: widget.questionId,
        run: DigResume(
          engine,
          dives,
        ).at(widget.state, widget.questionId).toJson(),
        wentAt: DateTime.now(),
        planId: widget.planId,
      ),
    );
    _bump();
    await ref.read(handOffLauncherProvider)(h.url);
    if (mounted) setState(() => _stage = _Stage.back);
  }

  Future<void> _result(DigResult r) async {
    await _store.clear();
    _bump();
    widget.onDone(
      DigResume(engine, dives).apply(widget.state, widget.questionId, r),
    );
  }

  Future<void> _notFinished() async {
    final h = _handOff!;
    // Asked again on the next visit (plan §4.3).
    await _store.write(
      PendingHandOff(
        handOffId: h.id,
        questionId: widget.questionId,
        run: DigResume(
          engine,
          dives,
        ).at(widget.state, widget.questionId).toJson(),
        wentAt: DateTime.now(),
        planId: widget.planId,
      ),
    );
    _bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Saved on this device. We'll ask about ${h.name} next time.",
        ),
      ),
    );
    widget.onClose();
  }

  Future<void> _didNotHelp() async {
    await _store.clear();
    _bump();
    if (mounted) setState(() => _stage = _Stage.choose);
  }

  int get _maxPicks {
    for (final id in widget.state.trail.reversed) {
      final q = engine.map.questions[id]!;
      if (q.kind == QuestionKind.pickTiles) return q.max ?? 1;
    }
    return 3;
  }

  @override
  Widget build(BuildContext context) => switch (_stage) {
    _Stage.choose => _choose(context),
    _Stage.topics => _topicList(context),
    _Stage.options => _optionList(context),
    _Stage.card => HandOffCardView(
      key: Key('handoff-card-${_handOff!.id}'),
      handOff: _handOff!,
      onGo: _go,
      onOtherWays: () => setState(() => _stage = _Stage.topics),
    ),
    _Stage.back => HandOffReturnView(
      key: Key('handoff-back-${_handOff!.id}'),
      handOff: _handOff!,
      areaTiles: dives.areaTiles,
      tiles: engine.map.tiles,
      maxPicks: _maxPicks,
      onResult: _result,
      onNotFinished: _notFinished,
      onDidNotHelp: _didNotHelp,
      onOpenAgain: () => ref.read(handOffLauncherProvider)(_handOff!.url),
    ),
    _Stage.ours => widget.ownChecks[_ours]!(context, _result),
  };

  Widget _heading(BuildContext context, String text, {String? sub}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            text,
            key: const Key('dig-heading'),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (sub != null) ...[
          const SizedBox(height: DesignTokens.space2),
          Text(
            sub,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.space4),
      ],
    );
  }

  Widget _choose(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(context, "Not sure? That's fine.", sub: 'Pick what would help.'),
      DigPictureCard(
        key: const Key('dig-best'),
        picture: '✨',
        label: 'Show me the best few options',
        spoken: 'Show me the best few options',
        onTap: widget.onBestOptions,
      ),
      if (_topics.isNotEmpty)
        DigPictureCard(
          key: const Key('dig-in'),
          picture: '🔍',
          label: 'Help me dig into this',
          detail: 'About 10 minutes',
          spoken: 'Help me dig into this. About ten minutes',
          onTap: () => setState(() => _stage = _Stage.topics),
        ),
      if (widget.onKeepGoing != null)
        DigPictureCard(
          key: const Key('dig-keep-going'),
          picture: '➡️',
          label: 'Keep going without it',
          spoken: 'Keep going without it',
          onTap: widget.onKeepGoing!,
        ),
    ],
  );

  Widget _topicList(BuildContext context) {
    final topics = _topics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'What are you unsure about?'),
        for (final t in topics)
          DigPictureCard(
            key: Key('dig-topic-${t.id}'),
            picture: t.picture,
            label: t.label,
            spoken: t.spoken,
            onTap: () => _pickTopic(t),
          ),
        const SizedBox(height: DesignTokens.space2),
        TextButton(
          key: const Key('dig-topics-best'),
          onPressed: widget.onBestOptions,
          child: const Text('Show me the best few options'),
        ),
      ],
    );
  }

  Widget _optionList(BuildContext context) {
    final t = _topic!;
    final title = _picked.title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, t.label),
        for (final o in dives.optionsFor(t, _ctx))
          DigPictureCard(
            key: Key('dig-option-${o.id}'),
            picture: o.picture,
            label: o.labelFor(title),
            spoken: o.spoken.replaceAll('{title}', title ?? ''),
            onTap: () => _pickOption(o),
          ),
        const SizedBox(height: DesignTokens.space2),
        TextButton(
          key: const Key('dig-other-ways'),
          onPressed: () => setState(() => _stage = _Stage.topics),
          child: const Text('Other ways to dig in'),
        ),
      ],
    );
  }
}
