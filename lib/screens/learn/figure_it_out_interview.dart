import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/deep_dive.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/goal_finder/our_checks.dart';
import 'package:learning_pwa/models/goal_finder/pending_hand_off.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/goal_finder/saved_plan.dart';
import 'package:learning_pwa/models/goal_finder/topic_directory.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';
import 'package:learning_pwa/providers/best_free_ways_provider.dart';
import 'package:learning_pwa/providers/goal_finder/ai_chat_provider.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/topic_directory_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/taxonomy_provider.dart'
    show targetCrosswalkOccupationsProvider;
import 'package:learning_pwa/screens/learn/ai_chat_screen.dart';
import 'package:learning_pwa/screens/learn/interest_quiz_screen.dart';
import 'package:learning_pwa/screens/library/catalog_source.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/goal_finder/ask_us_to_add_this.dart';
import 'package:learning_pwa/widgets/goal_finder/book_picture_answer.dart';
import 'package:learning_pwa/widgets/goal_finder/deep_dive_flow.dart';
import 'package:learning_pwa/widgets/goal_finder/interview_speaker.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/pathways/pay_and_demand_card.dart';

/// Help me figure it out as a short interview (figure-it-out plan §3, FIO-2),
/// shown when `learning.goal_finder` is on.
///
/// The questions come from `content/figure_it_out/question_map.json`; this
/// screen only follows it. Every question after the first has Back, Skip,
/// Not sure and "Show me what you've got so far"; "Not sure" twice stops
/// asking. The run ends with a plan card, which the learner can save in
/// Your plans (FIO-3), on this device only. Nothing is sent.
class FigureItOutInterview extends ConsumerStatefulWidget {
  const FigureItOutInterview({
    super.key,
    this.start = const FigureItOutStart(),
  });

  final FigureItOutStart start;

  @override
  ConsumerState<FigureItOutInterview> createState() =>
      _FigureItOutInterviewState();
}

class _FigureItOutInterviewState extends ConsumerState<FigureItOutInterview> {
  InterviewState? _state;

  /// What the learner last typed in a search, for "Look for something
  /// close" on the no-lessons ending. Never sent anywhere.
  String? _searchWords;

  /// The saved plan this run is kept as, once the learner saves it (or
  /// opened it from Your plans). Changes to the run then update it.
  SavedPlan? _saved;
  bool _loadingPlan = false;

  /// Back at or before this many questions leaves: a run opened from a goal
  /// or job page starts part-way, and Back goes back to that page.
  int _floor = 1;

  /// Opened from Your plans: Back on its plan card goes back there, and
  /// **Change my answers** is the way into the questions.
  bool _openedSaved = false;

  /// "Help me dig into this" (FIO-4), open over the run.
  _Dig? _dig;

  /// Opened from "What did you find?": the trip to come back from.
  PendingHandOff? _pending;

