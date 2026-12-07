import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/next_action_engine.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// The single primary action. Exactly one filled button, exactly one secondary.
class ContinueCard extends ConsumerWidget {
  final NextAction action;

  const ContinueCard({super.key, required this.action});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeContext = ref.watch(learningContextsProvider).active;
    final isPreReader = ref.watch(preReaderProvider).enabled;
    final view = _ContinueView.from(action, activeContext);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          view.sectionLabel,
          style: theme.textTheme.labelLarge
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: DesignTokens.space3),
        Row(
          children: [
            Expanded(
              child: Text(view.title, style: theme.textTheme.headlineSmall),
            ),
            if (isPreReader)
              IconButton(
                key: const Key('learn-action-audio-readout'),
                icon: const Icon(Icons.volume_up_rounded),
                tooltip: 'Listen to next step',
                onPressed: () {
                  final audio = ref.read(preReaderAudioServiceProvider);
                  final textToSpeak =
                      '${view.title}. ${view.rationale ?? ''}. Tap ${view.primaryLabel} to begin.';
                  audio.speak(textToSpeak);
                },
              ),
          ],
        ),
        if (view.orientation != null) ...[
          const SizedBox(height: DesignTokens.space1),
          Text(
            view.orientation!,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
        if (view.rationale != null) ...[
          const SizedBox(height: DesignTokens.space3),
          Text(
            view.rationale!,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: DesignTokens.space4),
        Row(
          children: [
            FilledButton(
              key: const Key('learn-primary-action'),
              onPressed: () => context.push(view.primaryRoute),
              child: Text(view.primaryLabel),
            ),
            const SizedBox(width: DesignTokens.space3),
            TextButton(
              key: const Key('learn-secondary-action'),
              onPressed: () => context.push(view.secondaryRoute),
              child: Text(view.secondaryLabel),
            ),
          ],
        ),
        if (action is ContextComplete && activeContext != null) ...[
          const SizedBox(height: DesignTokens.space2),
          TextButton.icon(
            key: const Key('learn-archive-goal-action'),
            icon: const Icon(Icons.archive_outlined, size: 18),
            label: const Text('Archive completed goal'),
            onPressed: () async {
              await ref
                  .read(learningContextsProvider.notifier)
                  .archive(activeContext.id);
            },
          ),
        ],
      ],
    );
  }
}

