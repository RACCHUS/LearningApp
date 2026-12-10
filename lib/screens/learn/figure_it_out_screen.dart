import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_interview.dart';
import 'package:learning_pwa/screens/library/catalog_source.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// "Help me figure it out" from the Learn zero state (docs/ui/learn.md §5.1A).
///
/// Optional and never blocking: every step can be left with Back, and the
/// learner always picks the result. Nothing is written or started here.
///
/// Two branches:
/// - "I don't know what I want yet": one question, then Library filtered to
///   matching options (or the reading path).
/// - "I know my goal, not what I'm missing": find the goal, then open it to
///   take its short check (DiagnosticLaunchBanner) where it has one. The
///   search also finds jobs, from the O*NET job list that ships with the app
///   (searched on the device), and opens the job's page.
///
/// With `learning.goal_finder` on, [FigureItOutInterview] is shown instead
/// (FIO-2); this screen is the switch's safe OFF fallback.
///
/// FIO-0 (LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md §15): no answer
/// leads to an empty list. Exam, certification and course answers are hidden
/// when Library would show nothing for them, and "Prepare for a job or
/// career" opens the job search instead of a list of career goals.
class FigureItOutScreen extends ConsumerStatefulWidget {
  const FigureItOutScreen({super.key, this.start = const FigureItOutStart()});

  /// Where the interview starts (switch on only; see [FigureItOutStart]).
  final FigureItOutStart start;

  @override
  ConsumerState<FigureItOutScreen> createState() => _FigureItOutScreenState();
}

enum _Branch { unsure, knowGoal, findJob }

class _FigureItOutScreenState extends ConsumerState<FigureItOutScreen> {
  _Branch? _branch;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _back() {
    if (_branch == _Branch.findJob) {
      setState(() {
        _branch = _Branch.unsure;
        _query = '';
        _searchController.clear();
      });
    } else if (_branch != null) {
      setState(() {
        _branch = null;
        _query = '';
        _searchController.clear();
      });
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/learn');
    }
  }

  @override
  Widget build(BuildContext context) {
    // learning.goal_finder (FIO-2): the interview replaces this screen.
    if (ref.watch(goalFinderEnabledProvider)) {
      return FigureItOutInterview(start: widget.start);
    }
    final Widget body = switch (_branch) {
      null => _StartChoices(
        onUnsure: () => setState(() => _branch = _Branch.unsure),
        onKnowGoal: () => setState(() => _branch = _Branch.knowGoal),
      ),
      _Branch.unsure => _UnsureQuestion(
        onFindJob: () => setState(() => _branch = _Branch.findJob),
      ),
      _Branch.knowGoal || _Branch.findJob => _GoalFinder(
        key: ValueKey(_branch),
        jobsFirst: _branch == _Branch.findJob,
        controller: _searchController,
        query: _query,
        onQueryChanged: (value) => setState(() => _query = value.trim()),
      ),
    };

    return PopScope(
      canPop: _branch == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            key: const Key('figure-back-button'),
            onPressed: _back,
          ),
          title: const Text('Help me figure it out'),
          // Help stays in the top-right chrome on every screen.
          actions: const [HelpAction()],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(DesignTokens.space4),
                children: [body],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StartChoices extends StatelessWidget {
  final VoidCallback onUnsure;
  final VoidCallback onKnowGoal;

  const _StartChoices({required this.onUnsure, required this.onKnowGoal});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Where are you starting from?',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        Text(
          'Pick the one that fits. You can go back at any time, and nothing '
          'starts until you choose something.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: DesignTokens.space5),
        _ChoiceCard(
          key: const Key('figure-unsure-choice'),
          icon: Icons.explore_outlined,
          title: "I don't know what I want yet",
          subtitle: 'Answer one question and see options to choose from.',
          onTap: onUnsure,
        ),
        const SizedBox(height: DesignTokens.space3),
        _ChoiceCard(
          key: const Key('figure-know-goal-choice'),
          icon: Icons.track_changes_rounded,
          title: "I know my goal, not what I'm missing",
          subtitle: 'Find your goal and take its short check, if it has one.',
          onTap: onKnowGoal,
        ),
        const SizedBox(height: DesignTokens.space5),
        Center(
          child: TextButton(
            key: const Key('figure-browse-all-link'),
            onPressed: () => context.go('/library'),
            child: const Text('Skip this and browse everything →'),
          ),
        ),
      ],
    );
  }
}

