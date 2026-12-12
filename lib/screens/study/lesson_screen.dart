import 'package:flutter/material.dart';
import 'package:learning_pwa/widgets/learning_support/study_help_context.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:learning_pwa/utils/web_utils.dart';
import 'package:learning_pwa/utils/haptic_utils.dart';
import 'package:learning_pwa/models/lesson_content.dart';
// ...existing code...
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/providers/lesson_provider.dart';
import 'package:learning_pwa/providers/lesson_progress_provider.dart';
import 'package:learning_pwa/providers/offline_provider.dart';
import 'package:learning_pwa/providers/study_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/models/lesson.dart';
import 'package:learning_pwa/screens/study/lesson_content_pager.dart';
import 'package:learning_pwa/screens/study/lesson_mode_dialog.dart';
import 'package:learning_pwa/widgets/error_retry_view.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/term.dart';
import 'package:learning_pwa/models/question.dart';
import 'package:learning_pwa/models/concept_content.dart';
import 'package:learning_pwa/models/term_content.dart';
import 'package:learning_pwa/models/question_content.dart';
import 'package:learning_pwa/screens/study/flashcard_screen.dart';
import 'package:learning_pwa/screens/study/mcq_screen.dart';
import 'package:learning_pwa/screens/study/concept_screen.dart';
import 'package:learning_pwa/widgets/timer_widget.dart';
import 'package:learning_pwa/widgets/celebration_overlay.dart';
import 'package:learning_pwa/providers/timer_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/widgets/global_voice_indicator.dart';
import 'package:learning_pwa/providers/hands_free_settings_provider.dart';
import 'package:learning_pwa/providers/unified_lesson_provider.dart';
import 'package:learning_pwa/widgets/lesson/rich_lesson_reader.dart';
import 'package:learning_pwa/providers/reading_position_provider.dart';
import 'package:learning_pwa/widgets/audio/audio_preferences_sheet.dart';
import 'package:learning_pwa/widgets/analytics/active_lesson_study_capture.dart';
import 'package:learning_pwa/widgets/community/in_context_qa_sheet.dart';
import 'package:learning_pwa/widgets/learning_support/learning_help_action.dart';
import 'package:learning_pwa/widgets/community/share_with_community_action.dart';
import 'package:learning_pwa/providers/community_qa_provider.dart';
import 'package:learning_pwa/models/achievement.dart';
import 'package:learning_pwa/providers/xp_achievements_provider.dart';
import 'package:learning_pwa/widgets/progress/motivation_xp_rows.dart';
import 'package:learning_pwa/widgets/ai/local_key_points_action.dart';
import 'package:learning_pwa/widgets/lesson/generated_lesson_feedback_action.dart';
import 'package:learning_pwa/widgets/lesson/ai_provenance_note.dart';

class LessonScreen extends ConsumerStatefulWidget {
  final String lessonId;

