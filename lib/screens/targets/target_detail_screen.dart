import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/learning_context.dart';
import '../../providers/learning_context_provider.dart';
import '../../providers/goal_finder/goal_finder_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/learning_target.dart';
import '../../models/goal_finder/figure_it_out_start.dart';
import '../../models/goal_finder/goal_request.dart';
import '../../widgets/goal_finder/ask_us_to_add_this.dart';
import '../../providers/learning_target_provider.dart';
import '../../providers/verified_destinations_provider.dart';
import '../../providers/version_governance_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/analytics/official_link.dart';
import '../../widgets/governance/target_version_migration_dialog.dart';
import '../../widgets/targets/target_readiness_card.dart';
import '../../widgets/companion/learner_resources_card.dart';
import '../../widgets/companion/ways_to_study_card.dart';
import '../../widgets/companion/best_free_ways_card.dart';
import '../../providers/best_free_ways_provider.dart';
import '../../widgets/targets/objective_readiness_card.dart';
import '../../widgets/targets/target_coverage_card.dart';
import '../../widgets/targets/exam_preparation_overview_card.dart';
import '../../widgets/targets/diagnostic_launch_banner.dart';
import '../../widgets/targets/simulation_exam_launch_card.dart';
import '../../widgets/targets/pathway_preparation_goal_card.dart';
import '../../widgets/targets/readiness_checklists_card.dart';
import '../../widgets/taxonomy/career_crosswalk_sheet.dart';
import '../../widgets/library/quick_overview_entry.dart';
import '../governance/version_staging_dashboard_screen.dart';
import '../../models/content/content_freshness.dart';
import '../../widgets/content/freshness_label.dart';

class TargetDetailScreen extends ConsumerWidget {
  final String targetId;

