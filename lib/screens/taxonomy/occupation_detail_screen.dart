import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/learning_context.dart';
import '../../models/goal_finder/figure_it_out_start.dart';
import '../../models/goal_finder/goal_request.dart';
import '../../models/goal_finder/job_page_words.dart';
import '../../models/taxonomy/taxonomy.dart';
import '../../providers/learning_context_provider.dart';
import '../../providers/goal_finder/goal_finder_provider.dart';
import '../../providers/goal_finder/goal_request_provider.dart';
import '../../providers/learning_target_provider.dart';
import '../../providers/taxonomy_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/goal_finder/ask_us_to_add_this.dart';
import '../../widgets/pathways/federal_jobs_section.dart';
import '../../widgets/pathways/pay_and_demand_card.dart';
import '../../widgets/pathways/program_card.dart';
import '../../widgets/pathways/training_for_occupation_section.dart';
import '../../widgets/taxonomy/cip_detail_sheet.dart';
import '../../widgets/error_retry_view.dart';

/// Comprehensive Occupation Detail View
/// Displays BLS SOC and O*NET labor market classifications, Job Zone requirements,
/// crosswalked educational programs (CIP), and connected Learning Targets.
class OccupationDetailScreen extends ConsumerWidget {
  final String occupationCode;

  /// No linked goal has anything to study (unknown counts as having some).
  static bool _nothingToStudy(
          List<OccupationTargetLink>? targets, Set<String>? withContent) =>
      targets != null &&
      (targets.isEmpty ||
          (withContent != null &&
              targets.every((t) => !withContent.contains(t.targetId))));

