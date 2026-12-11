import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_strategy_provider.dart';
import 'package:learning_pwa/providers/next_action_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/services/next_action_engine.dart';
import 'package:learning_pwa/services/return_catch_up_policy.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/companion/outside_study_widgets.dart';
import 'package:learning_pwa/widgets/account_actions.dart';
import 'package:learning_pwa/widgets/app_shell.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/learn/context_switcher.dart';
import 'package:learning_pwa/widgets/learn/continue_card.dart';
import 'package:learning_pwa/widgets/learn/learning_approach_selector.dart';
import 'package:learning_pwa/widgets/goal_finder/pending_hand_off_note.dart';
import 'package:learning_pwa/widgets/learn/review_prompt.dart';
import 'package:learning_pwa/widgets/learn/suggestion_line.dart';
import 'package:learning_pwa/widgets/learn/zero_state.dart';
import 'package:learning_pwa/widgets/literacy/pwa_audio_unlock_banner.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';

/// Doing, not managing. One primary action, one secondary, and a review prompt
/// only when there is something to review.
class LearnScreen extends ConsumerWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // One-time, idempotent backfill of contexts for pre-existing learners.
    ref.watch(learningBootstrapProvider);

    final contextsState = ref.watch(learningContextsProvider);
    final action = ref.watch(nextActionProvider);
    final engine = ref.watch(nextActionEngineProvider);
    final presentation = ref
        .watch(resolvedActionPresentationProvider)
        .valueOrNull;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: DesignTokens.space4,
        title: ContextSwitcher(state: contextsState),
        actions: const [AccountActions(), HelpAction()],
      ),
      // The viewport height lets the zero state centre itself on tablets and
      // desktops (docs/ui/learn.md §5.1A).
      body: LayoutBuilder(
        builder: (context, viewport) => RefreshIndicator(
          onRefresh: () async {
            await ref.read(learningContextsProvider.notifier).load();
            ref.invalidate(learnSuggestionsProvider);
            ref.invalidate(nextActionProvider);
            ref.invalidate(activeFastPlanProvider);
            ref.invalidate(resolvedActionPresentationProvider);
          },
          child: ListView(
            children: [
              // Tap to hear (§5.1E), above the Continue card only. On the
              // zero state the reading card's speaker does this job.
              if (action.valueOrNull case final next?
                  when next is! ChooseSomething)
                const PwaAudioUnlockBanner(),
              const _SuggestionsRefresher(),
              LearnColumn(
                child: action.when(
                  loading: () => const _LearnLoading(),
                  error: (e, _) => _LearnError(
                    onRetry: () => ref.invalidate(nextActionProvider),
                  ),
                  data: (next) => _LearnBody(
                    action: next,
                    zeroStateMinHeight: _zeroStateMinHeight(context, viewport),
                    secondaryFastAction: presentation?.secondaryFastAction,
                    secondaryFastRationale:
                        presentation?.secondaryFastRationale,
                    showReviewPrompt: engine.showSecondaryReviewPrompt(
                      next,
                      ref.watch(activeDueCountProvider).valueOrNull ?? 0,
                    ),
                    dueCount:
                        ref.watch(activeDueCountProvider).valueOrNull ?? 0,
                    catchUp: ref.watch(activeCatchUpProvider).valueOrNull,
                    suggestion: engine.suggestionLine(
                      next,
                      ref.watch(learnSuggestionsProvider).valueOrNull ??
                          const [],
                      activeContext: contextsState.active,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Phones keep the zero state at the top; wider screens give it the
  /// visible height minus [LearnColumn]'s vertical padding.
  static double _zeroStateMinHeight(
    BuildContext context,
    BoxConstraints viewport,
  ) {
    if (MediaQuery.sizeOf(context).width < DesignTokens.breakpointMobile ||
        !viewport.hasBoundedHeight) {
      return 0;
    }
    final height = viewport.maxHeight - 2 * DesignTokens.space5;
    return height > 0 ? height : 0;
  }
}

class _LearnBody extends StatelessWidget {
  final NextAction action;
  final double zeroStateMinHeight;
  final StartActivity? secondaryFastAction;
  final String? secondaryFastRationale;
  final bool showReviewPrompt;
  final int dueCount;

  /// The short batch after a break (§5.2.2), or null.
  final CatchUpPlan? catchUp;

  /// Something a person in People suggested, shown as one quiet line.
  final AssignedItem? suggestion;

  const _LearnBody({
    required this.action,
    this.zeroStateMinHeight = 0,
    this.secondaryFastAction,
    this.secondaryFastRationale,
    required this.showReviewPrompt,
    required this.dueCount,
    this.catchUp,
    this.suggestion,
  });

  @override
  Widget build(BuildContext context) {
    if (action is ChooseSomething) {
      final zero = LearnZeroState(
        catalogEmpty: (action as ChooseSomething).catalogEmpty,
        minHeight: zeroStateMinHeight,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (suggestion != null) ...[
            SuggestionLine(item: suggestion!),
            const SizedBox(height: DesignTokens.space5),
          ],
          zero,
          // Back from a Help me figure it out hand-off (FIO-4), once.
          const PendingHandOffNote(),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LearningApproachSelector(),
        const SizedBox(height: DesignTokens.space3),
        ContinueCard(action: action),
        if (suggestion != null) ...[
          const SizedBox(height: DesignTokens.space5),
          SuggestionLine(item: suggestion!),
        ],
        const OutsideStepCard(),
        const PendingHandOffNote(),
        if (secondaryFastAction != null) ...[
          const SizedBox(height: DesignTokens.space4),
          SecondaryFastRecommendationCard(
            secondaryAction: secondaryFastAction!,
            rationale: secondaryFastRationale,
          ),
        ],
        if (showReviewPrompt) ...[
          const SizedBox(height: DesignTokens.space5),
          const Divider(height: 1),
          const SizedBox(height: DesignTokens.space5),
          ReviewPrompt(dueCount: dueCount, catchUp: catchUp),
        ],
        // One compact row, last, so the reading path stays findable after a
        // learner has started something else (docs/ui/learn.md §5.1B).
        const SizedBox(height: DesignTokens.space6),
        const PreReaderEntryBanner(compact: true),
      ],
    );
  }
}

class _LearnLoading extends StatelessWidget {
  const _LearnLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: DesignTokens.space7),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _LearnError extends StatelessWidget {
  final VoidCallback onRetry;
  const _LearnError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Could not work out what to do next.',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: DesignTokens.space2),
          Text(
            'Your learning is safe. This is usually a connection problem.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: DesignTokens.space4),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ),
          const SizedBox(height: DesignTokens.space3),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => context.go('/library'),
              child: const Text('Go to Library'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper used by widgets that need the active context label.
String contextLabelOf(LearningContext? context) => context?.label ?? 'Learn';

/// Reloads People suggestions each time Learn appears, so one made while the
/// app was open shows up without a pull to refresh. Does nothing while
/// `people.assignments_in_learn` is off.
class _SuggestionsRefresher extends ConsumerStatefulWidget {
  const _SuggestionsRefresher();

  @override
  ConsumerState<_SuggestionsRefresher> createState() =>
      _SuggestionsRefresherState();
}

class _SuggestionsRefresherState extends ConsumerState<_SuggestionsRefresher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(peopleSuggestionsInLearnEnabledProvider)) {
        ref.invalidate(learnSuggestionsProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