  /// What the app bar's speaker reads (FIO-5).
  final _readAloud = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.start.handOffBack) {
      _loadingPlan = true;
      _loadPending();
      return;
    }
    final id = widget.start.planId;
    if (id != null) {
      _loadingPlan = true;
      ref.read(savedPlanStoreProvider).get(id).then((plan) {
        if (!mounted) return;
        setState(() {
          _saved = plan;
          _loadingPlan = false;
        });
      });
    }
  }

  Future<void> _loadPending() async {
    final pending = await ref.read(pendingHandOffStoreProvider).read();
    final plan = pending?.planId == null
        ? null
        : await ref.read(savedPlanStoreProvider).get(pending!.planId!);
    if (!mounted) return;
    setState(() {
      _pending = pending;
      _saved = plan;
      _loadingPlan = false;
    });
  }

  /// "Not sure" (plan §4.1): where there is something to dig into, ask
  /// first: the best few options, dig in, or keep going.
  void _notSure(InterviewEngine engine, InterviewState s) {
    final dives = ref.read(deepDiveMapProvider).valueOrNull;
    final next = engine.notSure(s);
    if (dives == null ||
        digTopicsFor(
          ref,
          engine,
          dives,
          s,
          s.current,
          ownCheckRoutes: _ownCheckRoutes(engine, s),
        ).isEmpty) {
      _moveTo(engine, next);
      return;
    }
    setState(
      () => _dig = _Dig(
        questionId: s.current,
        keepGoing: next.finished ? null : next,
      ),
    );
  }

  /// The last question on a finished run the learner was unsure at, with
  /// something to dig into.
  String? _unsureAt(
    InterviewEngine engine,
    DeepDiveMap dives,
    InterviewState s,
  ) {
    for (final e in s.onTrail.toList().reversed) {
      if (e.value.notSure &&
          digTopicsFor(
            ref,
            engine,
            dives,
            s,
            e.key,
            ownCheckRoutes: _ownCheckRoutes(engine, s),
          ).isNotEmpty) {
        return e.key;
      }
    }
    return null;
  }

  /// Our own checks (FIO-11) a deep dive can open, by the id the question
  /// map uses: the quick interest quiz (worded for whoever the run is for)
  /// and "Can you do this?" for the goal picked so far.
  Map<String, String> _ownCheckRoutes(
    InterviewEngine engine,
    InterviewState s,
  ) => {
    'interest_quiz': OurCheck.interestQuiz.route(
      child: engine.forChild(s),
      forThem: s.answerTo(engine.map.start)?.answerId == 'for_someone',
    )!,
    'self_check': '/figure-it-out/self-check/{targetId}',
  };

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/learn');
    }
  }

  bool _leavesOnBack(InterviewState? s) =>
      s == null || (s.finished ? _openedSaved : s.trail.length <= _floor);

  void _back(InterviewEngine engine, {bool change = false}) {
    if (_dig != null) {
      setState(() => _dig = null);
      return;
    }
    final s = _state;
    final previous = !change && _leavesOnBack(s) ? null : engine.back(s!);
    if (previous == null) {
      _leave();
    } else {
      setState(() => _state = previous);
    }
  }

  /// Moves on, or leaves for a page the map names (the pictures path).
  void _moveTo(InterviewEngine engine, InterviewState next) {
    final end = next.endId == null ? null : engine.map.ends[next.endId];
    if (end?.route != null) {
      final route =
          end!.route!.startsWith('/literacy') &&
              ref.read(preReaderProvider).enabled
          ? '/literacy'
          : end.route!;
      context.push(route);
      return;
    }
    setState(() => _state = next);
  }

  /// The first state, once the map (and a saved plan) are in.
  void _begin(InterviewEngine engine) {
    final pending = _pending;
    if (pending != null) {
      final s = InterviewState.fromJson(pending.run, engine.map);
      if (s != null && s.trail.contains(pending.questionId)) {
        _state = s;
        _dig = _Dig(
          questionId: pending.questionId,
          returnTo: pending.handOffId,
        );
        return;
      }
      // The questions changed since: start again, and forget the trip.
      ref.read(pendingHandOffStoreProvider).clear();
    }
    final saved = _saved;
    if (saved != null) {
      final s = saved.stateFor(engine.map);
      if (s != null) {
        _state = s;
        _searchWords = saved.searchWords;
        _openedSaved = s.finished;
        return;
      }
      // The questions changed since it was saved: start again, and save
      // anew rather than overwrite it.
      _saved = null;
    }
    final jumped = widget.start.jump(engine);
    if (jumped != null) _floor = jumped.trail.length;
    _state = jumped ?? InterviewState.start(engine.map);
  }

  Future<void> _store(SavedPlan plan) async {
    final id = await ref.read(savedPlanStoreProvider).save(plan);
    if (!mounted) return;
    setState(() => _saved = plan.id == id ? plan : plan.withId(id));
    ref.read(savedPlansRevisionProvider.notifier).state++;
  }

  SavedPlan _snapshot(InterviewState s, PlanCard plan) {
    final saved = _saved;
    final now = DateTime.now();
    return SavedPlan(
      id: saved?.id ?? '',
      name: saved?.name ?? plan.aim,
      savedAt: now,
      answers: s.toJson(),
      searchWords: _searchWords,
      aim: plan.aim,
      steps: [for (final step in plan.steps) step.label],
      done: saved?.done ?? const {},
    );
  }

  Future<void> _save(InterviewState s, PlanCard plan) async {
    await _store(_snapshot(s, plan));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(_savedNote)));
  }

  /// A saved run changed (new answers, or the plan reads differently now):
  /// keep the saved copy in step.
  void _shown(InterviewState s, PlanCard plan) {
    final saved = _saved;
    if (saved == null) return;
    final next = _snapshot(s, plan);
    if (jsonEncode(next.answers) == jsonEncode(saved.answers) &&
        next.aim == saved.aim &&
        listEquals(next.steps, saved.steps) &&
        next.searchWords == saved.searchWords) {
      return;
    }
    _store(next);
  }

  void _toggleDone(String label) {
    final saved = _saved;
    if (saved == null) return;
    final done = {...saved.done};
    if (!done.remove(label)) done.add(label);
    _store(saved.copyWith(done: done, savedAt: DateTime.now()));
  }

  static const _savedNote =
      'Saved in Your plans, on this device only. Find it in Library.';

  @override
  Widget build(BuildContext context) {
    final mapAsync = ref.watch(questionMapProvider);
    final map = mapAsync.valueOrNull;
    final engine = map == null ? null : InterviewEngine(map);
    final dives = ref.watch(deepDiveMapProvider).valueOrNull;
    if (engine != null && _state == null && !_loadingPlan) _begin(engine);
    final s = _state;
    final dig = _dig;
    final atStart = dig == null && _leavesOnBack(s);

    final Widget body;
    if (mapAsync.hasError) {
      body = _Message(
        text: "Couldn't load the questions. You can still browse everything.",
        action: TextButton(
          onPressed: () => context.go('/library'),
          child: const Text('Browse Library →'),
        ),
      );
    } else if (engine == null || s == null) {
      body = const Padding(
        padding: EdgeInsets.all(DesignTokens.space5),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (dig != null) {
      body = dives == null
          ? const _Loading()
          : DeepDiveFlow(
              key: ValueKey('dig-${dig.questionId}-${dig.returnTo}'),
              engine: engine,
              dives: dives,
              state: s,
              questionId: dig.questionId,
              start: dig.start,
              returnTo: dig.returnTo,
              planId: _saved?.id,
              ownCheckRoutes: _ownCheckRoutes(engine, s),
              onBestOptions: () => setState(() {
                _dig = null;
                _state = DigResume(
                  engine,
                  dives,
                ).bestOptions(s, dig.questionId);
              }),
              onKeepGoing: dig.keepGoing == null
                  ? null
                  : () {
                      setState(() => _dig = null);
                      _moveTo(engine, dig.keepGoing!);
                    },
              onDone: (next) {
                setState(() => _dig = null);
                _moveTo(engine, next);
              },
              onClose: () => setState(() => _dig = null),
            );
    } else if (s.finished) {
      body = _PlanView(
        key: ValueKey('plan-${s.endId}-${s.trail.length}'),
        engine: engine,
        state: s,
        searchWords: _searchWords,
        saved: _saved,
        onSave: (plan) => _save(s, plan),
        onShown: (plan) => _shown(s, plan),
        onToggleDone: _toggleDone,
        onChange: () => _back(engine, change: true),
        onRestart: () => setState(() {
          _state = InterviewState.start(map!);
          _searchWords = null;
          _saved = null;
          _floor = 1;
          _openedSaved = false;
        }),
      );
    } else {
      body = _QuestionView(
        key: ValueKey('q-${s.current}-${s.trail.length}'),
        engine: engine,
        state: s,
        onMove: (next) => _moveTo(engine, next),
        onSearch: (words) => _searchWords = words,
        onNotSure: () => _notSure(engine, s),
      );
    }

    return PopScope(
      canPop: atStart,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && engine != null) _back(engine);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            key: const Key('figure-back-button'),
            onPressed: () => engine == null ? _leave() : _back(engine),
          ),
          title: const Text('Help me figure it out'),
          // The speaker reads the screen aloud, only when tapped (plan
          // §3.2). Help stays in the top-right chrome on every screen.
          actions: [
            InterviewSpeaker(readFrom: _readAloud),
            const HelpAction(),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(DesignTokens.space4),
                children: [
                  // "Not sure" twice stops on the best options, plus Help me
                  // dig into this (plan §3.1).
                  if (dig == null &&
                      s != null &&
                      s.finished &&
                      engine != null &&
                      dives != null)
                    if (_unsureAt(engine, dives, s) case final q?)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: DesignTokens.space3,
                        ),
                        child: OutlinedButton.icon(
                          key: const Key('figure-plan-dig-in'),
                          onPressed: () => setState(
                            () => _dig = _Dig(
                              questionId: q,
                              start: DigStart.topics,
                            ),
                          ),
                          icon: const Icon(Icons.search_rounded),
                          label: const Text(
                            'Not sure? Help me dig into this (about 10 '
                            'minutes)',
                          ),
                        ),
                      ),
                  KeyedSubtree(key: _readAloud, child: body),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Help me dig into this" open over the run (FIO-4).
class _Dig {
  const _Dig({
    required this.questionId,
    this.keepGoing,
    this.start = DigStart.choose,
    this.returnTo,
  });

  /// Where the learner was unsure.
  final String questionId;

  /// The run after the usual "Not sure", when it goes on to a question.
  final InterviewState? keepGoing;
  final DigStart start;

  /// Back from this hand-off: "I'm back: what did you find?".
  final String? returnTo;
}

class _QuestionView extends ConsumerStatefulWidget {
  const _QuestionView({
    super.key,
    required this.engine,
    required this.state,
    required this.onMove,
    required this.onSearch,
    required this.onNotSure,
  });

  final InterviewEngine engine;
  final InterviewState state;
  final ValueChanged<InterviewState> onMove;
  final ValueChanged<String> onSearch;

  /// "Not sure": may first offer to dig in (FIO-4).
  final VoidCallback onNotSure;

  @override
  ConsumerState<_QuestionView> createState() => _QuestionViewState();
}

class _QuestionViewState extends ConsumerState<_QuestionView> {
  late final Set<String> _picks = {
    ...?widget.state.answers[widget.state.current]?.picks,
  };
  final _search = TextEditingController();
  String _query = '';

  InterviewEngine get engine => widget.engine;
  InterviewState get s => widget.state;
  MapQuestion get q => engine.question(s);
  bool get first => s.trail.length == 1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _answer(InterviewAnswer a, {String? next}) =>
      widget.onMove(engine.answer(s, a, next: next));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          child: Text(
            q.text,
            key: const Key('figure-question-text'),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (first) ...[
          const SizedBox(height: DesignTokens.space2),
          Text(
            'Tap one. You can go back at any time, and nothing starts until '
            'you choose.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.space4),
        _body(context),
        if (!first) ...[
          const SizedBox(height: DesignTokens.space4),
          Wrap(
            spacing: DesignTokens.space2,
            runSpacing: DesignTokens.space2,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton(
                key: const Key('figure-skip'),
                onPressed: () => widget.onMove(engine.skip(s)),
                child: const Text('Skip'),
              ),
              if (q.template == null)
                OutlinedButton(
                  key: const Key('figure-not-sure'),
                  onPressed: widget.onNotSure,
                  child: const Text('Not sure'),
                ),
            ],
          ),
          Center(
            child: TextButton(
              key: const Key('figure-so-far'),
              onPressed: () => widget.onMove(engine.soFar(s)),
              child: const Text("Show me what you've got so far"),
            ),
          ),
        ],
      ],
    );
  }

  Widget _body(BuildContext context) => switch (q.kind) {
    QuestionKind.pickOne => _answersList(),
    QuestionKind.pickTiles => _tiles(),
    QuestionKind.pickMany => _ticks(),
    QuestionKind.suggestions => _Suggestions(
      engine: engine,
      state: s,
      onPick: _answer,
    ),
    QuestionKind.search => _searchBox(),
    QuestionKind.pickTopics => _Topics(
      engine: engine,
      state: s,
      onDone: (ids) => _answer(InterviewAnswer(picks: ids)),
    ),
    QuestionKind.pickState => _states(),
    QuestionKind.pickDate => _date(context),
  };

  Widget _answersList() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final a in q.answers)
        Padding(
          padding: const EdgeInsets.only(bottom: DesignTokens.space2),
          // The pictures path's answer is its own book picture (FIO-5).
          child: _leadsToPictures(a)
              ? BookPictureAnswer(
                  key: Key('figure-answer-${a.id}'),
                  label: a.label,
                  spoken: a.spoken,
                  onTap: () => widget.onMove(engine.pickOne(s, a)),
                )
              : _PictureCard(
                  key: Key('figure-answer-${a.id}'),
                  picture: a.picture,
                  label: a.label,
                  spoken: a.spoken,
                  onTap: () => widget.onMove(engine.pickOne(s, a)),
                ),
        ),
    ],
  );

  bool _leadsToPictures(MapAnswer a) =>
      engine.map.endFor(a.next ?? '')?.route?.startsWith('/literacy') ?? false;

  Widget _tiles() {
    final max = q.max ?? 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (max > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: DesignTokens.space3),
            child: Text('Pick up to $max.'),
          ),
        Wrap(
          spacing: DesignTokens.space2,
          runSpacing: DesignTokens.space2,
          children: [
            for (final t in engine.map.tiles)
              _Tile(
                key: Key('figure-tile-${t.id}'),
                tile: t,
                selected: _picks.contains(t.id),
                onTap: () => setState(() {
                  if (max == 1) {
                    _picks
                      ..clear()
                      ..add(t.id);
                  } else if (_picks.contains(t.id)) {
                    _picks.remove(t.id);
                  } else if (_picks.length < max) {
                    _picks.add(t.id);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: DesignTokens.space4),
        FilledButton(
          key: const Key('figure-continue'),
          onPressed: _picks.isEmpty
              ? null
              : () => _answer(InterviewAnswer(picks: _picks.toList())),
          child: const Text('Continue'),
        ),
        if (max > 1)
          Center(
            child: TextButton(
              key: const Key('figure-quiz'),
              onPressed: () => _quiz(max),
              child: const Text('Not sure? Try a quick quiz (about 5 minutes)'),
            ),
          ),
      ],
    );
  }

  /// Our quick interest quiz (FIO-11): the tiles it suggests are picked
  /// here, and the learner still presses Continue.
  Future<void> _quiz(int max) async {
    final who = engine.forChild(s)
        ? QuizFor.child
        : s.answerTo(engine.map.start)?.answerId == 'for_someone'
        ? QuizFor.them
        : QuizFor.me;
    final tiles = await context.push<List<String>>(
      InterestQuizScreen.route(who: who),
    );
    if (!mounted || tiles == null || tiles.isEmpty) return;
    setState(
      () => _picks
        ..clear()
        ..addAll(tiles.where((id) => engine.map.tile(id) != null).take(max)),
    );
  }

  Widget _ticks() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final a in q.answers)
        CheckboxListTile(
          key: Key('figure-tick-${a.id}'),
          value: _picks.contains(a.id),
          secondary: Text(a.picture, style: const TextStyle(fontSize: 28)),
          title: Text(a.label),
          onChanged: (on) => setState(
            () => on == true ? _picks.add(a.id) : _picks.remove(a.id),
          ),
        ),
      const SizedBox(height: DesignTokens.space3),
      FilledButton(
        key: const Key('figure-continue'),
        onPressed: _picks.isEmpty
            ? null
            : () => _answer(InterviewAnswer(picks: _picks.toList())),
        child: const Text('Continue'),
      ),
    ],
  );

  Widget _searchBox() {
    final jobs = q.search.contains('jobs');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The field gets its own semantics container so results appearing
        // never re-parent the browser input while the learner types.
        Semantics(
          container: true,
          child: TextField(
            key: const Key('figure-interview-search'),
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (v) {
              widget.onSearch(v.trim());
              setState(() => _query = v.trim());
            },
            decoration: InputDecoration(
              labelText: jobs ? 'Type a job' : 'Type its name',
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        Semantics(
          container: true,
          child: _query.length >= 2
              ? _SearchResults(
                  query: _query,
                  jobs: jobs,
                  goals: q.search.any((k) => k != 'jobs' && k != 'directory'),
                  directory: q.search.contains('directory'),
                  onJob: (j) =>
                      _answer(InterviewAnswer(jobCode: j.code, title: j.title)),
                  onGoal: (t) =>
                      _answer(InterviewAnswer(targetId: t.id, title: t.title)),
                  onTopic: (e) =>
                      _answer(InterviewAnswer(topicId: e.id, title: e.name)),
                )
              : const SizedBox(),
        ),
        if (q.answers.isNotEmpty) ...[
          const SizedBox(height: DesignTokens.space3),
          for (final a in q.answers)
            Padding(
              padding: const EdgeInsets.only(bottom: DesignTokens.space2),
              child: _PictureCard(
                key: Key('figure-answer-${a.id}'),
                picture: a.picture,
                label: a.label,
                spoken: a.spoken,
                onTap: () => widget.onMove(engine.pickOne(s, a)),
              ),
            ),
        ],
      ],
    );
  }

  Widget _states() => SizedBox(
    height: 360,
    child: Card(
      margin: EdgeInsets.zero,
      child: ListView(
        children: [
          for (final e in PathwayTexts.states.entries)
            ListTile(
              key: Key('figure-state-${e.key}'),
              title: Text(e.value),
              onTap: () => _answer(InterviewAnswer(state: e.key)),
            ),
        ],
      ),
    ),
  );

  Widget _date(BuildContext context) => FilledButton.icon(
    key: const Key('figure-pick-date'),
    icon: const Icon(Icons.event_rounded),
    label: const Text('Pick the date'),
    onPressed: () async {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        firstDate: now,
        lastDate: DateTime(now.year + 5),
      );
      if (picked != null && mounted) _answer(InterviewAnswer(date: picked));
    },
  );
}