/// "For Fri, Dec 12 · For your test" from a suggestion's date and note.
String? suggestionDetail(AssignedItem item) {
  final parts = <String>[
    if (item.dueOn != null) 'For ${DateFormat('EEE, MMM d').format(item.dueOn!)}',
    if (item.note != null && item.note!.trim().isNotEmpty) item.note!.trim(),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Flattens a [NextAction] into what the card actually renders.
class _ContinueView {
  final String sectionLabel;
  final String title;
  final String? orientation;
  final String? rationale;
  final String primaryLabel;
  final String primaryRoute;
  final String secondaryLabel;
  final String secondaryRoute;

  const _ContinueView({
    required this.sectionLabel,
    required this.title,
    required this.primaryLabel,
    required this.primaryRoute,
    required this.secondaryLabel,
    required this.secondaryRoute,
    this.orientation,
    this.rationale,
  });

  factory _ContinueView.from(NextAction action, [LearningContext? context]) {
    switch (action) {
      case ResumeActivity(:final activity):
        return _ContinueView(
          sectionLabel: 'Continue',
          title: activity.title,
          orientation: _orientation(activity),
          rationale: action.rationale,
          primaryLabel: 'Continue',
          primaryRoute: _route(activity),
          secondaryLabel: _secondaryLabel(activity, context),
          secondaryRoute: _secondaryRoute(activity, context),
        );

      case StartActivity(:final activity):
        return _ContinueView(
          sectionLabel: 'Continue',
          title: activity.title,
          orientation: _orientation(activity),
          rationale: action.rationale,
          primaryLabel: activity is StudySetActivity ? 'Practice' : 'Start',
          primaryRoute: _route(activity),
          secondaryLabel: _secondaryLabel(activity, context),
          secondaryRoute: _secondaryRoute(activity, context),
        );

      // A parent's suggestion for their under-18 child (precedence 2a). The
      // child can still pick something else; it stays until done.
      case AssignedActivity(:final item):
        return _ContinueView(
          sectionLabel: 'Suggested',
          title: item.title,
          orientation: suggestionDetail(item),
          rationale: action.rationale,
          primaryLabel: 'Open',
          primaryRoute: item.route,
          secondaryLabel: 'Choose something else',
          secondaryRoute: '/library',
        );

      case ReinforceConcepts(:final activity):
        final queryParams = <String>[];
        if (context != null) queryParams.add('contextId=${context.id}');
        if (activity.conceptIds.isNotEmpty) {
          queryParams.add('concepts=${activity.conceptIds.join(',')}');
        }
        final route = queryParams.isEmpty ? '/review' : '/review?${queryParams.join('&')}';
        return _ContinueView(
          sectionLabel: 'Reinforce',
          title: activity.title,
          orientation: '~${activity.estimate.inMinutes} min',
          rationale: action.rationale,
          primaryLabel: 'Review',
          primaryRoute: route,
          secondaryLabel: 'Choose lesson',
          secondaryRoute: '/library',
        );

      case PrioritizedReview(:final activity, :final forwardActivity):
        final queryParams = <String>[];
        if (context != null) queryParams.add('contextId=${context.id}');
        if (activity.conceptIds.isNotEmpty) {
          queryParams.add('concepts=${activity.conceptIds.join(',')}');
        }
        final route = queryParams.isEmpty ? '/review' : '/review?${queryParams.join('&')}';
        final secLabel = forwardActivity != null
            ? (forwardActivity is StudySetActivity ? 'Practice' : 'Next lesson')
            : 'Choose lesson';
        final secRoute = forwardActivity != null
            ? _route(forwardActivity)
            : '/library';
        return _ContinueView(
          sectionLabel: 'Review',
          title: activity.title,
          orientation: '~${activity.estimate.inMinutes} min',
          rationale: action.rationale,
          primaryLabel: 'Review',
          primaryRoute: route,
          secondaryLabel: secLabel,
          secondaryRoute: secRoute,
        );

      // Reviews are primary only because the context is exhausted — the way
      // onward is still present, as the secondary action (spec C1).
      case ReviewOnly(:final activity, :final offer):
        final queryParams = <String>[];
        if (context != null) queryParams.add('contextId=${context.id}');
        if (activity.conceptIds.isNotEmpty) {
          queryParams.add('concepts=${activity.conceptIds.join(',')}');
        }
        final route = queryParams.isEmpty ? '/review' : '/review?${queryParams.join('&')}';
        return _ContinueView(
          sectionLabel: 'Ready to review',
          title: activity.title,
          orientation: '~${activity.estimate.inMinutes} min',
          rationale: action.rationale,
          primaryLabel: 'Review',
          primaryRoute: route,
          secondaryLabel: offer.label,
          secondaryRoute: '/library',
        );

      case ContextComplete(:final offer):
        return _ContinueView(
          sectionLabel: 'Finished',
          title: 'Nothing left here',
          rationale: action.rationale,
          primaryLabel: offer.label,
          primaryRoute: '/library',
          secondaryLabel: 'Browse all learning',
          secondaryRoute: '/library',
        );

      case ChooseSomething():
        return const _ContinueView(
          sectionLabel: 'Start',
          title: 'What do you want to learn?',
          primaryLabel: 'Explore destinations',
          primaryRoute: '/library',
          secondaryLabel: 'Create goal or lesson',
          secondaryRoute: '/create-lesson',
        );
    }
  }

  static String? _orientation(LearningActivity activity) {
    final minutes = '~${activity.estimate.inMinutes} min';
    if (activity is LessonActivity) {
      final parts = <String>[
        if (activity.courseTitle != null) activity.courseTitle!,
        if (activity.moduleTitle != null) activity.moduleTitle!,
        if (activity.position != null && activity.total != null)
          'Lesson ${activity.position} of ${activity.total}',
        minutes,
      ];
      return parts.join(' · ');
    }
    if (activity is StudySetActivity) {
      final count = activity.itemCount;
      final noun = activity.isDueSubset ? 'due' : 'cards';
      return count > 0 ? 'Study set · $count $noun · $minutes' : 'Study set';
    }
    return minutes;
  }

  static String _route(LearningActivity activity) {
    if (activity is LessonActivity) {
      if (activity.lessonId == 'literacy' || activity.courseId == 'foundational-literacy') {
        return '/literacy';
      }
      return '/lesson/${activity.lessonId}';
    }
    if (activity is StudySetActivity) {
      return '/study-set?setId=${activity.studySetId}';
    }
    return '/review';
  }

  static String _secondaryLabel(LearningActivity activity, [LearningContext? context]) {
    if (context?.rootId == 'foundational-literacy' ||
        (activity is LessonActivity &&
            (activity.lessonId == 'literacy' ||
                activity.courseId == 'foundational-literacy'))) {
      return 'Literacy Hub';
    }
    // A target can be an exam, a course, a career or a program.
    if (context?.rootType == ContextRootType.target) return 'Outline →';
    if (activity is StudySetActivity) return 'Browse set';
    if (activity is LessonActivity && activity.courseId == null) {
      return 'Choose lesson';
    }
    return 'Course outline';
  }

  static String _secondaryRoute(LearningActivity activity, [LearningContext? context]) {
    if (context?.rootId == 'foundational-literacy' ||
        (activity is LessonActivity &&
            (activity.lessonId == 'literacy' ||
                activity.courseId == 'foundational-literacy'))) {
      return '/literacy';
    }
    if (context?.rootType == ContextRootType.target) {
      return '/target/${context!.rootId}/outline';
    }
    if (activity is LessonActivity) {
      final courseId = activity.courseId;
      return courseId == null ? '/library' : '/course/$courseId/outline';
    }
    if (activity is StudySetActivity) return '/study-sets';
    return '/library';
  }
}
