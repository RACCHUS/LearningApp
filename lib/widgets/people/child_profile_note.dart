import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// On a child's profile (plan CP-1 §6): who this is, that a parent can see
/// their progress, and the way back to a parent's account. There is no other
/// way out: a parent signs in with their own account.
class ChildProfileNote extends ConsumerWidget {
  const ChildProfileNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(myChildStatusProvider).valueOrNull;
    if (status == null || !status.isChild) return const SizedBox.shrink();
    final name = status.displayName ?? '';
    return Card(
      key: const ValueKey('child-profile-note'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name.isEmpty ? "This is a child's profile." : "This is $name's profile.",
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: DesignTokens.space1),
            const Text('A parent can see your progress.'),
            const SizedBox(height: DesignTokens.space3),
            OutlinedButton.icon(
              key: const ValueKey('child-parent-signs-in'),
              onPressed: () => context.push('/login'),
              icon: const Icon(Icons.login),
              label: const Text('A parent signs in'),
            ),
          ],
        ),
      ),
    );
  }
}
