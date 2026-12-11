import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/interest_quiz.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/goal_finder/our_check_frame.dart';

/// Who the quiz is answered for.
enum QuizFor {
  me,

  /// Another adult or a teen: "Would they like to …?".
  them,

  /// A child under 13: as [them], and no jobs (plan §13.5).
  child;

  static QuizFor parse(String? value) => switch (value) {
    'them' => them,
    'child' => child,
    _ => me,
  };
}

/// The quick interest quiz, "What do you like doing?" (figure-it-out plan
/// §10.1, FIO-11), at `/figure-it-out/quiz` (`?who=them` or `?who=child`).
///
/// 24 "Would you like to …?" questions on five faces, about five minutes.
/// Labelled "a quick guide, not a test". Scored on the device and never
/// stored or sent. Pops the interest tile ids that fit (or null), so the
/// interview, or a deep dive's "Quick (here)" choice, can use them.
class InterestQuizScreen extends ConsumerStatefulWidget {
  const InterestQuizScreen({super.key, this.who = QuizFor.me});

  final QuizFor who;

  static const title = 'What do you like doing?';

  /// The address, for `context.push<List<String>>(...)`.
  static String route({QuizFor who = QuizFor.me}) => who == QuizFor.me
      ? '/figure-it-out/quiz'
      : '/figure-it-out/quiz?who=${who.name}';

  @override
  ConsumerState<InterestQuizScreen> createState() => _InterestQuizScreenState();
}

class _InterestQuizScreenState extends ConsumerState<InterestQuizScreen> {
  /// -1 before the first question; [quizItems].length once done.
  int _index = -1;
  final Map<String, int> _answers = {};

  bool get _them => widget.who != QuizFor.me;

  void _answer(int? value) => setState(() {
    final item = quizItems[_index];
    if (value == null) {
      _answers.remove(item.id);
    } else {
      _answers[item.id] = value;
    }
    _index++;
  });

  void _speak(String text) => ref.read(preReaderProvider.notifier).speak(text);

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_index < 0) {
      body = _intro(context);
    } else if (_index < quizItems.length) {
      body = _question(context, quizItems[_index]);
    } else {
      body = _QuizResultView(
        result: QuizResult(Map.of(_answers)),
        who: widget.who,
        onAgain: () => setState(() {
          _answers.clear();
          _index = 0;
        }),
      );
    }
    return OurCheckFrame(
      title: InterestQuizScreen.title,
      onBack: _index < 0 ? null : () => setState(() => _index--),
      child: KeyedSubtree(key: ValueKey('quiz-$_index'), child: body),
    );
  }

  Widget _intro(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'A quick guide, not a test',
          key: const Key('quiz-intro'),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        Text(
          _them
              ? '${quizItems.length} short questions, about 5 minutes. For '
                    'each one, pick how much they would like it. There are no '
                    'right answers.'
              : '${quizItems.length} short questions, about 5 minutes. For '
                    'each one, pick how much you would like it. There are no '
                    'right answers.',
        ),
        const SizedBox(height: DesignTokens.space2),
        const Text(
          'The answers stay on this device and are gone when you leave.',
        ),
        const SizedBox(height: DesignTokens.space4),
        FilledButton(
          key: const Key('quiz-start'),
          onPressed: () => setState(() => _index = 0),
          child: const Text('Start'),
        ),
        const OurCheckNote(quizCredit),
      ],
    );
  }

  Widget _question(BuildContext context, QuizItem item) {
    final theme = Theme.of(context);
    final picked = _answers[item.id];
    final spoken = item.spoken(them: _them);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_index + 1} of ${quizItems.length}',
          key: const Key('quiz-progress'),
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        LinearProgressIndicator(value: _index / quizItems.length),
        const SizedBox(height: DesignTokens.space4),
        Row(
          children: [
            Icon(item.icon, size: 48, color: theme.colorScheme.primary),
            const SizedBox(width: DesignTokens.space3),
            Expanded(
              child: Semantics(
                header: true,
                label: spoken,
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _them ? 'Would they like to' : 'Would you like to',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      item.text,
                      key: const Key('quiz-item-text'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              key: const Key('quiz-hear'),
              tooltip: 'Hear it',
              icon: const Icon(Icons.volume_up_rounded),
              onPressed: () => _speak(spoken),
            ),
          ],
        ),
        const SizedBox(height: DesignTokens.space4),
        for (final face in quizFaces)
          Padding(
            padding: const EdgeInsets.only(bottom: DesignTokens.space2),
            child: _FaceButton(
              key: Key('quiz-face-${face.value}'),
              face: face,
              selected: picked == face.value,
              onTap: () => _answer(face.value),
            ),
          ),
        Center(
          child: TextButton(
            key: const Key('quiz-skip'),
            onPressed: () => _answer(null),
            child: const Text('Skip this one'),
          ),
        ),
      ],
    );
  }
}

