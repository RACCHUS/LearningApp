import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// "You went to the Interest Profiler. What did you find?" (figure-it-out
/// plan §4.3), on Learn and on the saved plan it came from, once. Tapping it
/// opens "I'm back: what did you find?"; the cross forgets the trip. Shows
/// nothing while `learning.goal_finder` is off, when nothing is pending, or
/// after the visit it was first shown on.
class PendingHandOffNote extends ConsumerWidget {
  const PendingHandOffNote({super.key, this.planId, this.compact = false});

  /// On Your plans: shown only on the plan the trip was made from.
  final String? planId;

  /// A line inside a list row rather than a card.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingHandOffProvider).valueOrNull;
    final dives = ref.watch(deepDiveMapProvider).valueOrNull;
    final handOff = pending == null ? null : dives?.handOff(pending.handOffId);
    if (pending == null ||
        handOff == null ||
        pending.asked ||
        (planId != null && pending.planId != planId)) {
      return const SizedBox.shrink();
    }
    final text = 'You went to ${handOff.name}. What did you find?';
    void open() => context.push(FigureItOutStart.handOffBackRoute);
    Future<void> dismiss() async {
      await ref.read(pendingHandOffStoreProvider).clear();
      ref.read(pendingHandOffRevisionProvider.notifier).state++;
    }

    final theme = Theme.of(context);
    final close = IconButton(
      key: const Key('handoff-note-dismiss'),
      tooltip: 'Dismiss',
      icon: const Icon(Icons.close_rounded),
      onPressed: dismiss,
    );
    if (compact) {
      return Row(
        key: const Key('handoff-note'),
        children: [
          Expanded(
            child: TextButton(
              key: const Key('handoff-note-open'),
              style: TextButton.styleFrom(alignment: Alignment.centerLeft),
              onPressed: open,
              child: Text(text),
            ),
          ),
          close,
        ],
      );
    }
    return Padding(
      key: const Key('handoff-note'),
      padding: const EdgeInsets.only(top: DesignTokens.space4),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.space4,
            DesignTokens.space2,
            DesignTokens.space1,
            DesignTokens.space3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(handOff.picture, style: const TextStyle(fontSize: 24)),
                  const SizedBox(width: DesignTokens.space3),
                  Expanded(
                    child: Text(
                      text,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  close,
                ],
              ),
              FilledButton.tonal(
                key: const Key('handoff-note-open'),
                onPressed: open,
                child: const Text('Pick what I found'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