/// The options map onto Library's existing category filters (`?type=`), so
/// every suggestion is something the Library can actually list. An option
/// whose list is known to be empty is left out; while that can't be told
/// (loading, or the check failed) it stays, as before.
class _UnsureQuestion extends ConsumerWidget {
  const _UnsureQuestion({required this.onFindJob});

  final VoidCallback onFindJob;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    void openReadingPath() {
      if (ref.read(preReaderProvider).enabled) {
        context.go('/literacy');
      } else {
        context.push('/literacy/who');
      }
    }

    final showExam = _libraryWouldList(
      ref,
      types: const [TargetType.standardizedExam, TargetType.licensureExam],
    );
    final showCertification = _libraryWouldList(
      ref,
      type: TargetType.certification,
    );
    final showCourse = _libraryWouldList(ref, type: TargetType.course);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'What would help you most?',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        Text(
          "You'll see matching options in Library. Nothing starts until you "
          'pick one.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
        if (showExam) ...[
          _ChoiceCard(
            key: const Key('figure-option-exam'),
            icon: Icons.edit_note_rounded,
            title: 'Pass an exam',
            subtitle: 'For example, exams that earn college credit.',
            onTap: () => context.go('/library?type=exam'),
          ),
          const SizedBox(height: DesignTokens.space2),
        ],
        if (showCertification) ...[
          _ChoiceCard(
            key: const Key('figure-option-certification'),
            icon: Icons.workspace_premium_outlined,
            title: 'Earn a certification for work',
            subtitle: 'Credentials you can show an employer.',
            onTap: () => context.go('/library?type=certification'),
          ),
          const SizedBox(height: DesignTokens.space2),
        ],
        _ChoiceCard(
          key: const Key('figure-option-career'),
          icon: Icons.work_outline_rounded,
          title: 'Prepare for a job or career',
          subtitle: 'Find the job and see what it takes to get there.',
          onTap: onFindJob,
        ),
        const SizedBox(height: DesignTokens.space2),
        if (showCourse) ...[
          _ChoiceCard(
            key: const Key('figure-option-course'),
            icon: Icons.menu_book_outlined,
            title: 'Take a course',
            subtitle: 'Structured courses, from the basics up.',
            onTap: () => context.go('/library?type=course'),
          ),
          const SizedBox(height: DesignTokens.space2),
        ],
        _ChoiceCard(
          key: const Key('figure-option-reading'),
          icon: Icons.menu_book_rounded,
          title: 'Learn to read and write',
          // Never name the problem (non-reader research rule 2).
          subtitle: 'Learn with pictures and sound',
          onTap: openReadingPath,
        ),
        const SizedBox(height: DesignTokens.space2),
        _ChoiceCard(
          key: const Key('figure-option-browse'),
          icon: Icons.search_rounded,
          title: 'Something else',
          subtitle: 'Browse or search everything.',
          onTap: () => context.go('/library'),
        ),
      ],
    );
  }
}

/// False only when Library's list for this filter is known to be empty: the
/// same trusted catalog and "has something to study" rule Library uses while
/// browsing. True while loading or when either check failed.
bool _libraryWouldList(
  WidgetRef ref, {
  TargetType? type,
  List<TargetType>? types,
}) {
  final targets = ref
      .watch(targetsListProvider((type: type, types: types, search: null)))
      .valueOrNull;
  final withContent = ref.watch(targetIdsWithContentProvider).valueOrNull;
  if (targets == null || withContent == null) return true;
  return targets.any(
    (t) =>
        (types == null || types.contains(t.targetType)) &&
        CatalogSource.trusted.shows(t, userId: null) &&
        withContent.contains(t.id),
  );
}

class _GoalFinder extends ConsumerWidget {
  final bool jobsFirst;
  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onQueryChanged;

