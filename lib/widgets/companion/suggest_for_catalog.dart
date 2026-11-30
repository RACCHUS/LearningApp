import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/companion/resource_nominations.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

final resourceNominationApiProvider = Provider<ResourceNominationApi>((ref) => SupabaseResourceNominationApi());

/// Switch `content.resource_nominations` (default OFF), for a learner with
/// an account while outside resources are on. The server checks the same.
final resourceNominationsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(learnerResourcesEnabledProvider) &&
      ref.watch(learnerResourcesUseAccountProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.contentResourceNominations,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

/// The learner's own suggestions for one goal. Empty while switched off.
final myResourceNominationsProvider = FutureProvider.family<List<ResourceNomination>, String>((ref, targetId) async {
  if (!ref.watch(resourceNominationsEnabledProvider)) return const [];
  try {
    return await ref.watch(resourceNominationApiProvider).mine(targetId);
  } catch (_) {
    return const [];
  }
});

/// On a learner's own resource: suggest it for the catalog, or see what
/// became of the suggestion. Only the name, kind, link and cost are sent,
/// and only after the learner confirms. Takes no space when the resource
/// has no link, already came from the catalog, or suggestions are off.
class SuggestForCatalog extends ConsumerWidget {
  const SuggestForCatalog({super.key, required this.resource});

  final LearnerResource resource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = resource.url;
    if (url == null || resource.catalogId != null || !ref.watch(resourceNominationsEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final mine = ref.watch(myResourceNominationsProvider(resource.targetId)).valueOrNull ?? const [];
    final sent = mine.where((n) => n.url == url).firstOrNull;
    final api = ref.read(resourceNominationApiProvider);

    Future<void> run(Future<void> Function() action) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await action();
      } on NominationRefused catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      } catch (_) {
        messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't do that. Check your connection and try again.")),
        );
      }
      ref.invalidate(myResourceNominationsProvider(resource.targetId));
    }

    Future<void> suggest() async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Suggest this for other learners?'),
          content: Text(
            "This sends LearningApp's maintainers the name, kind, link and cost of this resource:\n\n"
            '${resource.title}\n$url\n\n'
            'What you ticked, your outline and what you marked studied are not sent. '
            'If it is accepted, a maintainer writes and reviews an entry before anyone else sees it.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('suggest_catalog_confirm'),
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Send suggestion'),
            ),
          ],
        ),
      );
      if (yes == true) await run(() => api.nominate(resource.id));
    }

    if (sent == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('suggest_catalog'),
          onPressed: suggest,
          icon: const Icon(Icons.outbox_outlined, size: 18),
          label: const Text('Suggest this for other learners'),
        ),
      );
    }
    final note = sent.reviewNote;
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space1),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: DesignTokens.space2,
        children: [
          Text(
            switch (sent.status) {
              NominationStatus.pending => 'Suggested to the maintainers. Waiting for a decision.',
              NominationStatus.accepted =>
                'Your suggestion was accepted. Others see it once a reviewed entry is written.',
              NominationStatus.declined =>
                note == null ? 'Your suggestion was not taken up.' : 'Your suggestion was not taken up: $note',
            },
            key: const Key('suggest_catalog_status'),
            style: muted,
          ),
          TextButton(
            key: const Key('suggest_catalog_withdraw'),
            onPressed: () => run(() => api.withdraw(sent.id)),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
  }
}
