import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/companion/best_free_ways.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/providers/best_free_ways_provider.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/companion/ways_to_study_card.dart'
    show useCatalogResource;

/// "Best free ways to learn this" (figure-it-out plan §6, FIO-9): the first
/// thing on a goal page while `content.free_first_ranking` is on. Our own
/// lessons are one entry, and **Start Learning** is that entry's button.
///
/// [onStart] starts or tracks the goal here, as the goal page's own button
/// does; [hasOurLessons] says whether LearningApp has lessons for the goal
/// at all, so our entry still shows (unscored) when the Coverage Matrix
/// can't be read.
class BestFreeWaysCard extends ConsumerWidget {
  const BestFreeWaysCard({
    super.key,
    required this.goal,
    required this.onStart,
    required this.hasOurLessons,
  });

  final GoalRef goal;
  final VoidCallback onStart;
  final bool hasOurLessons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(bestFreeWaysProvider(goal)).valueOrNull;
    if (list == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final ways = list.ways;
    final oursUnscored = hasOurLessons && !ways.any((w) => w.ours);
    final nodes = ref
        .watch(targetCurriculumNodesProvider(goal.targetVersionId))
        .valueOrNull;
    final outline = nodes == null ? null : ResourceOutline.fromNodes(nodes);

    return Card(
      key: const Key('best_free_ways_card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Best free ways to learn this',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: DesignTokens.space1),
            Text(
              'Free ways only. Ours are listed on the same measures as the '
              'rest, and nobody pays to be here.',
              style: muted,
            ),
            if (ways.isEmpty && !oursUnscored)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space3),
                child: Text(
                  "We haven't found a free way to learn this yet.",
                  key: const Key('best_free_ways_none'),
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else if (list.weak)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space2),
                child: Text(
                  'Nothing free covers most of this yet.',
                  key: const Key('best_free_ways_weak'),
                  style: muted,
                ),
              ),
            for (final (i, w) in ways.indexed)
              _WayRow(
                way: w,
                best: i == 0,
                goal: goal,
                outline: outline,
                onStart: onStart,
              ),
            if (oursUnscored)
              _OursUnscored(onStart: onStart, first: ways.isEmpty),
          ],
        ),
      ),
    );
  }
}

class _WayRow extends ConsumerWidget {
  const _WayRow({
    required this.way,
    required this.best,
    required this.goal,
    required this.outline,
    required this.onStart,
  });

  final FreeWay way;
  final bool best;
  final GoalRef goal;
  final ResourceOutline? outline;
  final VoidCallback onStart;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    var ok = false;
    try {
      ok = await ref.read(externalLinkLauncherProvider)(Uri.parse(way.url!));
    } catch (_) {}
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Couldn't open the link.")));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final id = way.id;
    final r = way.resource;
    final m = way.map;
    final mine =
        ref.watch(learnerResourcesProvider(goal.targetId)).valueOrNull ??
        const <LearnerResource>[];
    final added =
        r != null &&
        mine.any(
          (x) => x.catalogId == r.id || (x.url != null && x.url == r.url),
        );
    final canSave = ref.watch(learnerResourcesEnabledProvider);
    return Padding(
      key: Key('best_way_$id'),
      padding: const EdgeInsets.only(top: DesignTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (best)
            Text(
              'Best free way',
              key: const Key('best_way_first'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          Text(
            way.ours ? way.title : '${way.title} · ${way.publisher}',
            style: theme.textTheme.titleSmall,
          ),
          Text(
            way.reasons.join(' · '),
            key: Key('best_way_reasons_$id'),
            style: theme.textTheme.bodyMedium,
          ),
          Text(way.checkedLine, style: muted),
          Wrap(
            spacing: DesignTokens.space2,
            children: [
              if (way.ours)
                best
                    ? FilledButton.icon(
                        key: const Key('best_way_start'),
                        onPressed: onStart,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Start Learning'),
                      )
                    : OutlinedButton.icon(
                        key: const Key('best_way_start'),
                        onPressed: onStart,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Start Learning'),
                      ),
              if (!way.ours && way.url != null)
                TextButton.icon(
                  key: Key('best_way_open_$id'),
                  onPressed: () => _open(context, ref),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Open (leaves LearningApp)'),
                ),
              if (r != null && m != null && added)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: DesignTokens.space2,
                  ),
                  child: Text(
                    'In your list',
                    key: Key('best_way_added_$id'),
                    style: muted,
                  ),
                )
              else if (r != null && m != null && canSave && outline != null)
                OutlinedButton.icon(
                  key: Key('best_way_use_$id'),
                  onPressed: () => useCatalogResource(
                    context,
                    ref,
                    goal: goal,
                    outline: outline!,
                    resource: r,
                    map: m,
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Use this'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Our lessons when the Coverage Matrix can't be read: listed last, with no
/// score, rather than left out.
class _OursUnscored extends StatelessWidget {
  const _OursUnscored({required this.onStart, required this.first});

  final VoidCallback onStart;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: const Key('best_way_ours_unscored'),
      padding: const EdgeInsets.only(top: DesignTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('LearningApp lessons', style: theme.textTheme.titleSmall),
          Text(
            "free · no sign-in · how much they cover isn't known right now",
            style: theme.textTheme.bodyMedium,
          ),
          first
              ? FilledButton.icon(
                  key: const Key('best_way_start'),
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Start Learning'),
                )
              : OutlinedButton.icon(
                  key: const Key('best_way_start'),
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Start Learning'),
                ),
        ],
      ),
    );
  }
}
