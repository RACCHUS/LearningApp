import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/topic_directory.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/topic_directory_provider.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/content/freshness_label.dart';
import 'package:learning_pwa/widgets/goal_finder/ask_us_to_add_this.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// One topic of the directory (figure-it-out plan §7, FIO-10): what it is,
/// its official credential, the best free ways to learn it and anything of
/// ours. An entry shows even when we have nothing for it. Behind
/// `learning.goal_finder`; reached from the plan card of an adult's plan,
/// never a child's (outside links).
class TopicScreen extends ConsumerWidget {
  const TopicScreen({super.key, required this.topicId});

  final String topicId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(goalFinderEnabledProvider);
    final directory = on ? ref.watch(topicDirectoryProvider) : null;
    final entry = directory?.valueOrNull?.byId[topicId];

    final Widget body;
    if (!on) {
      body = _Message(
        text: 'This page is not available right now.',
        action: TextButton(
          onPressed: () => context.go('/library'),
          child: const Text('Browse Library →'),
        ),
      );
    } else if (directory!.isLoading) {
      body = const Padding(
        padding: EdgeInsets.all(DesignTokens.space5),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (entry == null) {
      body = _Message(
        text: "We couldn't find this topic.",
        action: FilledButton(
          key: const Key('topic-figure-it-out'),
          onPressed: () => context.push('/figure-it-out'),
          child: const Text('Help me figure it out'),
        ),
      );
    } else {
      body = _TopicBody(entry: entry, directory: directory.requireValue);
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('topic-back'),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/library'),
        ),
        title: Text(entry?.name ?? 'Topic'),
        actions: const [HelpAction()],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(DesignTokens.space4),
              children: [body],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopicBody extends ConsumerWidget {
  const _TopicBody({required this.entry, required this.directory});

  final DirectoryEntry entry;
  final TopicDirectory directory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final goalAsync = entry.goalSlug == null
        ? null
        : ref.watch(goalBySlugProvider(entry.goalSlug!));
    final goal = goalAsync?.valueOrNull;
    // Ours only once it is really there: a goal that isn't in the catalog
    // yet (not imported, or not public) counts as nothing of ours.
    final oursHere = entry.route != null || goal != null;
    final oursLoading = goalAsync?.isLoading ?? false;
    final cred = entry.credential;
    final next = directory.next(entry);
    final labelsOn = ref.watch(contentFreshnessLabelsEnabledProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Text(entry.picture, style: const TextStyle(fontSize: 32)),
            ),
            const SizedBox(width: DesignTokens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    key: const Key('topic-name'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(entry.kindLabel, key: const Key('topic-kind')),
                ],
              ),
            ),
          ],
        ),
        if (entry.alsoCalled.isNotEmpty) ...[
          const SizedBox(height: DesignTokens.space2),
          Text(
            'Also called ${entry.alsoCalled.join(', ')}',
            key: const Key('topic-also-called'),
            style: muted,
          ),
        ],
        const SizedBox(height: DesignTokens.space4),
        _Label('Official credential'),
        if (cred == null)
          const Text('No official credential.', key: Key('topic-no-credential'))
        else ...[
          Text(
            '${cred.name}, from ${cred.issuer}',
            key: const Key('topic-credential'),
          ),
          if (cred.url != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('topic-credential-open'),
                onPressed: () => _open(context, ref, cred.url!),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Official page (leaves LearningApp)'),
              ),
            ),
        ],
        if (oursHere) ...[
          const SizedBox(height: DesignTokens.space4),
          _Label('In LearningApp'),
          if (entry.route != null)
            _OursTile(
              key: const Key('topic-ours-page'),
              title: entry.routeTitle ?? entry.name,
              onTap: () => context.push(entry.route!),
            )
          else if (goal != null)
            _OursTile(
              key: const Key('topic-ours-goal'),
              title: goal.title,
              onTap: () => context.push('/target/${goal.id}'),
            ),
        ],
        const SizedBox(height: DesignTokens.space4),
        _Label('Best free ways to learn this'),
        if (entry.freeWays.isEmpty)
          const Text(
            "We don't know a good free way to learn this yet.",
            key: Key('topic-no-free-way'),
          )
        else
          for (final (i, w) in entry.freeWays.indexed)
            Padding(
              key: Key('topic-way-$i'),
              padding: const EdgeInsets.only(top: DesignTokens.space3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${w.title} · ${w.source.publisher}',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(w.signup ? 'Free, with a free account.' : 'Free.'),
                  Text(
                    'Not affiliated with ${w.source.publisher}.',
                    style: muted,
                  ),
                  TextButton.icon(
                    key: Key('topic-way-open-$i'),
                    onPressed: () => _open(context, ref, w.url),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Open (leaves LearningApp)'),
                  ),
                ],
              ),
            ),
        // Ask us to add this (FIO-6; only with content.goal_finder_requests
        // on): asked by the topic's name, so the same topic searched in the
        // interview counts once on the review list.
        if (!oursHere && !oursLoading) ...[
          const SizedBox(height: DesignTokens.space3),
          GoalRequestSection(
            need: GoalNeed.search(
              entry.name,
              path: goalRequestPath(['topic page', entry.name]),
            ),
            askable: true,
          ),
        ],
        if (next.isNotEmpty) ...[
          const SizedBox(height: DesignTokens.space4),
          _Label('What usually comes next'),
          for (final n in next)
            ListTile(
              key: Key('topic-next-${n.id}'),
              contentPadding: EdgeInsets.zero,
              leading: ExcludeSemantics(
                child: Text(n.picture, style: const TextStyle(fontSize: 24)),
              ),
              title: Text(n.name),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(topicRoute(n.id)),
            ),
        ],
        if (labelsOn) ...[
          const SizedBox(height: DesignTokens.space3),
          FreshnessLabel(
            freshness: topicFreshness(entry, ref.watch(freshnessTodayProvider)),
          ),
        ],
      ],
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Uri url) async {
    var ok = false;
    try {
      ok = await ref.read(externalLinkLauncherProvider)(url);
    } catch (_) {}
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Couldn't open the link.")));
    }
  }
}

/// The entry's freshness label: checked on, by whom and against what, and
/// when it's due again (plan §11).
ContentFreshness topicFreshness(DirectoryEntry e, DateTime today) {
  final against = e.freeWays.isNotEmpty
      ? FreshnessSource(
          title: e.freeWays.first.title,
          url: e.freeWays.first.url,
        )
      : FreshnessSource(
          title: e.credential?.name ?? e.name,
          url: e.credential?.url,
        );
  return ContentFreshness(
    status: ContentFreshness.statusFor(
      today: today,
      checkedAt: e.checkedOn,
      result: 'confirmed',
      checkBy: e.checkBy,
    ),
    checkBy: e.checkBy,
    lastCheck: FreshnessCheck(
      checkedAt: e.checkedOn,
      checkerKind: e.checkedBy,
      checkerLabel: switch (e.checkedBy) {
        'person' => 'Person',
        'automatic' => 'Automatic check',
        _ => 'AI assistant',
      },
      result: 'confirmed',
      sources: [against],
    ),
  );
}

class _OursTile extends StatelessWidget {
  const _OursTile({super.key, required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      leading: const Icon(Icons.school_outlined),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: DesignTokens.space1),
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action});

  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: DesignTokens.space3),
      action,
    ],
  );
}