  const OccupationDetailScreen({
    super.key,
    required this.occupationCode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final occAsync = ref.watch(occupationByCodeProvider(occupationCode));
    final cipCrosswalksAsync =
        ref.watch(cipCrosswalksForOccupationProvider(occupationCode));
    final targetsAsync =
        ref.watch(targetsForOccupationProvider(occupationCode));
    // Friendlier job page (FIO-7): plain words in place of SOC, CIP and
    // "Job Zone", codes kept in a small details line. Off: as before.
    final plain = ref.watch(goalFinderEnabledProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(plain ? JobPageWords.appBarTitle : 'Occupation Details'),
      ),
      body: occAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ErrorRetryView(
          message: "Couldn't load this job. Check your connection and try again.",
          onRetry: () =>
              ref.invalidate(occupationByCodeProvider(occupationCode)),
        ),
        data: (occ) {
          if (occ == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.work_off_outlined,
                      size: 48, color: Colors.grey),
                  const SizedBox(height: 12),
                  Text('Occupation $occupationCode not found.'),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius:
                            BorderRadius.circular(DesignTokens.radiusMd),
                      ),
                      child: Icon(
                        Icons.work_outline,
                        color: theme.colorScheme.onPrimaryContainer,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: DesignTokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!plain) ...[
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  occ.code,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                              if (occ.isOnetExtension) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'O*NET 31.0',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.amber,
                                    ),
                                  ),
                                ),
                              ],
                              // Expanded, not a Spacer: on a phone the label
                              // pushed past the edge (FIO-7's 375 px test).
                              Expanded(
                                child: Text(
                                  occ.level.replaceAll('_', ' ').toUpperCase(),
                                  textAlign: TextAlign.end,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ],
                          Text(
                            occ.title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (plain) ...[
                            const SizedBox(height: 4),
                            Text(
                              JobPageWords.jobDetails(occ.code, occ.jobZone),
                              key: const Key('occupation-details-line'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                // Help me figure it out from this job (learning.goal_finder,
                // FIO-3): "I know the job I want", with this job picked.
                if (ref.watch(goalFinderEnabledProvider)) ...[
                  const SizedBox(height: DesignTokens.space3),
                  OutlinedButton.icon(
                    key: const Key('occupation-help-me-choose'),
                    onPressed: () => context.push(
                      FigureItOutStart.route(
                        // The device's job list uses O*NET codes.
                        jobCode: occ.code.contains('.')
                            ? occ.code
                            : '${occ.code}.00',
                        title: occ.title,
                      ),
                    ),
                    icon: const Icon(Icons.explore_outlined),
                    label: const Text('Help me choose'),
                  ),
                ],
                const SizedBox(height: DesignTokens.space4),

                // Job Zone Card
                plain
                    ? _buildPreparationCard(theme, occ.jobZone)
                    : _buildJobZoneCard(theme, occ.jobZone),
                const SizedBox(height: DesignTokens.space4),

                // Typical pay and job openings from BLS (GJ-4,
                // content.pay_and_demand). Off, or nothing to show: no card.
                PayAndDemandCard(
                  occupationCode: occ.code,
                  margin: const EdgeInsets.only(bottom: DesignTokens.space4),
                ),

                // Description
                if (occ.description != null && occ.description!.isNotEmpty) ...[
                  Text(
                    plain ? JobPageWords.whatYoudDo : 'Official Description',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: DesignTokens.space2),
                  Text(
                    occ.description!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: DesignTokens.space4),
                ],

                const Divider(),
                const SizedBox(height: DesignTokens.space3),

                // Goals linked to this job. A goal with no lessons yet can't
                // be started from here (FIO-0): it says so and opens the
                // goal's page, where it can still be tracked.
                Text(
                  'Goals you can study here',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Exams, certifications and courses in LearningApp that '
                  'prepare you for this job:',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: DesignTokens.space3),

                targetsAsync.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (_, _) => ErrorRetryView(
                    compact: true,
                    message: "Couldn't load the learning goals for this job.",
                    onRetry: () => ref.invalidate(
                        targetsForOccupationProvider(occupationCode)),
                  ),
                  data: (targets) {
                    if (targets.isEmpty) {
                      return Card(
                        elevation: 0,
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.35),
                        child: Padding(
                          padding: const EdgeInsets.all(DesignTokens.space3),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline,
                                  size: 18, color: theme.disabledColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'LearningApp has no goals linked to this job yet.',
                                  style: TextStyle(color: theme.disabledColor),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final contentIds =
                        ref.watch(targetIdsWithContentProvider).valueOrNull;
                    return Column(
                      children: targets.map((target) {
                        final hasLessons = contentIds == null ||
                            contentIds.contains(target.targetId);
                        return Card(
                          key: Key('occupation-goal-${target.targetId}'),
                          margin: const EdgeInsets.only(bottom: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(DesignTokens.space3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (target.emoji != null) ...[
                                      Text(
                                        target.emoji!,
                                        style: const TextStyle(fontSize: 22),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Expanded(
                                      child: Text(
                                        target.targetTitle,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: target.isPrimary
                                            ? Colors.green
                                                .withValues(alpha: 0.12)
                                            : theme.colorScheme
                                                .surfaceContainerHighest,
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        target.isPrimary
                                            ? 'Main goal'
                                            : 'Related goal',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: target.isPrimary
                                              ? Colors.green
                                              : theme
                                                  .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (!hasLessons)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'No lessons here yet.',
                                          key: Key(
                                            'occupation-goal-no-lessons-'
                                            '${target.targetId}',
                                          ),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: theme.colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => context.push(
                                            '/target/${target.targetId}'),
                                        icon: const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 16),
                                        label: const Text('Open goal'),
                                      ),
                                    ],
                                  )
                                else
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.tonalIcon(
                                        onPressed: () async {
                                          final userId =
                                              ref.read(learnerIdProvider);
                                          await ref
                                              .read(learningContextsProvider
                                                  .notifier)
                                              .createOrSwitch(
                                                userId: userId,
                                                label: target.targetTitle,
                                                rootType:
                                                    ContextRootType.target,
                                                rootId: target.targetId,
                                                emoji: target.emoji,
                                              );
                                          if (context.mounted) {
                                            context.go('/learn');
                                          }
                                        },
                                        icon: const Icon(Icons.play_arrow,
                                            size: 16),
                                        label: const Text('Start Learning'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        context.push(
                                            '/target/${target.targetId}/outline');
                                      },
                                      icon: const Icon(Icons.list_alt,
                                          size: 16),
                                      label: const Text('Outline'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                // What was made since someone asked, and Ask us to add this
                // when nothing here can be studied yet (FIO-6, §5.3; only
                // with content.goal_finder_requests on).
                GoalRequestSection(
                  need: GoalNeed.job(occ.code, occ.title,
                      path: goalRequestPath(['job page', occ.title])),
                  askable: ref.watch(goalFinderRequestsEnabledProvider) &&
                      _nothingToStudy(
                        targetsAsync.valueOrNull,
                        ref.watch(targetIdsWithContentProvider).valueOrNull,
                      ),
                ),
                const SizedBox(height: DesignTokens.space4),

                const Divider(),
                const SizedBox(height: DesignTokens.space3),

                // Crosswalked CIP Educational Programs
                Text(
                  plain
                      ? JobPageWords.fieldsHeading
                      : 'Crosswalked Educational Programs (NCES CIP 2020)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  plain
                      ? JobPageWords.fieldsIntro
                      : 'Official instructional disciplines leading to this occupation:',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: DesignTokens.space3),

                cipCrosswalksAsync.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (_, _) => ErrorRetryView(
                    compact: true,
                    message: "Couldn't load the programs for this job.",
                    onRetry: () => ref.invalidate(
                        cipCrosswalksForOccupationProvider(occupationCode)),
                  ),
                  data: (cipPrograms) {
                    if (cipPrograms.isEmpty) {
                      return Card(
                        elevation: 0,
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.35),
                        child: Padding(
                          padding: const EdgeInsets.all(DesignTokens.space3),
                          child: Row(
                            children: [
                              Icon(Icons.school_outlined,
                                  size: 18, color: theme.disabledColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  plain
                                      ? JobPageWords.fieldsNone
                                      : 'No direct CIP educational program crosswalk recorded.',
                                  style: TextStyle(color: theme.disabledColor),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return Column(
                      children: cipPrograms.map((cip) {
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: theme.dividerColor.withValues(alpha: 0.5),
                            ),
                          ),
                          child: ListTile(
                            leading: plain
                                ? Icon(
                                    Icons.school_outlined,
                                    color: theme.colorScheme.secondary,
                                  )
                                : Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'CIP ${cip.code}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      theme.colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                            title: Text(
                              cip.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: plain
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (cip.definition != null)
                                        Text(
                                          cip.definition!,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      Text(
                                        JobPageWords.fieldDetails(cip.code),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  )
                                : cip.definition != null
                                ? Text(
                                    cip.definition!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  )
                                : null,
                            trailing: const Icon(Icons.info_outline, size: 18),
                            onTap: () {
                              final cipNode = ExternalClassificationNode(
                                id: 'cip-${cip.code}',
                                sourceReleaseId: 'rel-cip-2020',
                                system: 'cip',
                                version: '2020',
                                code: cip.code,
                                levelCode: 'program',
                                title: cip.title,
                                definition: cip.definition,
                              );
                              CipDetailSheet.show(context, cipNode: cipNode);
                            },
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),

                const SizedBox(height: DesignTokens.space5),

                // College Scorecard programs (content.schools_and_programs;
                // hidden while off).
                ProgramsLeadHereSection(occupationCode: occ.code),

                // Training, certification and license links
                // (content.pathway_directory, NS-7; hidden while off).
                TrainingForOccupationSection(occupationCode: occ.code),

                // Open federal jobs from USAJOBS (content.federal_jobs, NS-8;
                // hidden while off).
                FederalJobsSection(keyword: occ.title),

                // Pedagogical safeguards notice
                _buildPedagogicalSafeguardsNotice(theme, plain: plain),
              ],
            ),
          );
        },
      ),
    );
  }

  /// How much preparation the job usually needs, in plain words (FIO-7).
  Widget _buildPreparationCard(ThemeData theme, int? jobZone) {
    final zone = (jobZone != null && jobZone >= 1 && jobZone <= 5)
        ? jobZone
        : null;
    final color = switch (zone) {
      1 => Colors.amber.shade700,
      2 => Colors.blue.shade700,
      3 => Colors.indigo.shade600,
      4 => Colors.teal.shade700,
      5 => Colors.purple.shade700,
      _ => theme.colorScheme.primary,
    };
    final muted = theme.colorScheme.onSurfaceVariant;

    return Container(
      key: const Key('occupation-preparation-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(DesignTokens.space3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            JobPageWords.preparationHeading,
            style: theme.textTheme.labelMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          if (zone == null)
            Text(JobPageWords.preparationUnknown,
                style: theme.textTheme.bodyMedium)
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.schedule, color: color, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    JobPageWords.preparation(zone),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(JobPageWords.takes(zone), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text(
              JobPageWords.usuallyHave(zone),
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJobZoneCard(ThemeData theme, int? jobZone) {
    String title;
    String subtitle;
    String education;
    Color color;

    switch (jobZone) {
      case 1:
        title = 'Job Zone 1: Little or No Preparation Needed';
        subtitle = 'Little or no previous work-related skill, knowledge, or experience is needed.';
        education = 'Most require high school diploma or GED.';
        color = Colors.amber.shade700;
        break;
      case 2:
        title = 'Job Zone 2: Some Preparation Needed';
        subtitle = 'Some previous work-related skill, knowledge, or experience is usually needed.';
        education = 'High school diploma and vocational certificates.';
        color = Colors.blue.shade700;
        break;
      case 3:
        title = 'Job Zone 3: Medium Preparation Needed';
        subtitle = 'Previous work-related skill, knowledge, or experience is required for these occupations.';
        education = 'Vocational training, on-the-job experience, or an associate\'s degree.';
        color = Colors.indigo.shade600;
        break;
      case 4:
        title = 'Job Zone 4: Considerable Preparation Needed';
        subtitle = 'A considerable amount of work-related skill, knowledge, or experience is needed.';
        education = 'Most occupations require a four-year bachelor\'s degree (B.S./B.A.).';
        color = Colors.teal.shade700;
        break;
      case 5:
        title = 'Job Zone 5: Extensive Preparation Needed';
        subtitle = 'Extensive skill, knowledge, and experience (often 5+ years) are required.';
        education = 'Graduate school (Master\'s degree, Ph.D., M.D., or J.D.).';
        color = Colors.purple.shade700;
        break;
      default:
        title = 'Standard Preparation Level';
        subtitle = 'Standard workforce preparation required.';
        education = 'Standard educational credentials.';
        color = theme.colorScheme.primary;
    }

    return Container(
      padding: const EdgeInsets.all(DesignTokens.space3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.stars, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: color,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.school, size: 14, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Typical Education: $education',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPedagogicalSafeguardsNotice(
    ThemeData theme, {
    required bool plain,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              plain
                  ? JobPageWords.crosswalkNote
                  : 'Crosswalk alignments derive from published federal qualitative matrices (NCES/BLS). They reflect educational-to-labor associations and do not represent individual hiring guarantees.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
