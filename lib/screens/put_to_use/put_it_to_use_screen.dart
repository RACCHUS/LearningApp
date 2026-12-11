import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/learning_target.dart';
import '../../models/put_to_use/put_to_use_texts.dart';
import '../../models/resume/resume_texts.dart';
import '../../providers/deadline_reminders_provider.dart';
import '../../providers/pathway_directory_provider.dart';
import '../../providers/people_provider.dart';
import '../../providers/put_it_to_use_provider.dart';
import '../../providers/resume_provider.dart';
import '../../providers/schools_programs_provider.dart';
import '../../models/pathways/pathway_texts.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/help/help_action.dart';
import '../../widgets/library/next_steps_section.dart';
import '../../widgets/pathways/pathway_section_card.dart';
import '../../widgets/pathways/pathway_state_picker.dart';
import '../../widgets/put_to_use/ai_handoff_card.dart';
import '../../widgets/put_to_use/learned_items_card.dart';
import '../../widgets/targets/readiness_checklists_card.dart';

/// **Put it to use** (`learning.put_it_to_use`, next steps plan NS-9,
/// docs/ui/library.md): one page for people who have finished, or nearly
/// finished, learning something here or elsewhere. "What I've learned",
/// then one entry per section, then the AI hand-off. Empty while the switch
/// is off or on a child's profile.
class PutItToUseScreen extends ConsumerWidget {
  const PutItToUseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final enabled = ref.watch(putItToUseEnabledProvider);
    final learned = ref.watch(learnedItemsProvider).valueOrNull ?? const [];
    final peopleOn = ref.watch(peopleFeatureEnabledProvider);
    final doors = [
      for (final d in PutToUseDoor.ordered(learned))
        if (d != PutToUseDoor.help || peopleOn) d,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text(PutToUseTexts.title), actions: const [HelpAction()]),
      body: !enabled
          ? const SizedBox.shrink(key: Key('put-it-to-use-off'))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  key: const Key('put-it-to-use'),
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  children: [
                    Text(
                      PutToUseTexts.subtitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: DesignTokens.space1),
                    Text(
                      PutToUseTexts.intro,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: DesignTokens.space4),
                    const LearnedItemsCard(),
                    for (final d in doors)
                      Card(
                        key: Key('put-it-to-use-door-${d.id}'),
                        elevation: 0,
                        margin: const EdgeInsets.only(
                          bottom: DesignTokens.space2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusMd,
                          ),
                          side: BorderSide(
                            color: theme.colorScheme.outlineVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                        child: ListTile(
                          leading: Text(
                            d.emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                          title: Text(
                            d.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(d.subtitle),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => d == PutToUseDoor.help
                              ? context.push('/progress/people')
                              : context.push('/put-it-to-use/${d.id}'),
                        ),
                      ),
                    const SizedBox(height: DesignTokens.space2),
                    const AiHandoffCard(),
                  ],
                ),
              ),
            ),
    );
  }
}

/// One section of Put it to use: what LearningApp has for it, its
/// checklists, the checked official links of its directory topic (with the
/// line for when a link doesn't open), and the AI hand-off.
class PutToUseDoorScreen extends ConsumerWidget {
  const PutToUseDoorScreen({super.key, required this.doorId});

