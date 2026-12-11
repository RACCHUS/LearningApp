import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/models/learning_support/external_companion.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/companion/ways_to_study_card.dart';

/// Things you asked for (§5.4), for signed-in learners.
const goalRequestsRoute = '/settings/asked-for';

/// **Ask us to add this** (figure-it-out plan §5.4, FIO-6). Sends only the
/// need's words and path, after saying so. While
/// `content.goal_finder_requests` is off it shows nothing at all: no
/// greyed-out button, since `learning.goal_finder` is already on and a dead
/// control would reach every learner.
class AskUsToAddThis extends ConsumerStatefulWidget {
  const AskUsToAddThis({super.key, required this.need});

  final GoalNeed need;

  @override
  ConsumerState<AskUsToAddThis> createState() => _AskUsToAddThisState();
}

class _AskUsToAddThisState extends ConsumerState<AskUsToAddThis> {
  bool _busy = false;

  Future<void> _ask() async {
    final need = widget.need;
    final hearsBack = ref.read(goalRequestHearsBackProvider);
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ask us to add this?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('We keep only these words: "${need.words}"'),
            const SizedBox(height: DesignTokens.space2),
            Text('And where you asked from: ${need.path}'),
            const SizedBox(height: DesignTokens.space2),
            const Text('Nothing else about you.'),
            if (hearsBack) ...[
              const SizedBox(height: DesignTokens.space2),
              const Text(
                "We'll tell you here when it's added, in Things you asked for.",
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('ask-us-send'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await ref.read(goalRequestServiceProvider).ask(need);
    if (outcome == GoalRequestOutcome.sent ||
        outcome == GoalRequestOutcome.alreadySent) {
      await ref.read(goalRequestStoreProvider).rememberAsked(need.id);
      ref.read(goalRequestRevisionProvider.notifier).state++;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    messenger?.showSnackBar(
      SnackBar(
        key: const Key('ask-us-result'),
        content: Text(switch (outcome) {
          GoalRequestOutcome.sent => "Thanks. It's on our list.",
          GoalRequestOutcome.alreadySent =>
            "You already asked for this. It's on our list.",
          GoalRequestOutcome.rateLimited =>
            'Too many requests today. Try again tomorrow.',
          GoalRequestOutcome.off => 'Not available yet.',
          GoalRequestOutcome.failed => "Couldn't send it. Try again.",
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(goalFinderRequestsEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final need = widget.need;
    if (!need.sendable) return const SizedBox.shrink();
    final asked =
        ref
            .watch(goalRequestsAskedHereProvider)
            .valueOrNull
            ?.contains(need.id) ??
        false;
    if (asked) {
      final hearsBack = ref.watch(goalRequestHearsBackProvider);
      return Row(
        key: const Key('ask-us-asked'),
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: DesignTokens.space2),
          Expanded(
            child: Text(
              hearsBack
                  ? "You asked us to add this. We'll tell you when it's here."
                  : 'You asked us to add this.',
            ),
          ),
          if (hearsBack)
            TextButton(
              key: const Key('ask-us-see-asked'),
              onPressed: () => context.push(goalRequestsRoute),
              child: const Text('Things you asked for'),
            ),
        ],
      );
    }
    return OutlinedButton.icon(
      key: const Key('ask-us-button'),
      onPressed: _busy ? null : _ask,
      icon: const Icon(Icons.add_comment_outlined),
      label: const Text('Ask us to add this'),
    );
  }
}

/// §5.3: what was made or brought in since someone asked, shown on the
/// page the need came from. Nothing while the switch is off or when there
/// is nothing. An outside resource shows only when it is in the reviewed
/// catalog that ships with the app, approved and free; never for a child.
class MadeForThis extends ConsumerWidget {
  const MadeForThis({super.key, required this.need, this.forChild = false});

  final GoalNeed need;
  final bool forChild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(goalFinderRequestsEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final links =
        ref.watch(goalMadeForProvider(need)).valueOrNull ??
        const <GoalMadeLink>[];
    final hasResource = links.any((l) => l.kind == 'resource');
    final catalog = hasResource && !forChild
        ? ref.watch(resourceCatalogProvider).valueOrNull
        : null;
    final rows = <Widget>[];
    for (final l in links) {
      final route = l.route;
      if (route != null) {
        rows.add(
          ListTile(
            key: Key('made-for-${l.ref}'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.auto_stories_outlined),
            title: Text(l.title),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(route),
          ),
        );
        continue;
      }
      final r = catalog?.resources.where((r) => r.id == l.ref).firstOrNull;
      if (r == null ||
          !r.approved ||
          r.url == null ||
          r.access == ExternalAccess.paid) {
        continue;
      }
      rows.add(
        ListTile(
          key: Key('made-for-${l.ref}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.open_in_new),
          title: Text('${r.title} from ${r.publisher}'),
          subtitle: const Text('Open (leaves LearningApp)'),
          onTap: () async {
            var ok = false;
            try {
              ok = await ref.read(externalLinkLauncherProvider)(
                Uri.parse(r.url!),
              );
            } catch (_) {}
            if (!ok && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Couldn't open the link.")),
              );
            }
          },
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      key: const Key('made-for-this'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Added since someone asked',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        ...rows,
      ],
    );
  }
}

/// For pages outside the interview (job page, field sheet, goal page):
/// what was made for this, then **Ask us to add this** when [askable].
/// Nothing at all while the switch is off, so today's pages stay as they
/// are.
/// Once something was made for a need, the page shows it instead of
/// offering to ask again (the request has been answered).
bool _madeSomething(WidgetRef ref, GoalNeed need) =>
    (ref.watch(goalMadeForProvider(need)).valueOrNull ?? const []).isNotEmpty;

class GoalRequestSection extends ConsumerWidget {
  const GoalRequestSection({
    super.key,
    required this.need,
    required this.askable,
  });

  final GoalNeed need;
  final bool askable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(goalFinderRequestsEnabledProvider)) {
      return const SizedBox.shrink();
    }
    return Padding(
      key: const Key('goal-request-section'),
      padding: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MadeForThis(need: need),
          if (askable && !_madeSomething(ref, need)) ...[
            Text(
              "Nothing to study for this here yet? Tell us, and we'll look "
              'for a good free way or make one.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: DesignTokens.space2),
            AskUsToAddThis(need: need),
          ],
        ],
      ),
    );
  }
}

/// On the plan card: what was made for these answers (§5.3), and on the
/// "nothing good and free yet" ending, **Ask us to add this** (§5.2, §5.4).
/// With the switch off it shows nothing.
class PlanCardRequest extends ConsumerWidget {
  const PlanCardRequest({
    super.key,
    required this.need,
    required this.noLessons,
    required this.forChild,
  });

  final GoalNeed? need;
  final bool noLessons;
  final bool forChild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final need = this.need;
    if (need == null) return const SizedBox.shrink();
    return Column(
      key: const Key('figure-plan-request'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MadeForThis(need: need, forChild: forChild),
        if (noLessons && !_madeSomething(ref, need)) ...[
          const SizedBox(height: DesignTokens.space2),
          AskUsToAddThis(need: need),
        ],
      ],
    );
  }
}