/// Jobs, goals or credentials that fit the answers so far.
class _Suggestions extends ConsumerWidget {
  const _Suggestions({
    required this.engine,
    required this.state,
    required this.onPick,
  });

  final InterviewEngine engine;
  final InterviewState state;
  final void Function(InterviewAnswer) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = engine.question(state);
    if (q.suggest == 'goal_jobs') return _goalJobs(ref);
    final tiles = engine.tiles(state);
    final purposes = PlanBuilder(engine).purposes(state).map((a) => a.id);
    final wantsJobs =
        q.suggest == 'jobs' ||
        (q.suggest == null &&
            (purposes.isEmpty ||
                purposes.any((p) => p == 'job' || p == 'better_at_job')));

    if (wantsJobs) {
      final words = ref.watch(onetJobWordsProvider);
      final finder = ref.watch(jobFinderProvider);
      if (words.isLoading || finder.isLoading) return const _Loading();
      final list = words.valueOrNull;
      if (list == null) {
        return const _Message(text: "Couldn't load the job list right now.");
      }
      final jobs = suggestJobs(
        list,
        finder.valueOrNull,
        tiles,
        engine.map.interestAreas,
      );
      if (jobs.isEmpty) return const _Message(text: _pickAreaFirst);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final j in jobs)
            _JobCard(
              job: j,
              zone: finder.valueOrNull?.byCode[j.code]?.zone,
              onTap: () =>
                  onPick(InterviewAnswer(jobCode: j.code, title: j.title)),
            ),
          _Credit(list.credit),
        ],
      );
    }

    final slugs = ({
      for (final t in tiles) ...t.fields,
    }.toList()..sort()).join(',');
    final goalsAsync = ref.watch(areaGoalsProvider(slugs));
    if (goalsAsync.isLoading) return const _Loading();
    var goals = goalsAsync.valueOrNull ?? const <LearningTarget>[];
    if (q.suggest == 'credentials') {
      goals = goals
          .where(
            (t) => const {
              TargetType.certification,
              TargetType.professionalLicense,
              TargetType.licensureExam,
              TargetType.academicProgram,
            }.contains(t.targetType),
          )
          .toList();
    }
    if (goals.isEmpty) {
      return _Message(
        text: tiles.isEmpty
            ? _pickAreaFirst
            : "We don't have lessons for this area yet. Skip, and the plan "
                  'shows what you can do instead.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in goals.take(5))
          Card(
            key: Key('figure-suggest-goal-${g.id}'),
            child: ListTile(
              leading: Text(
                g.emoji ?? '📘',
                style: const TextStyle(fontSize: 24),
              ),
              title: Text(g.title),
              subtitle: Text(g.targetType.displayName),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  onPick(InterviewAnswer(targetId: g.id, title: g.title)),
            ),
          ),
      ],
    );
  }

  /// The jobs the picked goal leads to (plan §3.1: "What does this lead
  /// to?"), from the catalog's links between goals and jobs, quickest to get
  /// into first. Never by pay.
  Widget _goalJobs(WidgetRef ref) {
    final goalId = PlanBuilder(engine).picked(state).targetId;
    if (goalId == null) return const _Message(text: _noLinkedJobs);
    final linked = ref.watch(targetCrosswalkOccupationsProvider(goalId));
    final words = ref.watch(onetJobWordsProvider);
    final finder = ref.watch(jobFinderProvider);
    if (linked.isLoading || words.isLoading || finder.isLoading) {
      return const _Loading();
    }
    final codes = <String>{
      for (final o in linked.valueOrNull ?? const []) o.occupationCode,
    };
    final byZone = finder.valueOrNull?.byCode;
    final jobs =
        jobsForCodes(codes, words.valueOrNull?.jobs ?? const <OnetJob>[])
          ..sort((a, b) {
            final za = byZone?[a.code]?.zone ?? 6;
            final zb = byZone?[b.code]?.zone ?? 6;
            return za != zb ? za.compareTo(zb) : a.title.compareTo(b.title);
          });
    if (jobs.isEmpty) return const _Message(text: _noLinkedJobs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final j in jobs.take(5))
          _JobCard(
            job: j,
            zone: byZone?[j.code]?.zone,
            onTap: () =>
                onPick(InterviewAnswer(jobCode: j.code, title: j.title)),
          ),
        _Credit(words.requireValue.credit),
      ],
    );
  }

  static const _noLinkedJobs =
      "We don't know which jobs this leads to yet. Skip, and the plan shows "
      'what you can do with it.';

  static const _pickAreaFirst =
      'Go back and pick what you enjoy to see ideas here, or skip.';
}

