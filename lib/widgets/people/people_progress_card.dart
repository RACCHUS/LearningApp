import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';

/// The People section in Progress (owner decision 11): one line about who
/// sees your progress and whom you help, opening `/progress/people`. Hidden
/// while `people.manager_mode` is off. Never a badge or a count on the tab.
class PeopleProgressCard extends ConsumerWidget {
  const PeopleProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A child's profile shares only with their parent, who sees it from their
    // own account (plan CP-1 §3).
    if (!ref.watch(peopleFeatureEnabledProvider) ||
        ref.watch(isChildProfileProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final String subtitle;
    if (!ref.watch(peopleAccountReadyProvider)) {
      subtitle = 'Sign in to share your learning with people you know.';
    } else {
      final o = ref.watch(peopleOverviewProvider).valueOrNull;
      if (o == null || o.groups.isEmpty) {
        subtitle = 'Learn with people you know: family, friends, a tutor.';
      } else {
        final seeing = {
          for (final g in o.groups)
            for (final m in g.seeingMe) m.displayName,
        }.toList();
        final helping = {for (final p in o.peopleIHelp) p.member.displayName}.toList();
        subtitle = [
          seeing.isEmpty ? 'Your progress is not shared' : 'Shared with ${seeing.join(', ')}',
          if (helping.isNotEmpty) 'You help ${helping.join(', ')}',
        ].join(' · ');
      }
    }
    return Card(
      key: const ValueKey('progress-people-card'),
      child: ListTile(
        leading: const Icon(Icons.people_outline),
        title: Text('People', style: theme.textTheme.titleMedium),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/progress/people'),
      ),
    );
  }
}
