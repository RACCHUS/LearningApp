import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// Things you asked for (figure-it-out plan §5.4): a signed-in learner's
/// own Ask us to add this requests and what happened to each, in fixed
/// words. What was made opens from here.
class GoalRequestsScreen extends ConsumerWidget {
  const GoalRequestsScreen({super.key});

  static String _day(DateTime d) => DateFormat('d MMM y').format(d);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final on = ref.watch(goalFinderRequestsEnabledProvider);
    final signedIn = ref.watch(goalRequestHearsBackProvider);
    final requests = ref.watch(myGoalRequestsProvider);
    Widget body;
    if (!on) {
      body = const Center(
        key: Key('goal-requests-off'),
        child: Text('This is not available right now.'),
      );
    } else if (!signedIn) {
      body = const Center(
        key: Key('goal-requests-sign-in'),
        child: Padding(
          padding: EdgeInsets.all(DesignTokens.space4),
          child: Text(
            'Sign in to see what happened to things you asked us to add.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    } else {
      body = requests.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          key: const Key('goal-requests-error'),
          child: TextButton(
            onPressed: () => ref.invalidate(myGoalRequestsProvider),
            child: const Text("Couldn't load them. Try again"),
          ),
        ),
        data: (items) => items.isEmpty
            ? const Center(
                key: Key('goal-requests-empty'),
                child: Padding(
                  padding: EdgeInsets.all(DesignTokens.space4),
                  child: Text(
                    "Nothing yet. When we don't have something, tap Ask us "
                    'to add this.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(DesignTokens.space4),
                children: [
                  for (final r in items)
                    Card(
                      key: Key('goal-request-${r.id}'),
                      margin: const EdgeInsets.only(
                        bottom: DesignTokens.space3,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(DesignTokens.space3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.words,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'You asked on ${_day(r.askedAt)}.',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: DesignTokens.space2),
                            Text(
                              '${r.status.label}. ${r.status.line}',
                              key: Key('goal-request-status-${r.id}'),
                            ),
                            for (final m in r.made)
                              if (m.route case final route?)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.auto_stories_outlined,
                                  ),
                                  title: Text(m.title),
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                  ),
                                  onTap: () => context.push(route),
                                ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Things you asked for')),
      body: body,
    );
  }
}