class _SearchResults extends ConsumerWidget {
  const _SearchResults({
    required this.query,
    required this.jobs,
    required this.goals,
    required this.onJob,
    required this.onGoal,
    this.directory = false,
    this.onTopic,
  });

  final String query;
  final bool jobs;
  final bool goals;

  /// Also search the topic directory (FIO-10).
  final bool directory;
  final ValueChanged<OnetJob> onJob;
  final ValueChanged<LearningTarget> onGoal;
  final ValueChanged<DirectoryEntry>? onTopic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wordsAsync = jobs ? ref.watch(onetJobWordsProvider) : null;
    final finderAsync = jobs ? ref.watch(jobFinderProvider) : null;
    final targetsAsync = goals
        ? ref.watch(
            targetsListProvider((type: null, types: null, search: query)),
          )
        : null;
    final withContent = goals
        ? ref.watch(targetIdsWithContentProvider).valueOrNull
        : null;
    final directoryAsync = directory ? ref.watch(topicDirectoryProvider) : null;
    if ((wordsAsync?.isLoading ?? false) ||
        (finderAsync?.isLoading ?? false) ||
        (targetsAsync?.isLoading ?? false) ||
        (directoryAsync?.isLoading ?? false)) {
      return const _Loading();
    }
    final words = wordsAsync?.valueOrNull;
    final jobMatches = words == null
        ? const <JobMatch>[]
        : findJobs(words, finderAsync?.valueOrNull, query, limit: 6);
    final goalMatches = (targetsAsync?.valueOrNull ?? const <LearningTarget>[])
        .where((t) => CatalogSource.trusted.shows(t, userId: null))
        .where((t) => withContent == null || withContent.contains(t.id))
        .take(6)
        .toList();
    // A topic whose goal of ours is already listed shows only once.
    final goalSlugs = {for (final g in goalMatches) g.slug};
    final topicHits = [
      for (final h
          in directoryAsync?.valueOrNull?.search(query) ??
              const <DirectoryHit>[])
        if (h.entry?.goalSlug == null || !goalSlugs.contains(h.entry!.goalSlug))
          h,
    ];
    if (jobMatches.isEmpty && goalMatches.isEmpty && topicHits.isEmpty) {
      return _Message(
        text:
            'Nothing matches "$query" yet. Try other words, or skip and '
            'the plan shows what you can do instead.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in goalMatches)
          Card(
            key: Key('figure-search-goal-${g.id}'),
            child: ListTile(
              title: Text(g.title),
              subtitle: Text(g.targetType.displayName),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onGoal(g),
            ),
          ),
        for (final h in topicHits)
          if (h.entry case final e?)
            Card(
              key: Key('figure-search-topic-${e.id}'),
              child: ListTile(
                leading: _TopicPicture(e.picture),
                title: Text(e.name),
                subtitle: Text(
                  h.alsoCalled == null
                      ? e.kindLabel
                      : '${e.kindLabel} · Also called ${h.alsoCalled}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onTopic?.call(e),
              ),
            )
          else
            Card(
              key: Key('figure-search-group-${h.group!.id}'),
              child: ExpansionTile(
                leading: _TopicPicture(h.group!.picture),
                title: Text(h.group!.name),
                subtitle: const Text('Pick your state'),
                children: [
                  for (final e in h.entries)
                    ListTile(
                      key: Key('figure-search-topic-${e.id}'),
                      title: Text(e.name),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => onTopic?.call(e),
                    ),
                ],
              ),
            ),
        for (final m in jobMatches)
          Card(
            key: Key('figure-search-job-${m.job.code}'),
            child: ListTile(
              leading: const Icon(Icons.work_outline_rounded),
              title: Text(m.job.title),
              subtitle: m.alsoCalled == null
                  ? null
                  : Text('Also called ${m.alsoCalled}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onJob(m.job),
            ),
          ),
        if (jobMatches.isNotEmpty) _Credit(words!.credit),
      ],
    );
  }
}

/// A directory entry's picture, read aloud by the row's own text instead.
class _TopicPicture extends StatelessWidget {
  const _TopicPicture(this.picture);