  const LessonScreen({super.key, required this.lessonId});

  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends ConsumerState<LessonScreen> {
  bool _openingModeChosen = false;
  bool _isLessonMode = false; // Track lesson mode state
  int _restartCounter = 0; // Track restarts to force rebuild
  bool _nudgeChecked = false; // Anti-cramming nudge shown at most once
  bool _completionInFlight = false;
  bool _completionHandled = false;
  
  /// Open a study mode without showing the dialog
  void _launchSavedMode(StudyModePreference mode) {
    final lessonData = ref.read(lessonProvider(widget.lessonId)).asData?.value;
    final lessonContent = lessonData?.lessonContent ?? [];
    final help = lessonData == null
        ? null
        : StudyHelpContext(
            lessonId: widget.lessonId,
            lessonTitle: lessonData.lesson.title,
            tags: lessonData.lesson.tags,
          );
    
    switch (mode) {
      case StudyModePreference.lesson:
        ref.read(studyProvider.notifier).resetStudySession();
        setState(() => _isLessonMode = true);
        _checkAutoEnableLessonHandsFree();
      case StudyModePreference.flashcards:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => FlashcardScreen(
              helpContext: help,
              terms: lessonContent.whereType<TermContent>().map((c) => Term.fromTermContent(c)).toList(),
            ),
          ),
        );
      case StudyModePreference.mcq:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => McqScreen(
              helpContext: help,
              lessonId: widget.lessonId,
              questions: lessonContent.whereType<QuestionContent>().map((c) => Question(
                id: c.id,
                questionText: c.questionText,
                options: c.options,
                correctAnswer: c.correctAnswer,
                type: 'multiple_choice',
                explanation: c.explanation,
                createdBy: 'system',
              )).toList(),
            ),
          ),
        );
      case StudyModePreference.concepts:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ConceptScreen(
              helpContext: help,
              concepts: lessonContent.whereType<ConceptContent>().toList(),
            ),
          ),
        );
      case StudyModePreference.mixed:
        context.go('/study-set?ids=${widget.lessonId}');
    }
  }

  void _showModeDialog() {
    showDialog(
      context: context,
      builder: (context) => LessonModeDialog(
        lessonId: widget.lessonId,
        onLessonModeSelected: () {
          ref.read(studyProvider.notifier).resetStudySession();
          setState(() => _isLessonMode = true);
          _checkAutoEnableLessonHandsFree();
        },
      ),
    );
  }

  /// Check if auto hands-free for lessons is enabled and enable global voice
  Future<void> _checkAutoEnableLessonHandsFree() async {
    if (kDebugMode) {
      print('🎓 _checkAutoEnableLessonHandsFree() method called');
    }
    try {
      final handsFreeSettings = ref.read(handsFreeSettingsProvider);
      
      if (kDebugMode) {
        print('🎓 Settings check - autoLessonHandsFree: ${handsFreeSettings.autoLessonHandsFree}');
      }
      
      if (handsFreeSettings.autoLessonHandsFree) {
        if (kDebugMode) {
          print('🎓 Auto lesson hands-free enabled - LessonContentPager will handle orchestrator');
        }
      } else {
        if (kDebugMode) {
          print('ℹ️ Auto lesson hands-free disabled in settings');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('❌ Error checking auto-enable lesson hands-free: $e');
      }
    }
  }


  /// Gently discourage cramming: if this lesson was studied within the last
  /// few hours, suggest spacing reviews out instead of re-studying now.
  Future<void> _maybeShowAntiCrammingNudge() async {
    try {
      final lastStudied =
          await ref.read(lessonLastStudiedProvider(widget.lessonId).future);
      if (lastStudied == null || !mounted) return;

      final since = DateTime.now().difference(lastStudied);
      if (since < const Duration(hours: 4)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'You studied this recently. Spacing reviews out strengthens '
              'memory — a short review may help more than a full re-study.',
            ),
            duration: Duration(seconds: 6),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      // Non-critical nudge — ignore failures.
    }
  }

  Future<void> _toggleVisibility(Lesson lesson) async {
    final nextVisibility = lesson.visibility == 'public' ? 'private' : 'public';
    if (nextVisibility == 'public') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Publish Lesson'),
          content: const Text(
            'Publishing this lesson will make it visible to everyone in the catalog. You can return it to private at any time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Publish'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final updated = await ref
          .read(lessonCrudServiceProvider)
          .setVisibility(lesson.id, nextVisibility);
      ref.invalidate(lessonProvider(lesson.id));
      ref.invalidate(availableLessonsCatalogProvider);
      ref.invalidate(remoteCatalogLessonsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              updated.visibility == 'public'
                  ? 'Lesson published to catalog'
                  : 'Lesson is now private',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update visibility: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lessonAsync = ref.watch(lessonProvider(widget.lessonId));

    // Open straight into the lesson, or into the mode the learner asked to
    // remember. Other modes are one tap away under "Change study mode".
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_nudgeChecked) {        _nudgeChecked = true;
        _maybeShowAntiCrammingNudge();
        // Optional product analytics (records only with consent).
        ref.read(productTelemetryProvider).track(
          ProductEventKind.lessonEngaged,
          {'resource_id': widget.lessonId, 'mode': 'open'},
        );
      }
      if (!_openingModeChosen && ModalRoute.of(context)?.isCurrent == true) {
        _openingModeChosen = true;
        
        final savedMode = await getSavedStudyMode(widget.lessonId);
        if (!mounted) return;
        _launchSavedMode(savedMode ?? StudyModePreference.lesson);
      }
    });

    return lessonAsync.when(
      data: (lessonData) {
        final currentUserId = ref.watch(learnerIdProvider);
        final isOwner =
            currentUserId.isNotEmpty && lessonData.lesson.userId == currentUserId;
        // Sort content ONLY by order field (respecting lesson design), ignoring content types
        final contentList = <LessonContent>[...lessonData.lessonContent];
        contentList.sort((a, b) {
          // Sort ONLY by order field - this should give us the correct sequence from JSON
          return a.order.compareTo(b.order);
        });
        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    lessonData.lesson.title,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isOwner) ...[
                  const SizedBox(width: 8),
                  Container(
                    key: const Key('lesson_visibility_badge'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: lessonData.lesson.visibility == 'public'
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      lessonData.lesson.visibility == 'public'
                          ? 'Public'
                          : 'Private',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: lessonData.lesson.visibility == 'public'
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              const AudioPreferencesAction(),
              if (isOwner)
                IconButton(
                  key: const Key('lesson_visibility_action'),
                  icon: Icon(
                    lessonData.lesson.visibility == 'public'
                        ? Icons.lock_outline
                        : Icons.public,
                  ),
                  tooltip: lessonData.lesson.visibility == 'public'
                      ? 'Make private'
                      : 'Publish lesson',
                  onPressed: () => _toggleVisibility(lessonData.lesson),
                ),
              ShareWithCommunityAction(
                lessonId: widget.lessonId,
                lessonTitle: lessonData.lesson.title,
                isOwner: isOwner,
                tags: lessonData.lesson.tags,
              ),
              LearningHelpAction(
                lessonId: widget.lessonId,
                lessonTitle: lessonData.lesson.title,
                tags: lessonData.lesson.tags,
              ),
              LocalKeyPointsAction(lessonId: widget.lessonId),
              GeneratedLessonFeedbackAction(
                lessonId: widget.lessonId,
                tags: lessonData.lesson.tags,
              ),
              // Questions are stored against a server lesson id.
              if (lessonData.lesson.userId != bundledLessonOwner)
                IconButton(
                  key: const Key('lesson_in_context_qa_action'),
                  icon: const Icon(Icons.forum_outlined),
                  tooltip: 'Lesson Q&A & FAQs',
                  onPressed: () {
                    showInContextQaSheet(
                      context,
                      lessonId: widget.lessonId,
                      topicTitle: lessonData.lesson.title,
                      service: ref.read(communityQaServiceProvider),
                      answerHistoryEnabled: ref.read(answerRevisionsFeatureEnabledProvider),
                      educatorProfilesEnabled: ref.read(educatorProfilesFeatureEnabledProvider),
                    );
                  },
                ),
              IconButton(
                icon: const Icon(Icons.swap_horiz),
                tooltip: 'Change study mode',
                onPressed: () async {
                  await clearStudyMode(widget.lessonId);
                  if (mounted) _showModeDialog();
                },
              ),
              Consumer(
                builder: (context, ref, _) {
                  final timerEnabled =
                      ref.watch(timerProvider.select((s) => s.enabled));
                  final timerNotifier = ref.read(timerProvider.notifier);
                  return IconButton(
                    icon: Icon(
                      Icons.timer,
                      color: timerEnabled
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    tooltip: timerEnabled ? 'Disable Timer' : 'Enable Timer',
                    onPressed: () =>
                        timerNotifier.toggleEnabled(!timerEnabled),
                  );
                },
              ),
              if (lessonData.lesson.visibility == 'public')
                IconButton(
                  icon: const Icon(Icons.share),
                  tooltip: 'Share lesson link',
                  onPressed: () async {
                  final url = Uri.base.removeFragment().replace(path: '/lesson/${widget.lessonId}').toString();
                  final didShare = await shareText(url, title: 'Lesson Link');
                  if (!didShare) {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (mounted && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Lesson link copied!'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.download),
                tooltip: 'Download for offline',
                onPressed: () {
                  ref.read(offlineProvider.notifier).cacheLesson(lessonData.lesson);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Lesson downloaded for offline use'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
              ),
              // Manual completion (goal management, 2026-10-11). Moved here
              // from the retired LessonCard menu (code-efficiency plan §14).
              Consumer(
                builder: (context, ref, _) {
                  final isCompleted = (ref
                              .watch(lessonProgressProvider(widget.lessonId))
                              .valueOrNull ??
                          0.0) >=
                      1.0;
                  return PopupMenuButton<String>(
                    key: const Key('lesson-more-menu'),
                    tooltip: 'More options',
                    onSelected: (value) async {
                      if (value != 'toggle_complete') return;
                      await toggleLessonCompletion(
                        ref,
                        lessonId: widget.lessonId,
                        currentCompleted: isCompleted,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isCompleted
                                  ? 'Marked "${lessonData.lesson.title}" as incomplete'
                                  : 'Marked "${lessonData.lesson.title}" as completed',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        key: const Key('lesson-toggle-complete'),
                        value: 'toggle_complete',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isCompleted
                                  ? Icons.check_circle
                                  : Icons.check_circle_outline,
                              size: 20,
                              color: isCompleted
                                  ? Colors.green
                                  : Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(isCompleted
                                  ? 'Mark as incomplete'
                                  : 'Mark as completed'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
          body: Consumer(
            builder: (context, ref, _) {
              final timerEnabled = ref.watch(timerProvider.select((s) => s.enabled));
              // A teaching-only lesson has lesson_blocks but no terms,
              // questions or concepts: it still opens in the reader. Only a
              // lesson with neither shows the empty state.
              final blocksOnly = contentList.isEmpty
                  ? ref.watch(unifiedLessonProvider(widget.lessonId))
                  : null;
              final waitingForBlocks = blocksOnly != null &&
                  !blocksOnly.hasValue &&
                  !blocksOnly.hasError;
              final nothingToShow = blocksOnly != null &&
                  (blocksOnly.valueOrNull?.blocks.isEmpty ?? true);
              return Column(
                children: [
                  if (timerEnabled) const TimerWidget(),
                  AiProvenanceNote(
                    lessonId: widget.lessonId,
                    tags: lessonData.lesson.tags,
                    isOwner: isOwner,
                  ),
                  Expanded(
                    child: waitingForBlocks
                        ? const Center(child: CircularProgressIndicator())
                        : nothingToShow
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.auto_stories_outlined,
                                  size: 64,
                                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No content available',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'This lesson does not contain any study materials yet.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          )
                        : _isLessonMode
                            ? Consumer(
                                builder: (context, ref, _) {
                                  final unifiedAsync = ref.watch(unifiedLessonProvider(widget.lessonId));
                                  return unifiedAsync.when(
                                    data: (unified) => ActiveLessonStudyCapture(
                                      lessonId: widget.lessonId,
                                      child: RichLessonReader(
                                        unifiedLesson: unified,
                                        embedded: true,
                                        onCompleted: _onLessonComplete,
                                        onVisibleBlockChanged: (id) => ref
                                            .read(readingBlockProvider(widget.lessonId).notifier)
                                            .state = id,
                                        initialBlockId: ref.read(
                                          pendingReturnBlockProvider(widget.lessonId),
                                        ),
                                        onInitialBlockHandled: () => ref
                                            .read(pendingReturnBlockProvider(widget.lessonId).notifier)
                                            .state = null,
                                        // Practice only: feeds dismissible
                                        // help suggestions, never progress.
                                        onPracticeAnswered: (itemId, correct) =>
                                            recordLessonPractice(
                                              ref,
                                              widget.lessonId,
                                              itemId,
                                              correct,
                                            ),
                                        // Phase 6: null while learning.hints
                                        // is off, so no hint is shown.
                                        hintFor: ref.watch(
                                          practiceHintLookupProvider,
                                        ),
                                        onHintOpened: (itemId) =>
                                            recordLessonHintOpened(
                                              ref,
                                              widget.lessonId,
                                              itemId,
                                            ),
                                      ),
                                    ),
                                    loading: () => const Center(child: CircularProgressIndicator()),
                                    error: (_, __) => ActiveLessonStudyCapture(
                                      lessonId: widget.lessonId,
                                      child: LessonContentPager(
                                        key: ValueKey(_restartCounter),
                                        contentList: contentList,
                                        onLessonComplete: _onLessonComplete,
                                      ),
                                    ),
                                  );
                                },
                              )
                            : Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.school,
                                      size: 64,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'Ready to read the lesson?',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 16),
                                    FilledButton(
                                      key: const Key('lesson-open-reader'),
                                      onPressed: () => _launchSavedMode(
                                        StudyModePreference.lesson,
                                      ),
                                      child: const Text('Open lesson'),
                                    ),
                                  ],
                                ),
                              ),
                  ),
                ],
              );
            },
          ),
          floatingActionButton: const GlobalVoiceFAB(heroTag: "lessonVoiceFAB"),
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        appBar: AppBar(),
        body: ErrorRetryView(
          message: 'Failed to load lesson',
          error: error,
          showDetails: kDebugMode,
          onRetry: () => ref.invalidate(lessonProvider(widget.lessonId)),
        ),
      ),
    );
  }

  Future<void> _onLessonComplete() async {
    if (_completionInFlight || _completionHandled) return;
    _completionInFlight = true;
    final providers = ProviderScope.containerOf(context, listen: false);
    try {
      // Completion becomes visible only after durable local persistence.
      await ref.read(studyProvider.notifier).markLessonAsCompleted(widget.lessonId);
    } catch (error) {
      _completionInFlight = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not save lesson completion. Please retry.'),
        ));
      }
      return;
    }
    _completionInFlight = false;
    // Learn stays open underneath, so it must be told to move on.
    refreshLessonProgress(providers.invalidate, widget.lessonId);
    if (!mounted) return;
    _completionHandled = true;

    // Server-awarded XP; shown in the summary when it arrives, never blocks it.
    final xpClaim = ref
        .read(activityXpRecorderProvider)
        .record(ActivityXpKind.lessonComplete, widget.lessonId);

    // Trigger celebration (confetti + haptic)
    HapticUtils.milestone();
    CelebrationOverlay.trigger(ref, CelebrationType.lessonComplete);
    
    // Get study state for score information
    final studyState = ref.read(studyProvider);
    final totalMCQs = studyState.correctAnswers + studyState.incorrectAnswers;
    final hasQuestions = totalMCQs > 0;
    
    // Show completion dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Lesson Complete!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Great job! You have completed this lesson.'),
            if (hasQuestions) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Quiz Performance:',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Score: ${studyState.correctAnswers}/$totalMCQs (${((studyState.correctAnswers / totalMCQs) * 100).round()}%)',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            FutureBuilder<ActivityXpResult?>(
              future: xpClaim,
              builder: (context, snapshot) => Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SessionXpSummary(result: snapshot.data),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context), // Just close dialog to review
            child: const Text('Review'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              // Reset study session scores for fresh lesson tracking
              ref.read(studyProvider.notifier).resetStudySession();
              setState(() {
                _restartCounter++; // Increment to force rebuild
                _isLessonMode = true; // Ensure lesson mode is active
              });
              
              // Check if auto hands-free for lessons is enabled on restart
              _checkAutoEnableLessonHandsFree();
            },
            child: const Text('Restart'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              // Leave the lesson only if it is still the current page. When
              // the reader has already closed it, a second pop removed the
              // Learn page itself and left a blank screen (found 2026-11-30).
              if (!mounted) return;
              final lessonRoute = ModalRoute.of(this.context);
              if (lessonRoute != null && lessonRoute.isCurrent) {
                Navigator.of(this.context).pop();
              }
            },
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

}