  const TargetDetailScreen({super.key, required this.targetId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetAsync = ref.watch(targetDetailProvider(targetId));
    final versionAsync = ref.watch(targetVersionProvider(targetId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Target Details'),
      ),
      body: targetAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text('Failed to load target: $err'),
        ),
        data: (target) {
          if (target == null) {
            return const Center(child: Text('Target not found'));
          }

          final currentAuth = ref.watch(authProvider);
          final viewerOwnsGoal = currentAuth is AuthSuccess &&
              currentAuth.user.id == target.createdBy;
          final contentIds =
              ref.watch(targetIdsWithContentProvider).valueOrNull;
          final hasNoLessons = !viewerOwnsGoal &&
              contentIds != null &&
              !contentIds.contains(target.id);

          Future<void> start() async {
            final version = versionAsync.valueOrNull;
            final userId = ref.read(learnerIdProvider);

            // Switch or create active LearningContext
            await ref.read(learningContextsProvider.notifier).createOrSwitch(
                  userId: userId,
                  label: target.title,
                  rootType: ContextRootType.target,
                  rootId: target.id,
                  emoji: target.emoji,
                  targetVersionId: version?.id,
                );

            if (context.mounted) {
              context.go('/learn');
            }
          }

          // Best free ways first (FIO-9, content.free_first_ranking): the
          // ranked list replaces Start Learning, which becomes our entry's
          // button. Off: the button, and "Other ways to study this" below.
          final rankedVersion = ref.watch(freeFirstRankingEnabledProvider)
              ? versionAsync.valueOrNull
              : null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header badge row
                Row(
                  children: [
                    if (target.emoji != null) ...[
                      Text(target.emoji!, style: const TextStyle(fontSize: 32)),
                      const SizedBox(width: DesignTokens.space3),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: DesignTokens.space2,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              target.targetType.displayName,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: DesignTokens.space1),
                          Text(
                            target.title,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DesignTokens.space3),

                const SizedBox(height: DesignTokens.space2),
                Row(
                  children: [
                    Icon(target.isOfficial
                        ? Icons.verified_outlined
                        : target.reviewStatus == TargetReviewStatus.approved
                            ? Icons.fact_check_outlined
                            : Icons.person_outline,
                      size: 16,
                      color: theme.colorScheme.primary),
                    const SizedBox(width: DesignTokens.space1),
                    Text(target.sourceLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
                if (viewerOwnsGoal)
                  ref.watch(reviewedIssuerForGoalProvider(target.id)).when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (issuer) => issuer == null
                        ? const SizedBox.shrink()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildIssuerSourceCard(context, issuer),
                              if (issuer.destinationType == 'professional_license')
                                Padding(
                                  padding: const EdgeInsets.only(top: DesignTokens.space2),
                                  child: PathwayPreparationGoalCard(
                                    targetId: target.id,
                                    destination: issuer,
                                  ),
                                ),
                            ],
                          ),
                  ),
                if (ref.watch(authProvider) is AuthSuccess &&
                    (ref.watch(authProvider) as AuthSuccess).user.id ==
                        target.createdBy &&
                    !target.isOfficial &&
                    (target.reviewStatus == TargetReviewStatus.unreviewed ||
                        target.reviewStatus == TargetReviewStatus.rejected))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('request-community-review'),
                      onPressed: () async {
                        final ok = await ref
                            .read(learningTargetServiceProvider)
                            .requestCommunityReview(target.id);
                        ref.invalidate(targetDetailProvider(target.id));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(ok
                              ? 'Submitted for community catalog review. '
                                  'Your goal remains private until approved.'
                              : 'Could not submit your goal for review.'),
                        ));
                      },
                      icon: const Icon(Icons.rate_review_outlined),
                      label: const Text('Submit for community review'),
                    ),
                  ),
                const SizedBox(height: DesignTokens.space1),

                // Subtitle metadata
                if (target.providerName != null || target.jurisdiction != null) ...[
                  Row(
                    children: [
                      if (target.providerName != null) ...[
                        Icon(Icons.business, size: 16, color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text(
                          target.providerName!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: DesignTokens.space3),
                      ],
                      if (target.jurisdiction != null) ...[
                        Icon(Icons.place, size: 16, color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text(
                          target.jurisdiction!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: DesignTokens.space4),
                ],

                // Action buttons
                if (hasNoLessons) ...[
                  Text(
                    'LearningApp has no lessons for this goal yet. You can '
                    'still track it and add what you study elsewhere.',
                    key: const Key('target-no-lessons-note'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  // Ask us to add this (FIO-6; only with
                  // content.goal_finder_requests on).
                  GoalRequestSection(
                    need: GoalNeed.goal(target.id, target.title,
                        path: goalRequestPath(['goal page', target.title])),
                    askable: target.isPublic,
                  ),
                  const SizedBox(height: DesignTokens.space3),
                ],
                if (rankedVersion != null) ...[
                  BestFreeWaysCard(
                    goal: (
                      targetId: target.id,
                      targetVersionId: rankedVersion.id,
                      targetSlug: target.slug,
                    ),
                    onStart: start,
                    hasOurLessons: !hasNoLessons,
                  ),
                  const SizedBox(height: DesignTokens.space3),
                ],
                Row(
                  children: [
                    if (rankedVersion == null || hasNoLessons)
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('target-start-learning-button'),
                        onPressed: start,
                        icon: Icon(hasNoLessons
                            ? Icons.flag_outlined
                            : Icons.play_arrow),
                        label: Text(hasNoLessons
                            ? 'Track this goal'
                            : 'Start Learning'),
                      ),
                    ),
                    const SizedBox(width: DesignTokens.space3),
                    OutlinedButton.icon(
                      key: const Key('target-view-outline-button'),
                      onPressed: () {
                        context.push('/target/${target.id}/outline');
                      },
                      icon: const Icon(Icons.list_alt),
                      label: const Text('Outline'),
                    ),
                  ],
                ),
                const SizedBox(height: DesignTokens.space2),
                QuickOverviewEntry(
                  targetId: target.id,
                  targetSlug: target.slug,
                ),
                // Help me figure it out from this goal (learning.goal_finder,
                // FIO-3): already answered up to the goal.
                if (ref.watch(goalFinderEnabledProvider))
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      TextButton.icon(
                        key: const Key('target-right-for-me'),
                        onPressed: () => context.push(
                          FigureItOutStart.route(
                            goalId: target.id,
                            title: target.title,
                          ),
                        ),
                        icon: const Icon(Icons.help_outline_rounded),
                        label: const Text('Is this right for me?'),
                      ),
                      TextButton.icon(
                        key: const Key('target-leads-to'),
                        onPressed: () => context.push(
                          FigureItOutStart.route(
                            goalId: target.id,
                            leadsTo: true,
                            title: target.title,
                          ),
                        ),
                        icon: const Icon(Icons.trending_up_rounded),
                        label: const Text('What does this lead to?'),
                      ),
                    ],
                  ),
                const SizedBox(height: DesignTokens.space5),
                const Divider(),
                const SizedBox(height: DesignTokens.space4),

                // Description
                if (target.description != null) ...[
                  Text(
                    'About this Target',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: DesignTokens.space2),
                  Text(
                    target.description!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: DesignTokens.space5),
                ],

                // Checklists for the step after studying (NS-1; off by default).
                ReadinessChecklistsCard(targetId: target.id, targetType: target.targetType),

                // Target Version info
                versionAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => const SizedBox.shrink(),
                  data: (ver) {
                    if (ver == null) return const SizedBox.shrink();

                    final activeCtx = ref.watch(activeLearningContextProvider);
                    final isContextActive = activeCtx != null &&
                        activeCtx.rootType == ContextRootType.target &&
                        activeCtx.rootId == target.id;
                    final updateInfo = isContextActive
                        ? ref.watch(contextVersionUpdateProvider(activeCtx.id)).valueOrNull
                        : null;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(DesignTokens.space3),
                            child: Row(
                              children: [
                                const Icon(Icons.verified, color: Colors.green),
                                const SizedBox(width: DesignTokens.space3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Curriculum Version ${ver.versionCode}',
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (ver.title != null)
                                        Text(
                                          ver.title!,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      if (ver.isPublished)
                                        ContentFreshnessLabel(
                                          kind: FreshnessItemKind.targetVersion,
                                          itemKey: ver.id,
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (ver.metadata['exam_preparation'] is Map) ...[
                          const SizedBox(height: DesignTokens.space3),
                          ExamPreparationOverviewCard(targetVersion: ver),
                        ],
                        if (updateInfo != null && updateInfo.needsUpgrade) ...[
                          const SizedBox(height: DesignTokens.space3),
                          Card(
                            elevation: 0,
                            color: theme.colorScheme.primary.withValues(alpha: 0.08),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: theme.colorScheme.primary.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.upgrade, color: theme.colorScheme.primary),
                                      const SizedBox(width: 8),
                                      Text(
                                        'New Blueprint Edition Available',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    updateInfo.upgradeReason,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.tonalIcon(
                                    key: const Key('target-upgrade-version-button'),
                                    onPressed: () {
                                      TargetVersionMigrationDialog.show(
                                        context,
                                        updateInfo: updateInfo,
                                      );
                                    },
                                    icon: const Icon(Icons.auto_awesome),
                                    label: Text(
                                      'Upgrade to ${updateInfo.latestVersionCode ?? "New Edition"}',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: DesignTokens.space4),
                        if (ver.isPublished && ver.isSimulationExamEligible) ...[
                          SimulationExamLaunchCard(
                            targetVersion: ver,
                            targetId: target.id,
                            targetTitle: target.title,
                          ),
                          const SizedBox(height: DesignTokens.space3),
                        ],
                        if (ver.isPublished) ...[
                          DiagnosticLaunchBanner(
                            targetId: target.id,
                            targetVersionId: ver.id,
                          ),
                          const SizedBox(height: DesignTokens.space3),
                        ],
                        TargetReadinessCard(targetVersionId: ver.id),
                        const SizedBox(height: DesignTokens.space3),
                        ObjectiveReadinessCard(targetVersionId: ver.id),
                        LearnerResourcesCard(
                          targetId: target.id,
                          targetVersionId: ver.id,
                          targetSlug: target.slug,
                        ),
                        if (rankedVersion == null)
                        WaysToStudyCard(
                          goal: (
                            targetId: target.id,
                            targetVersionId: ver.id,
                            targetSlug: target.slug,
                          ),
                        ),
                        if (ver.isPublished) ...[
                          TargetCoverageCard(
                            targetSlug: target.slug,
                            targetVersionId: ver.id,
                            goalTitle: target.title,
                            targetId: target.id,
                          ),
                          const SizedBox(height: DesignTokens.space3),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: const Key('target-career-crosswalk-button'),
                            onPressed: () {
                              CareerCrosswalkSheet.show(
                                context,
                                targetId: target.id,
                                targetTitle: target.title,
                              );
                            },
                            icon: const Icon(Icons.work_outline),
                            label: const Text('Career & Labor Market Pathways'),
                          ),
                        ),
                        const SizedBox(height: DesignTokens.space3),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: const Key('target-version-governance-button'),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => VersionStagingDashboardScreen(
                                    initialVersionId: ver.id,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.verified_outlined),
                            label: const Text('QA Readiness & Version Governance'),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildIssuerSourceCard(
      BuildContext context, VerifiedDestination issuer) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('goal-reviewed-issuer-source'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reviewed issuer source', style: theme.textTheme.titleSmall),
            const SizedBox(height: DesignTokens.space1),
            Text(issuer.issuerName,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${issuer.displayType} · ${issuer.jurisdiction}'),
            const SizedBox(height: DesignTokens.space1),
            Text(
              'Only the issuer identity and link were reviewed. Requirements, '
              'eligibility, costs and popularity are not verified. Your '
              'learning goal does not represent a license or certification award.',
              style: theme.textTheme.bodySmall,
            ),
            ContentFreshnessLabel(
              kind: FreshnessItemKind.officialLink,
              itemKey: '${issuer.sourceNamespace}/${issuer.sourceKey}',
            ),
            const SizedBox(height: DesignTokens.space2),
            OfficialLinkShown(
              kind: OfficialLinkKind.issuer,
              catalogId: issuer.catalogId,
              child: OutlinedButton.icon(
                key: const Key('goal-view-official-source'),
                onPressed: () => openOfficialLink(
                  context,
                  issuer.officialUrl,
                  kind: OfficialLinkKind.issuer,
                  catalogId: issuer.catalogId,
                  copiedMessage:
                      'Source site could not open; official URL copied',
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Official issuer or regulator page'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