  final String picture;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(picture, style: const TextStyle(fontSize: 24)),
  );
}

/// The topics of the goal picked on the trail, to tick what's hard.
class _Topics extends ConsumerStatefulWidget {
  const _Topics({
    required this.engine,
    required this.state,
    required this.onDone,
  });

  final InterviewEngine engine;
  final InterviewState state;
  final ValueChanged<List<String>> onDone;

  @override
  ConsumerState<_Topics> createState() => _TopicsState();
}

class _TopicsState extends ConsumerState<_Topics> {
  final Set<String> _picks = {};

  @override
  Widget build(BuildContext context) {
    final targetId = PlanBuilder(widget.engine).picked(widget.state).targetId;
    if (targetId == null) {
      return const _Message(
        text: "Skip this one: the plan shows the whole goal's outline.",
      );
    }
    final version = ref.watch(targetVersionProvider(targetId));
    final versionId = version.valueOrNull?.id;
    final nodes = versionId == null
        ? null
        : ref.watch(targetCurriculumNodesProvider(versionId));
    if (version.isLoading || (nodes?.isLoading ?? false)) {
      return const _Loading();
    }
    final topics = [
      for (final n in nodes?.valueOrNull ?? const [])
        if (n.parentId == null) n,
    ];
    if (topics.isEmpty) {
      return const _Message(
        text:
            'This goal has no topic list yet. Skip, and the plan starts '
            'with its short check where it has one.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in topics.take(30))
          CheckboxListTile(
            key: Key('figure-topic-${t.id}'),
            value: _picks.contains(t.id),
            title: Text(t.title),
            onChanged: (on) => setState(
              () => on == true ? _picks.add(t.id) : _picks.remove(t.id),
            ),
          ),
        const SizedBox(height: DesignTokens.space3),
        FilledButton(
          key: const Key('figure-continue'),
          onPressed: _picks.isEmpty
              ? null
              : () => widget.onDone(_picks.toList()),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

/// The plan card and its endings (plan §3.7, §5.1, §5.2).
class _PlanView extends ConsumerWidget {
  const _PlanView({
    super.key,
    required this.engine,
    required this.state,
    required this.searchWords,
    required this.saved,
    required this.onSave,
    required this.onShown,
    required this.onToggleDone,
    required this.onChange,
    required this.onRestart,
  });

  final InterviewEngine engine;
  final InterviewState state;
  final String? searchWords;

  /// Set once the plan is saved: steps can be marked done.
  final SavedPlan? saved;
  final ValueChanged<PlanCard> onSave;

  /// Called after each build with the plan as shown.
  final ValueChanged<PlanCard> onShown;
  final ValueChanged<String> onToggleDone;
  final VoidCallback onChange;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final builder = PlanBuilder(engine);
    final picked = builder.picked(state);
    final child = engine.forChild(state);
    final topicId = builder.pickedTopic(state);
    final directoryAsync = topicId == null
        ? null
        : ref.watch(topicDirectoryProvider);
    final topic = directoryAsync?.valueOrNull?.byId[topicId];
    final topicGoalAsync = topic?.goalSlug == null
        ? null
        : ref.watch(goalBySlugProvider(topic!.goalSlug!));

    final wordsAsync = ref.watch(onetJobWordsProvider);
    final finderAsync = picked.jobCode == null
        ? null
        : ref.watch(jobFinderProvider);
    final goalAsync = picked.targetId == null
        ? null
        : ref.watch(targetDetailProvider(picked.targetId!));
    final withContent = ref.watch(targetIdsWithContentProvider);
    final slugs = ({
      for (final t in engine.tiles(state)) ...t.fields,
    }.toList()..sort()).join(',');
    final areaAsync = ref.watch(areaGoalsProvider(slugs));
    final topicGoal = topicGoalAsync?.valueOrNull;
    // The goal the plan starts with, for its best free way (FIO-9).
    final startId = topicId != null
        ? topicGoal?.id
        : picked.targetId ?? areaAsync.valueOrNull?.firstOrNull?.id;
    final bestAsync = startId == null
        ? null
        : ref.watch(
            bestFreeWaysForTargetProvider((
              targetId: startId,
              age: child ? 12 : null,
            )),
          );

    if ((picked.jobCode != null &&
            (wordsAsync.isLoading || finderAsync!.isLoading)) ||
        (goalAsync?.isLoading ?? false) ||
        (directoryAsync?.isLoading ?? false) ||
        (topicGoalAsync?.isLoading ?? false) ||
        withContent.isLoading ||
        areaAsync.isLoading ||
        (bestAsync?.isLoading ?? false)) {
      return const _Loading();
    }

    OnetJob? job;
    if (picked.jobCode != null) {
      for (final j in wordsAsync.valueOrNull?.jobs ?? const <OnetJob>[]) {
        if (j.code == picked.jobCode) job = j;
      }
    }
    final goal = topicId != null ? topicGoal : goalAsync?.valueOrNull;
    final contentIds = withContent.valueOrNull;
    final plan = builder.build(
      state,
      PlanFacts(
        job: job,
        jobEntry: picked.jobCode == null
            ? null
            : finderAsync?.valueOrNull?.byCode[picked.jobCode],
        goal: goal,
        // Unknown counts as yes, as in Library: the goal page itself says
        // "Not built yet" when there's nothing (FIO-0).
        goalHasContent:
            goal != null &&
            (contentIds == null || contentIds.contains(goal.id)),
        areaGoals: areaAsync.valueOrNull ?? const [],
        searchWords: searchWords,
        schoolsOn: ref.watch(schoolsProgramsEnabledProvider),
        trainingOn: ref.watch(pathwayDirectoryEnabledProvider),
        bestFreeWay: bestAsync?.valueOrNull?.ways.firstOrNull,
        topic: topic,
      ),
    );

    final start = plan.steps.isEmpty ? null : plan.steps.first;
    WidgetsBinding.instance.addPostFrameCallback((_) => onShown(plan));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Your plan',
          key: const Key('figure-plan-heading'),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Label("What you're aiming for"),
                Text(
                  plan.aim,
                  key: const Key('figure-plan-aim'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (plan.aimDetail != null && plan.aimDetail!.isNotEmpty)
                  Text(plan.aimDetail!, style: theme.textTheme.bodyMedium),
                // Typical pay and openings for a job (GJ-4,
                // content.pay_and_demand). Never on the child path.
                if (job != null && !child)
                  PayAndDemandLines(occupationCode: job.code),
                if (plan.why != null) ...[
                  const SizedBox(height: DesignTokens.space3),
                  _Label('Why this fits'),
                  Text(plan.why!, key: const Key('figure-plan-why')),
                ],
                if (plan.startingPoint != null) ...[
                  const SizedBox(height: DesignTokens.space3),
                  _Label("Where you're starting"),
                  Text(plan.startingPoint!),
                ],
                if (plan.noLessons) ...[
                  const SizedBox(height: DesignTokens.space3),
                  Text(
                    "We don't have lessons for this yet.",
                    key: const Key('figure-plan-no-lessons'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: DesignTokens.space3),
                _Label('Your path'),
                for (final (i, step) in plan.steps.indexed)
                  ListTile(
                    key: Key('figure-plan-step-$i'),
                    contentPadding: EdgeInsets.zero,
                    leading: saved == null
                        ? CircleAvatar(radius: 14, child: Text('${i + 1}'))
                        : _DoneBox(
                            key: Key('figure-plan-done-$i'),
                            number: i + 1,
                            label: step.label,
                            done: saved!.done.contains(step.label),
                            onTap: () => onToggleDone(step.label),
                          ),
                    title: Text(
                      step.label,
                      style: saved?.done.contains(step.label) ?? false
                          ? const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            )
                          : null,
                    ),
                    subtitle: step.detail == null
                        ? (i == 0 && step.route != null
                              ? const Text('Start here')
                              : null)
                        : Text(
                            i == 0 && step.route != null
                                ? 'Start here. ${step.detail}'
                                : step.detail!,
                          ),
                    trailing: step.route == null
                        ? null
                        : const Icon(Icons.chevron_right_rounded),
                    onTap: step.route == null
                        ? null
                        : () => context.push(step.route!),
                  ),
                // Ask us to add this and what was made since (FIO-6).
                PlanCardRequest(
                  // A picked topic asks by its name (FIO-10), unless it
                  // has a goal of ours.
                  need: planCardNeed(
                    jobCode: child || topic != null ? null : job?.code,
                    jobTitle: job?.title,
                    goalId: goal?.id,
                    goalTitle: goal?.title,
                    tileIds: topic != null
                        ? const []
                        : [for (final t in engine.tiles(state)) t.id],
                    tilesLabel: plan.aim,
                    searchWords: topic?.name ?? searchWords,
                    purpose: builder.purposes(state).lastOrNull?.label,
                  ),
                  noLessons: plan.noLessons,
                  forChild: child,
                ),
                if (job != null && !child)
                  _Credit(wordsAsync.requireValue.credit),
              ],
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
        if (start?.route != null)
          FilledButton(
            key: const Key('figure-plan-start'),
            onPressed: () => context.push(start!.route!),
            child: const Text('Start here'),
          ),
        const SizedBox(height: DesignTokens.space2),
        if (saved == null)
          OutlinedButton.icon(
            key: const Key('figure-plan-save'),
            onPressed: () => onSave(plan),
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('Save this plan'),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: DesignTokens.space1),
            child: Row(
              key: const Key('figure-plan-saved'),
              children: [
                Icon(
                  Icons.bookmark_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: DesignTokens.space2),
                const Expanded(
                  child: Text(
                    'Saved in Your plans, on this device. Tick each step '
                    'when you do it.',
                  ),
                ),
                TextButton(
                  key: const Key('figure-plan-your-plans'),
                  onPressed: () => context.push('/your-plans'),
                  child: const Text('Your plans'),
                ),
              ],
            ),
          ),
        // Ask an AI chat about this (plan §9, FIO-12): adults only.
        if (!child && ref.watch(aiChatHandOffEnabledProvider)) ...[
          const SizedBox(height: DesignTokens.space2),
          OutlinedButton.icon(
            key: const Key('figure-plan-ai-chat'),
            onPressed: () => context.push(
              AiChatScreen.route(
                topic: picked.title ?? searchWords ?? goal?.title ?? job?.title,
                level: plan.startingPoint,
                state: switch (engine.templateAnswer(state, 'state')?.state) {
                  final code? => PathwayTexts.states[code] ?? code,
                  null => null,
                },
              ),
            ),
            icon: const Icon(Icons.forum_outlined),
            label: const Text('Ask an AI chat about this'),
          ),
        ],
        const SizedBox(height: DesignTokens.space2),
        OutlinedButton(
          key: const Key('figure-plan-change'),
          onPressed: onChange,
          child: const Text('Change my answers'),
        ),
        const SizedBox(height: DesignTokens.space2),
        TextButton(
          key: const Key('figure-plan-restart'),
          onPressed: onRestart,
          child: const Text('Help me choose something else'),
        ),
      ],
    );
  }
}

/// A step's number, or a tick once done. Saved plans only.
class _DoneBox extends StatelessWidget {
  const _DoneBox({
    super.key,
    required this.number,
    required this.label,
    required this.done,
    required this.onTap,
  });

  final int number;
  final String label;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      checked: done,
      label: done ? 'Done: $label' : 'Mark done: $label',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: CircleAvatar(
              radius: 14,
              backgroundColor: done ? scheme.primary : null,
              foregroundColor: done ? scheme.onPrimary : null,
              child: done
                  ? const Icon(Icons.check_rounded, size: 18)
                  : Text('$number'),
            ),
          ),
        ),
      ),
    );
  }
}

