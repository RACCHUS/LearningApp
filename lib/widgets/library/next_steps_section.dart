import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// The "Getting the job" lesson (next-steps plan NS-2). It lives only in the
/// database: its row is published while `learning.job_search_guide` is on and
/// private while it is off (migration 20261213260000), so the server refuses
/// it whatever this entry says.
const jobSearchGuideLessonId = 'a5e00002-0000-4000-8000-000000000001';

/// `learning.job_search_guide`. Default OFF and fails closed: the entry is
/// hidden until the public snapshot says the switch is on.
final jobSearchGuideEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningJobSearchGuide,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Library → Discover → **Next steps** (docs/ui/library.md). What comes after
/// studying: each entry shows only while its own switch is on, and the whole
/// section is hidden when none is.
class NextStepsSection extends ConsumerWidget {
  const NextStepsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = <Widget>[
      if (ref.watch(schoolsProgramsEnabledProvider))
        ListTile(
          key: const Key('library-next-steps-schools-programs'),
          leading: const Text('🏫', style: TextStyle(fontSize: 20)),
          title: const Text(PathwayTexts.schoolsTitle),
          subtitle: const Text(PathwayTexts.schoolsEntrySubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/schools-programs'),
        ),
      if (ref.watch(pathwayDirectoryEnabledProvider))
        ListTile(
          key: const Key('library-next-steps-paying-for-school'),
          leading: const Text('💵', style: TextStyle(fontSize: 20)),
          title: const Text(PathwayTexts.payingTitle),
          subtitle: Text(
            ref.watch(stateDirectoryEnabledProvider)
                ? PathwayTexts.payingEntrySubtitleStates
                : PathwayTexts.payingEntrySubtitle,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/paying-for-school'),
        ),
      if (ref.watch(pathwayDirectoryEnabledProvider))
        ListTile(
          key: const Key('library-next-steps-training'),
          leading: const Text('🛠️', style: TextStyle(fontSize: 20)),
          title: const Text(PathwayTexts.trainingTitle),
          subtitle: const Text(PathwayTexts.trainingEntrySubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/training-apprenticeships'),
        ),
      if (ref.watch(jobSearchGuideEnabledProvider))
        ListTile(
          key: const Key('library-next-steps-job-search-guide'),
          leading: const Text('💼', style: TextStyle(fontSize: 20)),
          title: const Text('Getting the job'),
          subtitle: const Text(
            'Job-search tips with the evidence behind them, interview practice and how to spot scams.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/lesson/$jobSearchGuideLessonId'),
        ),
    ];
    if (entries.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      key: const Key('library-next-steps'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: DesignTokens.space2),
          child: Text(
            'Next steps',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        ...entries,
        const SizedBox(height: DesignTokens.space5),
      ],
    );
  }
}