  const _GoalFinder({
    super.key,
    required this.jobsFirst,
    required this.controller,
    required this.query,
    required this.onQueryChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final searching = query.length >= 2;

    // Heading, field and results each get a fixed semantics container, so
    // typing and results appearing never restructure the field's node. When
    // they shared one, Flutter web replaced or re-parented the browser input
    // while the learner typed and letters were lost (found by the Playwright
    // walk, 2026-12-06).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                jobsFirst ? 'Which job?' : 'Which goal?',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: DesignTokens.space2),
              Text(
                jobsFirst
                    ? "Type a job. Its page shows what the work involves, "
                          'programs that teach it and the licences or '
                          'certifications it may need.'
                    : "Open your goal. If it has a short check, you'll find "
                          "'Take Diagnostic' on its page, and the results show "
                          'which topics need work. Not every goal has a check '
                          'yet. You can also type a job.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
        Semantics(
          container: true,
          child: TextField(
            key: const Key('figure-goal-search'),
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              labelText: jobsFirst
                  ? 'Search for a job'
                  : 'Search for your exam, certification, course or job',
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        Semantics(
          container: true,
          child: searching
              ? _GoalResults(query: query, jobsFirst: jobsFirst)
              : const SizedBox(),
        ),
      ],
    );
  }
}

class _GoalResults extends ConsumerWidget {
  final String query;
  final bool jobsFirst;

  const _GoalResults({required this.query, required this.jobsFirst});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final targetsAsync = ref.watch(
      targetsListProvider((type: null, types: null, search: query)),
    );
    final withContent = ref.watch(targetIdsWithContentProvider).valueOrNull;
    // Jobs come from the O*NET list that ships with the app, so what the
    // learner types is searched on the device and never sent anywhere.
    final jobsAsync = ref.watch(onetJobWordsProvider);
    // Other names ("RN", "staff nurse"), read when a search first opens. If
    // they can't be read, titles are still searched.
    final finderAsync = ref.watch(jobFinderProvider);
    final words = jobsAsync.valueOrNull;
    final jobs = words == null
        ? const <JobMatch>[]
        : findJobs(
            words,
            finderAsync.valueOrNull,
            query,
            limit: jobsFirst ? 8 : 5,
          );

    if (targetsAsync.isLoading ||
        jobsAsync.isLoading ||
        finderAsync.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(DesignTokens.space4),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    // Same trusted default as Library, and only goals with something to
    // study when that could be checked.
    final goals = (targetsAsync.valueOrNull ?? const <LearningTarget>[])
        .where((t) => CatalogSource.trusted.shows(t, userId: null))
        .where((t) => withContent == null || withContent.contains(t.id))
        .take(8)
        .toList();

    if (goals.isEmpty && jobs.isEmpty) {
      final failed = targetsAsync.hasError && jobsAsync.hasError;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            failed
                ? "Couldn't search right now. Try again, or browse Library."
                : jobsFirst
                ? 'No jobs match "$query". Try another name for the job, '
                      'or browse Library.'
                : 'Nothing matches "$query". Try other words, or browse '
                      'Library.',
            style: theme.textTheme.bodyMedium,
          ),
          TextButton(
            key: const Key('figure-goal-browse-link'),
            onPressed: () => context.go(
              '/library?search=${Uri.encodeQueryComponent(query)}',
            ),
            child: const Text('Search Library →'),
          ),
        ],
      );
    }

    final goalSection = [
      if (goals.isNotEmpty) ...[
        _ResultsHeading(jobsFirst ? 'Goals you can study here' : 'Goals'),
        for (final target in goals)
          Card(
            key: Key('figure-goal-result-${target.id}'),
            child: ListTile(
              title: Text(target.title),
              subtitle: Text(target.targetType.displayName),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/target/${target.id}'),
            ),
          ),
      ],
    ];
    final jobSection = [
      if (jobs.isNotEmpty) ...[
        _ResultsHeading(
          'Jobs',
          subtitle:
              'What the work involves, programs that teach it, and licences '
              'or certifications it may need.',
        ),
        for (final match in jobs)
          Card(
            key: Key('figure-job-result-${match.job.code}'),
            child: ListTile(
              leading: const Icon(Icons.work_outline_rounded),
              title: Text(match.job.title),
              subtitle: match.alsoCalled == null
                  ? null
                  : Text('Also called ${match.alsoCalled}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  context.push('/taxonomy/occupation/${match.job.code}'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: DesignTokens.space1),
          child: Text(
            jobsAsync.requireValue.credit,
            key: const Key('figure-onet-credit'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: jobsFirst
          ? [...jobSection, ...goalSection]
          : [...goalSection, ...jobSection],
    );
  }
}

class _ResultsHeading extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _ResultsHeading(this.title, {this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        top: DesignTokens.space3,
        bottom: DesignTokens.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.space4),
          child: Row(
            children: [
              Icon(icon, size: 28, color: theme.colorScheme.primary),
              const SizedBox(width: DesignTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