  final String doorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final door = PutToUseDoor.fromId(doorId);
    final enabled = ref.watch(putItToUseEnabledProvider);
    if (door == null || !enabled || door == PutToUseDoor.help) {
      return Scaffold(
        appBar: AppBar(title: const Text(PutToUseTexts.title), actions: const [HelpAction()]),
        body: const SizedBox.shrink(key: Key('put-it-to-use-door-off')),
      );
    }
    final tools = _tools(context, ref, door);
    final topic = door.topic;
    final sections = topic == null
        ? null
        : ref.watch(pathwaySectionsProvider(topic));
    final checklistType = door.checklistType;
    return Scaffold(
      appBar: AppBar(title: Text(door.title), actions: const [HelpAction()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            key: Key('put-it-to-use-page-${door.id}'),
            padding: const EdgeInsets.all(DesignTokens.space4),
            children: [
              Text(door.subtitle, style: theme.textTheme.bodyMedium),
              const SizedBox(height: DesignTokens.space3),
              if (tools.isNotEmpty) ...[
                Text(
                  PutToUseTexts.toolsHere,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: DesignTokens.space1),
                ...tools,
                const SizedBox(height: DesignTokens.space3),
              ],
              if (checklistType != null)
                ReadinessChecklistsCard(
                  targetId: door.checklistKey,
                  targetType: TargetType.fromString(checklistType),
                ),
              if (sections != null) ...[
                Text(
                  PutToUseTexts.officialLinks,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: DesignTokens.space1),
                const PathwayStatePicker(),
                ...sections.when(
                  loading: () => const [
                    Padding(
                      padding: EdgeInsets.all(DesignTokens.space4),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (_, __) => [
                    Text(
                      PathwayTexts.directoryFailed,
                      key: Key('put-it-to-use-$doorId-error'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  data: (list) => list.isEmpty
                      ? [
                          Text(
                            PathwayTexts.directoryEmpty,
                            key: Key('put-it-to-use-$doorId-empty'),
                          ),
                        ]
                      : [for (final s in list) PathwaySectionCard(section: s)],
                ),
              ],
              const SizedBox(height: DesignTokens.space2),
              AiHandoffCard(door: door),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _tools(BuildContext context, WidgetRef ref, PutToUseDoor door) {
    ListTile tile(
      String key,
      IconData icon,
      String title,
      String subtitle,
      String route,
    ) => ListTile(
      key: Key('put-it-to-use-tool-$key'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(route),
    );
    final resume = ref.watch(resumeBuilderEnabledProvider);
    final guide = ref.watch(jobSearchGuideEnabledProvider);
    final directory = ref.watch(pathwayDirectoryEnabledProvider);
    final schools = ref.watch(schoolsProgramsEnabledProvider);
    final careers = tile(
      'careers',
      Icons.work_outline,
      PutToUseTexts.careersTitle,
      PutToUseTexts.careersSubtitle,
      '/taxonomy',
    );
    // Dates to remember (learning.deadline_reminders, signed-in accounts).
    final dates = ref.watch(deadlineRemindersEnabledProvider)
        ? tile(
            'dates',
            Icons.event_outlined,
            PutToUseTexts.datesTitle,
            PutToUseTexts.datesSubtitle,
            '/settings/reminders',
          )
        : null;
    final training = tile(
      'training',
      Icons.handyman_outlined,
      PathwayTexts.trainingTitle,
      PathwayTexts.trainingEntrySubtitle,
      '/training-apprenticeships',
    );
    switch (door) {
      case PutToUseDoor.job:
        return [
          if (resume)
            tile(
              'resume',
              Icons.description_outlined,
              ResumeTexts.libraryTitle,
              PutToUseTexts.resumeSubtitle,
              '/resume',
            ),
          if (guide)
            tile(
              'job-guide',
              Icons.lightbulb_outline,
              PutToUseTexts.jobGuideTitle,
              PutToUseTexts.jobGuideSubtitle,
              '/lesson/$jobSearchGuideLessonId',
            ),
          if (directory) training,
          careers,
          ?dates,
        ];
      case PutToUseDoor.school:
        return [
          if (schools)
            tile(
              'schools',
              Icons.school_outlined,
              PathwayTexts.schoolsTitle,
              PathwayTexts.schoolsEntrySubtitle,
              '/schools-programs',
            ),
          if (directory)
            tile(
              'paying',
              Icons.savings_outlined,
              PathwayTexts.payingTitle,
              ref.watch(stateDirectoryEnabledProvider)
                  ? PathwayTexts.payingEntrySubtitleStates
                  : PathwayTexts.payingEntrySubtitle,
              '/paying-for-school',
            ),
          careers,
          ?dates,
        ];
      case PutToUseDoor.licence:
        return [careers, if (directory) training, ?dates];
      case PutToUseDoor.business:
      case PutToUseDoor.hobby:
      case PutToUseDoor.help:
        return const [];
    }
  }
}