/// One of the five faces: same size, fixed order, a picture and a word.
class _FaceButton extends StatelessWidget {
  const _FaceButton({
    super.key,
    required this.face,
    required this.selected,
    required this.onTap,
  });

  final QuizFace face;
  final bool selected;
  final VoidCallback onTap;

  static const _icons = {
    1: Icons.sentiment_very_dissatisfied_rounded,
    2: Icons.sentiment_dissatisfied_rounded,
    3: Icons.sentiment_neutral_rounded,
    4: Icons.sentiment_satisfied_rounded,
    5: Icons.sentiment_very_satisfied_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: face.label,
      excludeSemantics: true,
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.space4,
                vertical: DesignTokens.space2,
              ),
              child: Row(
                children: [
                  Icon(_icons[face.value], size: 32),
                  const SizedBox(width: DesignTokens.space3),
                  Expanded(
                    child: Text(face.label, style: theme.textTheme.titleMedium),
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

/// What the answers came to: the areas leaned towards, the interest tiles
/// they fit, and (not for a child) a few jobs. Never a score.
class _QuizResultView extends ConsumerWidget {
  const _QuizResultView({
    required this.result,
    required this.who,
    required this.onAgain,
  });

  final QuizResult result;
  final QuizFor who;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final them = who != QuizFor.me;
    final map = ref.watch(questionMapProvider).valueOrNull;
    final areas = result.topAreas();
    final tiles = map == null ? const <InterestTile>[] : result.tiles(map);
    final words = who == QuizFor.child
        ? null
        : ref.watch(onetJobWordsProvider).valueOrNull;
    final finder = who == QuizFor.child
        ? null
        : ref.watch(jobFinderProvider).valueOrNull;
    final jobs = words == null || finder == null || areas.isEmpty
        ? null
        : result.jobs(words, finder);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          them ? 'What they seem to like' : 'What you seem to like',
          key: const Key('quiz-result-heading'),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        if (areas.isEmpty)
          Text(
            them
                ? 'Nothing stood out this time. That is fine: pick from the '
                      'pictures yourselves instead.'
                : 'Nothing stood out this time. That is fine: pick from the '
                      'pictures yourself instead.',
            key: const Key('quiz-result-nothing'),
          )
        else ...[
          Text(
            'A quick guide from the answers, not a test. You choose what '
            'to do with it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: DesignTokens.space3),
          for (final (i, a) in areas.indexed)
            ListTile(
              key: Key('quiz-area-${a.name}'),
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
              title: Text(a.label),
            ),
          if (jobs != null && jobs.isNotEmpty) ...[
            const SizedBox(height: DesignTokens.space3),
            Text(
              'Jobs that fit these',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final j in jobs)
              Card(
                key: Key('quiz-job-${j.code}'),
                child: ListTile(
                  leading: const Icon(Icons.work_outline_rounded),
                  title: Text(j.title),
                  subtitle: Text(
                    [
                      if (j.tasks.isNotEmpty) j.tasks.first,
                      if (finder!.byCode[j.code]?.zone case final z?)
                        'Takes ${jobZoneInWords(z)} to get into.',
                    ].join('\n'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/taxonomy/occupation/${j.code}'),
                ),
              ),
            OurCheckNote(words!.credit),
          ],
        ],
        const SizedBox(height: DesignTokens.space4),
        if (tiles.isNotEmpty)
          FilledButton(
            key: const Key('quiz-use'),
            onPressed: () => context.canPop()
                ? context.pop<List<String>>([for (final t in tiles) t.id])
                : context.pushReplacement(
                    Uri(
                      path: '/figure-it-out',
                      queryParameters: {
                        'area': [for (final t in tiles) t.id].join(','),
                      },
                    ).toString(),
                  ),
            child: Text(
              'Use these: ${[for (final t in tiles) t.label].join(', ')}',
            ),
          )
        else
          FilledButton(
            key: const Key('quiz-pick-myself'),
            onPressed: () => context.canPop()
                ? context.pop()
                : context.pushReplacement('/figure-it-out'),
            child: const Text('Pick from the pictures'),
          ),
        const SizedBox(height: DesignTokens.space2),
        OutlinedButton(
          key: const Key('quiz-again'),
          onPressed: onAgain,
          child: const Text('Answer again'),
        ),
        const OurCheckNote(quizCredit),
      ],
    );
  }
}