class _PictureCard extends StatelessWidget {
  const _PictureCard({
    super.key,
    required this.picture,
    required this.label,
    required this.spoken,
    required this.onTap,
  });

  final String picture;
  final String label;
  final String spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // All answers are the same size, in a fixed order (plan §3.3).
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.space4,
                vertical: DesignTokens.space3,
              ),
              child: Row(
                children: [
                  Text(picture, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: DesignTokens.space3),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.tile,
    required this.selected,
    required this.onTap,
  });

  final InterestTile tile;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: tile.spoken,
      excludeSemantics: true,
      child: SizedBox(
        width: 160,
        height: 112,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          color: selected ? theme.colorScheme.primaryContainer : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
            side: BorderSide(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(tile.picture, style: const TextStyle(fontSize: 30)),
                  const SizedBox(height: DesignTokens.space1),
                  Text(
                    tile.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job, required this.zone, required this.onTap});

  final OnetJob job;
  final int? zone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: Key('figure-suggest-job-${job.code}'),
      child: ListTile(
        leading: const Icon(Icons.work_outline_rounded),
        title: Text(job.title),
        subtitle: Text(
          [
            if (job.tasks.isNotEmpty) job.tasks.first,
            if (zone != null) 'Takes ${jobZoneInWords(zone!)} to get into.',
          ].join('\n'),
        ),
        isThreeLine: job.tasks.isNotEmpty && zone != null,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space2),
      child: Text(
        text,
        key: const Key('figure-onet-credit'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ?action,
    ],
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(DesignTokens.space4),
    child: Center(child: CircularProgressIndicator()),
  );
}
