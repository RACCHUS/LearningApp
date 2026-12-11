import 'package:learning_pwa/screens/companion/add_resource_screen.dart';
import 'package:learning_pwa/screens/companion/companion_for_link_screen.dart';
import 'package:learning_pwa/screens/companion/companion_screen.dart';
import 'package:learning_pwa/screens/settings_screen.dart';
import 'package:learning_pwa/screens/governance/moderation_queue_screen.dart'
    deferred as moderation_queue;
import 'package:learning_pwa/screens/governance/cost_observability_screen.dart'
    deferred as cost_observability;
import 'package:learning_pwa/screens/governance/product_analytics_overview_screen.dart'
    deferred as product_analytics_overview;
import 'package:learning_pwa/screens/governance/feature_control_center_screen.dart'
    deferred as feature_control_center;
import 'package:learning_pwa/screens/governance/coverage_matrix_screen.dart'
    deferred as coverage_matrix;
import 'package:learning_pwa/screens/governance/curriculum_freshness_screen.dart'
    deferred as curriculum_freshness;
import 'package:learning_pwa/screens/governance/goal_requests_review_screen.dart'
    deferred as goal_requests_review;
import 'package:learning_pwa/screens/governance/prompt_pack_signals_screen.dart'
    deferred as prompt_pack_signals;
import 'package:learning_pwa/screens/governance/learner_signals_screen.dart'
    deferred as learner_signals;
import 'package:learning_pwa/screens/governance/companion_outcome_screen.dart'
    deferred as companion_outcome;
import 'package:learning_pwa/screens/governance/support_summary_screen.dart'
    deferred as support_summary;
import 'package:learning_pwa/screens/governance/school_agreements_screen.dart'
    deferred as school_agreements;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/screens/lessons/create_lesson_screen.dart';
import 'package:learning_pwa/screens/lesson_editor_screen.dart'
    deferred as lesson_editor;
import 'package:learning_pwa/screens/course_builder_screen.dart'
    deferred as course_builder;
import 'package:learning_pwa/screens/study/lesson_screen.dart';
import 'package:learning_pwa/screens/study/study_set_screen.dart';
import 'package:learning_pwa/screens/lessons/lesson_selection_screen.dart';
import 'package:learning_pwa/screens/auth/login_screen.dart';
import 'package:learning_pwa/screens/profile_screen.dart';
import 'package:learning_pwa/screens/test/hands_free_test_screen.dart'
    deferred as hands_free_test;
import 'package:learning_pwa/screens/course_management_screen.dart';
import 'package:learning_pwa/screens/courses/course_detail_screen.dart';
import 'package:learning_pwa/screens/study_sets/content_picker_screen.dart';
import 'package:learning_pwa/screens/study_sets/saved_study_sets_screen.dart';
import 'package:learning_pwa/screens/words/word_learning_screen.dart';
import 'package:learning_pwa/screens/words/word_transfer_screen.dart';
import 'package:learning_pwa/screens/people/child_profile_summary_screen.dart';
import 'package:learning_pwa/screens/people/join_group_screen.dart';
import 'package:learning_pwa/screens/people/organisation_screen.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/screens/people/person_summary_screen.dart';
import 'package:learning_pwa/screens/people/school_class_screen.dart';
import 'package:learning_pwa/screens/people/school_join_screen.dart';
import 'package:learning_pwa/screens/progress/progress_screen.dart';
import 'package:learning_pwa/screens/skills/skills_profile_screen.dart';
import 'package:learning_pwa/screens/skills/skill_detail_screen.dart';
import 'package:learning_pwa/screens/assessment/assessment_screen.dart';
import 'package:learning_pwa/screens/assessment/diagnostic_assessment_screen.dart';
import 'package:learning_pwa/screens/settings/reset_center_screen.dart'
    deferred as reset_center;
import 'package:learning_pwa/screens/settings/connect_assistant_screen.dart'
    deferred as connect_assistant;
import 'package:learning_pwa/screens/settings/connected_assistants_screen.dart'
    deferred as connected_assistants;
import 'package:learning_pwa/screens/settings/delete_account_screen.dart'
    deferred as delete_account;
import 'package:learning_pwa/screens/resume/resume_builder_screen.dart'
    deferred as resume_builder;
import 'package:learning_pwa/screens/pathways/schools_programs_screen.dart'
    deferred as schools_programs;
import 'package:learning_pwa/screens/pathways/pathway_topic_screen.dart'
    deferred as pathway_topic;
import 'package:learning_pwa/screens/put_to_use/put_it_to_use_screen.dart'
    deferred as put_it_to_use;
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/screens/settings/product_analytics_privacy_screen.dart'
    deferred as product_analytics_privacy;
import 'package:learning_pwa/screens/settings/freshness_reports_screen.dart';
import 'package:learning_pwa/screens/learn/goal_requests_screen.dart';
import 'package:learning_pwa/screens/settings/motivation_settings_screen.dart';
import 'package:learning_pwa/screens/settings/study_reminders_screen.dart';
import 'package:learning_pwa/screens/lessons/manual_generation_v2_screen.dart';
import 'package:learning_pwa/screens/governance/contribution_review_screen.dart';
import 'package:learning_pwa/screens/governance/check_dispute_review_screen.dart';
import 'package:learning_pwa/screens/governance/resource_nominations_screen.dart';
import 'package:learning_pwa/screens/community/community_lessons_screen.dart';
import 'package:learning_pwa/screens/community/wanted_board_screen.dart';
import 'package:learning_pwa/screens/lessons/guided_generation_screen.dart'
    deferred as guided_generation;
import 'package:learning_pwa/screens/learn/learn_screen.dart';
import 'package:learning_pwa/screens/library/library_screen.dart';
import 'package:learning_pwa/screens/courses/course_outline_screen.dart';
import 'package:learning_pwa/screens/targets/target_detail_screen.dart';
import 'package:learning_pwa/screens/targets/target_outline_screen.dart';
import 'package:learning_pwa/screens/targets/target_simulation_screen.dart';
import 'package:learning_pwa/screens/overview/overview_tour_screen.dart';
import 'package:learning_pwa/models/learning_strategy.dart';
import 'package:learning_pwa/screens/concepts/concept_detail_screen.dart';
import 'package:learning_pwa/screens/learn/start_learning_screen.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/screens/learn/interest_quiz_screen.dart';
import 'package:learning_pwa/screens/learn/ai_chat_screen.dart';
import 'package:learning_pwa/screens/learn/self_check_screen.dart';
import 'package:learning_pwa/screens/learn/topic_screen.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/screens/learn/your_plans_screen.dart';
import 'package:learning_pwa/screens/review_screen.dart';
import 'package:learning_pwa/screens/taxonomy/taxonomy_explorer_screen.dart'
    deferred as taxonomy_explorer;
import 'package:learning_pwa/screens/taxonomy/occupation_detail_screen.dart'
    deferred as occupation_detail;
import 'package:learning_pwa/screens/literacy/basics_check_screen.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/life_milestones_screen.dart';
import 'package:learning_pwa/screens/literacy/life_domains_screen.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/screens/literacy/watch_how_screen.dart';
import 'package:learning_pwa/screens/literacy/what_do_you_want_screen.dart';
import 'package:learning_pwa/screens/literacy/who_is_learning_screen.dart';
import 'package:learning_pwa/screens/simulation/simulation_screen.dart'
    deferred as simulation_screen;
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/simulation_activity.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/widgets/account/guest_adoption_prompt.dart';
import 'package:learning_pwa/widgets/app_shell.dart';
import 'package:learning_pwa/widgets/content/freshness_report_back.dart';
import 'package:learning_pwa/widgets/goal_finder/ask_us_to_add_this.dart';
import 'package:learning_pwa/widgets/goal_finder/goal_request_report_back.dart';
import 'package:learning_pwa/widgets/site_feature_refresh_observer.dart';
import 'package:learning_pwa/widgets/deferred_loader_widget.dart';
import 'package:learning_pwa/widgets/governance/admin_only_gate.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/simulation/simulation_navigation.dart';
import 'package:learning_pwa/widgets/software_learning/excel_upload_card.dart';
import 'package:learning_pwa/screens/community/educator_profile_screen.dart';

/// Builds the deferred simulation route. [loader] is injectable so the
/// load-failure return path can be tested end to end.
Widget buildSimulationRoute({
  required String simulationId,
  required String version,
  LibraryLoader? loader,
  VoidCallback? onLoadFailed,
}) {
  return DeferredLoaderWidget(
    loader: () async {
      try {
        await (loader ?? simulation_screen.loadLibrary)();
      } catch (_) {
        onLoadFailed?.call();
        rethrow;
      }
    },
    // Keyed so switching between simulations on this route rebuilds the
    // screen and ends the previous session instead of reusing stale state.
    builder: () => simulation_screen.SimulationScreen(
      key: ValueKey('simulation/$simulationId/$version'),
      simulationId: simulationId,
      version: version,
    ),
    errorBuilder: (context, error) => Scaffold(
      appBar: AppBar(
        title: const Text('Interactive practice unavailable'),
        actions: const [HelpAction()],
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'The simulation could not load. Return to the lesson '
              'and use its alternative activity.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('simulation-load-failure-return'),
              onPressed: () => leaveSimulation(context),
              child: const Text('Return to lesson'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A page that appears and leaves at once, with no slide.
///
/// Used for the app shell and for every screen outside it that the app opens
/// with `go`, which replaces the stack (and so the shell) instead of adding
/// to it. With a slide, the old shell stays mounted until the new screen has
/// finished sliding in; a browser Back in that moment mounts a second shell
/// whose navigator has the same GlobalKey, and Flutter drops Learn's page,
/// leaving a blank screen with only the bottom navigation. Screens opened
/// with `push` keep their slide: the shell stays underneath them.
/// test/providers/router_back_during_transition_test.dart finds every `go`
/// target in lib/ and checks it uses this.
Page<void> instantPage(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, child: child);

/// [builder] as an instant page builder (see [instantPage]).
GoRouterPageBuilder instant(GoRouterWidgetBuilder builder) =>
    (context, state) => instantPage(state, builder(context, state));

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/learn',
    routes: [
      // Persistent three-destination shell: Learn | Library | Progress.
      ShellRoute(
        pageBuilder: (context, state, child) => instantPage(
          state,
          SiteFeatureRefreshObserver(
            child: FreshnessReportBack(
              child: GoalRequestReportBack(
                child: GuestAdoptionPrompt(child: AppShell(child: child)),
              ),
            ),
          ),
        ),
        routes: [
          GoRoute(
            path: '/learn',
            name: 'learn',
            builder: (context, state) => const LearnScreen(),
          ),
          GoRoute(
            path: '/library',
            name: 'library',
            builder: (context, state) => LibraryScreen(
              initialQuery: state.uri.queryParameters['search'],
              initialType: state.uri.queryParameters['type'],
            ),
          ),
          GoRoute(
            path: '/progress',
            name: 'progress-dashboard',
            builder: (context, state) => const ProgressScreen(),
          ),
        ],
      ),

      // Progress › People (Manager mode). Each screen shows nothing while
      // people.manager_mode is off; the server refuses every call then too.
      GoRoute(
        path: '/progress/people',
        name: 'people',
        pageBuilder: instant((context, state) => const PeopleScreen()),
      ),
      GoRoute(
        path: '/progress/people/join',
        name: 'people-join',
        builder: (context, state) =>
            JoinGroupScreen(code: state.uri.queryParameters['code']),
      ),
      // A parent's view of one child's profile (people.child_profiles); the
      // server checks the caller is its parent. Before the person route.
      GoRoute(
        path: '/progress/people/child/:profileId',
        name: 'people-child',
        builder: (context, state) => ChildProfileSummaryScreen(
          profileId: state.pathParameters['profileId']!,
        ),
      ),
      // Organisations (people.organisations): staff and teams, and a staff
      // invitation. Before the person route, which would match them too.
      GoRoute(
        path: '/progress/people/org-join',
        name: 'people-org-join',
        builder: (context, state) =>
            JoinOrganisationScreen(code: state.uri.queryParameters['code']),
      ),
      GoRoute(
        path: '/progress/people/org/:organisationId',
        name: 'people-org',
        pageBuilder: instant(
          (context, state) => OrganisationScreen(
            organisationId: state.pathParameters['organisationId']!,
          ),
        ),
      ),
      // Schools (people.schools, Phase 7): the join link, a teacher's class
      // and one student. Before the person route, which would match them.
      GoRoute(
        path: '/progress/people/school-join',
        name: 'people-school-join',
        builder: (context, state) =>
            SchoolJoinScreen(code: state.uri.queryParameters['code']),
      ),
      GoRoute(
        path: '/progress/people/class/:classId',
        name: 'people-school-class',
        builder: (context, state) =>
            SchoolClassScreen(classId: state.pathParameters['classId']!),
      ),
      GoRoute(
        path: '/progress/people/class/:classId/:studentId',
        name: 'people-school-student',
        builder: (context, state) => SchoolStudentScreen(
          classId: state.pathParameters['classId']!,
          studentId: state.pathParameters['studentId']!,
        ),
      ),
      GoRoute(
        path: '/progress/people/:groupId/:learnerId',
        name: 'people-person',
        builder: (context, state) => PersonSummaryScreen(
          groupId: state.pathParameters['groupId']!,
          learnerId: state.pathParameters['learnerId']!,
        ),
      ),

      // Course outline — the single secondary destination from Learn for courses.
      GoRoute(
        path: '/course/:courseId/outline',
        name: 'course-outline',
        builder: (context, state) =>
            CourseOutlineScreen(courseId: state.pathParameters['courseId']!),
      ),

      // Target detail and outline routes (Learning Architecture v2)
      GoRoute(
        path: '/target/:targetId',
        name: 'target-detail',
        pageBuilder: instant(
          (context, state) =>
              TargetDetailScreen(targetId: state.pathParameters['targetId']!),
        ),
      ),
      GoRoute(
        path: '/target/:targetId/outline',
        name: 'target-outline',
        builder: (context, state) =>
            TargetOutlineScreen(targetId: state.pathParameters['targetId']!),
      ),
      // The link and title arrive in the query of the hash route, which is
      // part of the URL fragment and is never sent to a server.
      GoRoute(
        path: '/add-resource',
        name: 'add-resource',
        builder: (context, state) => AddResourceScreen(
          initialUrl: state.uri.queryParameters['url'],
          initialTitle: state.uri.queryParameters['title'],
        ),
      ),
      // Opened by the browser extension. As with /add-resource, the query is
      // inside the URL fragment and never reaches a server.
      GoRoute(
        path: '/companion-for',
        name: 'companion-for',
        builder: (context, state) => CompanionForLinkScreen(
          url: state.uri.queryParameters['url'],
          title: state.uri.queryParameters['title'],
        ),
      ),
      GoRoute(
        path: '/target/:targetId/companion/:resourceId',
        name: 'target-companion',
        builder: (context, state) => CompanionRouteScreen(
          targetId: state.pathParameters['targetId']!,
          resourceId: state.pathParameters['resourceId']!,
        ),
      ),
      GoRoute(
        path: '/overview/:targetId',
        name: 'subject-overview',
        builder: (context, state) {
          final rawMinutes = int.tryParse(
            state.uri.queryParameters['duration'] ?? '',
          );
          return OverviewTourScreen(
            targetSlugOrId: state.pathParameters['targetId']!,
            targetSlug: state.uri.queryParameters['slug'],
            initialPreset: OverviewDurationPreset.fromMinutes(rawMinutes),
          );
        },
      ),
      GoRoute(
        path: '/target/:targetId/diagnostic/:targetVersionId',
        name: 'target-diagnostic',
        builder: (context, state) => DiagnosticAssessmentScreen(
          targetId: state.pathParameters['targetId']!,
          targetVersionId: state.pathParameters['targetVersionId']!,
        ),
      ),
      GoRoute(
        path: '/target/:targetId/simulation/:targetVersionId',
        name: 'target-simulation',
        builder: (context, state) => TargetSimulationScreen(
          targetId: state.pathParameters['targetId']!,
          targetVersionId: state.pathParameters['targetVersionId']!,
        ),
      ),
      GoRoute(
        path: '/concept/:conceptId',
        name: 'concept-detail',
        builder: (context, state) =>
            ConceptDetailScreen(conceptId: state.pathParameters['conceptId']!),
      ),
      // Optional guided start from the Learn zero state (docs/ui/learn.md
      // §5.1A). Reads the catalog only; it never writes or starts anything.
      GoRoute(
        path: '/figure-it-out',
        name: 'figure-it-out',
        builder: (context, state) => FigureItOutScreen(
          start: FigureItOutStart.fromQuery(state.uri.queryParameters),
        ),
      ),
      // Our own checks (figure-it-out plan §10, FIO-11), behind
      // learning.goal_finder: the quick interest quiz and the "Can you do
      // this?" list from a goal's outline. Both offer only Library while the
      // switch is off.
      GoRoute(
        path: '/figure-it-out/quiz',
        name: 'figure-it-out-quiz',
        builder: (context, state) => InterestQuizScreen(
          who: QuizFor.parse(state.uri.queryParameters['who']),
        ),
      ),
      // One topic of the directory (figure-it-out plan §7, FIO-10): its
      // official credential and best free ways. Not available while
      // learning.goal_finder is off.
      GoRoute(
        path: '/figure-it-out/topic/:topicId',
        name: 'figure-it-out-topic',
        builder: (context, state) =>
            TopicScreen(topicId: state.pathParameters['topicId']!),
      ),
      GoRoute(
        path: '/figure-it-out/self-check/:targetId',
        name: 'figure-it-out-self-check',
        builder: (context, state) =>
            SelfCheckScreen(targetId: state.pathParameters['targetId']!),
      ),
      // Ask an AI chat about this (figure-it-out plan §9, FIO-12), behind
      // learning.ai_chat_handoff: the topic and the learner's answers are in
      // the URL fragment, which never reaches a server. Adults only; the page
      // says it is not available while the switch is off or on a child's
      // profile.
      GoRoute(
        path: '/figure-it-out/ai-chat',
        name: 'figure-it-out-ai-chat',
        builder: (context, state) => AiChatScreen(
          topic: state.uri.queryParameters['topic'],
          level: state.uri.queryParameters['level'],
          state: state.uri.queryParameters['state'],
        ),
      ),
      // Your plans from Help me figure it out (learning.goal_finder, FIO-3),
      // kept on this device. The screen sends you to Library while the
      // switch is off.
      GoRoute(
        path: '/your-plans',
        name: 'your-plans',
        builder: (context, state) => const YourPlansScreen(),
      ),
      GoRoute(
        path: '/start-learning',
        name: 'start-learning',
        builder: (context, state) {
          final title = state.uri.queryParameters['title'] ?? 'Learning Target';
          final rootTypeStr = state.uri.queryParameters['rootType'] ?? 'target';
          final rootId = state.uri.queryParameters['rootId'] ?? '';
          final emoji = state.uri.queryParameters['emoji'];
          final targetVersionId = state.uri.queryParameters['targetVersionId'];

          final rootType = ContextRootType.values.firstWhere(
            (e) => e.name == rootTypeStr,
            orElse: () => ContextRootType.target,
          );

          return StartLearningScreen(
            title: title,
            rootType: rootType,
            rootId: rootId,
            emoji: emoji,
            targetVersionId: targetVersionId,
          );
        },
      ),

      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        redirect: (context, state) => '/learn',
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        pageBuilder: instant((context, state) => const LoginScreen()),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        pageBuilder: instant((context, state) => const ProfileScreen()),
      ),
      // Legacy home surface, replaced by /learn. Kept only as a redirect
      // target so existing deep links and bookmarks keep working.
      GoRoute(path: '/', name: 'home', redirect: (context, state) => '/learn'),

      // The pictures path's first screen: who is learning (grown-up or child).
      GoRoute(
        path: '/literacy/who',
        name: 'literacy-who',
        pageBuilder: (context, state) =>
            instantPage(state, const WhoIsLearningScreen()),
      ),

      // The pictures path's "What do you want to do?" (figure-it-out plan
      // §13.2, FIO-5): grown-ups only, while learning.goal_finder is on. The
      // screen goes back to the start screen otherwise.
      GoRoute(
        path: WhatDoYouWantScreen.path,
        name: 'literacy-want',
        pageBuilder: (context, state) =>
            instantPage(state, const WhatDoYouWantScreen()),
      ),

      // The basics check inside the pictures path (figure-it-out plan §10.2,
      // FIO-11): sounds, letters and numbers by picture and sound. Goes to
      // the pictures path's start while learning.goal_finder is off.
      GoRoute(
        path: BasicsCheckScreen.path,
        name: 'literacy-basics-check',
        pageBuilder: (context, state) =>
            instantPage(state, const BasicsCheckScreen()),
      ),

      // The pictures path's "Watch how" demonstration (rule 35), opened with
      // `push` from who-is-learning and the start screen's helper menu.
      GoRoute(
        path: WatchHowScreen.path,
        name: 'literacy-watch',
        builder: (context, state) => WatchHowScreen(
          track: state.uri.queryParameters['who'] == 'child'
              ? PreReaderTrack.youth
              : PreReaderTrack.adult,
        ),
      ),

      // Foundational literacy route for pre-readers
      GoRoute(
        path: '/literacy',
        name: 'literacy',
        pageBuilder: (context, state) {
          final tab =
              state.uri.queryParameters['tab'] ??
              state.uri.queryParameters['section'];
          LiteracyHubSection? initialSection;
          if (tab == 'stories') {
            initialSection = LiteracyHubSection.stories;
          } else if (tab == 'diagnostic' || tab == 'placement') {
            initialSection = LiteracyHubSection.diagnostic;
          } else if (tab == 'blending' || tab == 'cvc') {
            initialSection = LiteracyHubSection.blending;
          } else if (tab == 'survival') {
            initialSection = LiteracyHubSection.survival;
          } else if (tab == 'id' || tab == 'personal') {
            initialSection = LiteracyHubSection.personalId;
          }
          return instantPage(
            state,
            FoundationalLiteracyScreen(
              initialSection: initialSection,
              // "The basics first, then your goal" opens its choice (FIO-5).
              openTile: state.uri.queryParameters['open'],
            ),
          );
        },
      ),

      // High-stakes US life milestones route (USCIS 2025, Florida DMV, GED Bridge)
      GoRoute(
        path: '/milestones',
        name: 'milestones',
        pageBuilder: instant((context, state) {
          final categoryParam = state.uri.queryParameters['category'];
          LifeMilestoneCategory initialCategory =
              LifeMilestoneCategory.citizenship;
          if (categoryParam == 'driver' || categoryParam == 'dmv') {
            initialCategory = LifeMilestoneCategory.driverLicense;
          } else if (categoryParam == 'ged') {
            initialCategory = LifeMilestoneCategory.gedBridge;
          }
          return LifeMilestonesScreen(initialCategory: initialCategory);
        }),
      ),

      // Practical life domains route (OSHA safety, FDA food, Healthcare, Cash & ATM)
      GoRoute(
        path: '/domains',
        name: 'domains',
        pageBuilder: instant((context, state) {
          final categoryParam = state.uri.queryParameters['category'];
          LifeDomainCategory initialCategory =
              LifeDomainCategory.workplaceSafety;
          if (categoryParam == 'food') {
            initialCategory = LifeDomainCategory.foodSafety;
          } else if (categoryParam == 'health' || categoryParam == 'firstaid') {
            initialCategory = LifeDomainCategory.healthcareFirstAid;
          } else if (categoryParam == 'cash' || categoryParam == 'atm') {
            initialCategory = LifeDomainCategory.financialAtm;
          }
          return LifeDomainsScreen(initialCategory: initialCategory);
        }),
      ),

      GoRoute(
        path: '/simulation/:simulationId/:version',
        name: 'simulation',
        builder: (context, state) {
          final id = state.pathParameters['simulationId']!;
          final version = state.pathParameters['version']!;
          return buildSimulationRoute(
            simulationId: id,
            version: version,
            onLoadFailed: () {
              if (isSimulationPreviewAllowed(
                    requested: simulationPreviewEnabled,
                  ) &&
                  SimulationActivityRegistry.supports(id, version)) {
                ref.read(productTelemetryProvider).simulationStarted(id)(
                  'failed',
                );
              }
            },
          );
        },
      ),

      GoRoute(
        path: '/software-practice/:exerciseId',
        name: 'software-practice',
        builder: (context, state) {
          if (!isSimulationPreviewAllowed(requested: true)) {
            return Scaffold(
              appBar: AppBar(
                title: const Text('Interactive Practice Unavailable'),
                actions: const [HelpAction()],
              ),
              body: const SafeArea(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Software practice is an experimental preview feature and is disabled in this build.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            );
          }
          final exerciseId =
              state.pathParameters['exerciseId'] ?? 'excel-budget-total-v1';
          return Scaffold(
            appBar: AppBar(
              title: const Text('Excel Guided Practice'),
              actions: const [HelpAction()],
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 840),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ExcelUploadCard(exerciseId: exerciseId),
                  ),
                ),
              ),
            ),
          );
        },
      ),

      // Create lesson route
      GoRoute(
        path: '/create-lesson',
        name: 'create-lesson',
        pageBuilder: instant((context, state) {
          final tabParam = state.uri.queryParameters['tab'];
          final contentParam = state.uri.queryParameters['content'];
          final nodeId = state.uri.queryParameters['nodeId'];
          final nodeTitle = state.uri.queryParameters['nodeTitle'];
          final targetVersionId = state.uri.queryParameters['targetVersionId'];
          final attachmentIntent =
              state.uri.queryParameters['attachmentIntent'];

          int initialTab = 0;
          int initialBuilderTab = 0;

          if (tabParam == 'json') {
            initialTab = 1;
          } else if (tabParam == 'manual') {
            initialTab = 2;
          }

          if (contentParam == 'mcq' || contentParam == 'question') {
            initialBuilderTab = 1;
          } else if (contentParam == 'concept') {
            initialBuilderTab = 2;
          } else {
            initialBuilderTab = 0;
          }

          return CreateLessonScreen(
            initialTabIndex: initialTab,
            initialBuilderTabIndex: initialBuilderTab,
            nodeId: nodeId,
            nodeTitle: nodeTitle,
            targetVersionId: targetVersionId,
            attachmentIntent: attachmentIntent,
          );
        }),
      ),

      // Course management route
      GoRoute(
        path: '/course-management',
        name: 'course-management',
        builder: (context, state) => const CourseManagementScreen(),
      ),

      // Course detail route
      GoRoute(
        path: '/courses/:courseId',
        name: 'course-detail',
        builder: (context, state) {
          final courseId = state.pathParameters['courseId']!;
          return CourseDetailScreen(courseId: courseId);
        },
      ),

      // Study lesson route - this will show lesson content
      GoRoute(
        path: '/lesson/:lessonId',
        name: 'study-lesson',
        pageBuilder: instant((context, state) {
          final lessonId = state.pathParameters['lessonId']!;
          return LessonScreen(lessonId: lessonId);
        }),
      ),

      // Alternative study modes could be added here
      GoRoute(
        path: '/lesson/:lessonId/study',
        name: 'lesson-study-mode',
        builder: (context, state) {
          final lessonId = state.pathParameters['lessonId']!;
          return LessonScreen(lessonId: lessonId);
        },
      ),
      GoRoute(
        path: '/study-set',
        name: 'study-set',
        pageBuilder: instant((context, state) {
          final idsParam = state.uri.queryParameters['ids'] ?? '';
          final setId =
              state.uri.queryParameters['setId'] ??
              state.uri.queryParameters['id'];
          final lessonIds = idsParam.isNotEmpty
              ? idsParam.split(',')
              : <String>[];
          return StudySetScreen(lessonIds: lessonIds, studySetId: setId);
        }),
      ),
      GoRoute(
        path: '/words/transfer',
        name: 'word-learning-transfer',
        builder: (context, state) => const WordTransferScreen(),
      ),
      GoRoute(
        path: '/words',
        name: 'word-learning',
        pageBuilder: (context, state) =>
            instantPage(state, const WordLearningScreen()),
      ),
      GoRoute(
        path: '/study-sets',
        name: 'study-sets',
        pageBuilder: instant((context, state) => const SavedStudySetsScreen()),
      ),
      GoRoute(
        path: '/review',
        name: 'review',
        builder: (context, state) {
          final contextId = state.uri.queryParameters['contextId'];
          final limitStr = state.uri.queryParameters['limit'];
          final limit = limitStr != null ? int.tryParse(limitStr) : null;
          final conceptsStr = state.uri.queryParameters['concepts'];
          final specificConceptIds =
              conceptsStr != null && conceptsStr.isNotEmpty
              ? conceptsStr.split(',').where((s) => s.isNotEmpty).toList()
              : null;
          return ReviewScreen(
            contextId: contextId,
            limit: limit,
            specificConceptIds: specificConceptIds,
          );
        },
      ),
      GoRoute(
        path: '/content-picker',
        name: 'content-picker',
        builder: (context, state) {
          final idsParam = state.uri.queryParameters['ids'] ?? '';
          final lessonIds = idsParam.isNotEmpty
              ? idsParam.split(',')
              : <String>[];
          final title = state.uri.queryParameters['title'];
          return ContentPickerScreen(lessonIds: lessonIds, title: title);
        },
      ),
      GoRoute(
        path: '/lesson-selection',
        name: 'lesson-selection',
        builder: (context, state) => const LessonSelectionScreen(),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        pageBuilder: instant((context, state) => const SettingsScreen()),
      ),
      GoRoute(
        path: '/settings/motivation',
        name: 'settings-motivation',
        builder: (context, state) => const MotivationSettingsScreen(),
      ),
      GoRoute(
        path: freshnessReportsRoute,
        name: 'settings-content-reports',
        builder: (context, state) => const FreshnessReportsScreen(),
      ),
      GoRoute(
        path: goalRequestsRoute,
        name: 'settings-asked-for',
        builder: (context, state) => const GoalRequestsScreen(),
      ),
      GoRoute(
        path: '/settings/reminders',
        name: 'settings-reminders',
        builder: (context, state) => const StudyRemindersScreen(),
      ),
      GoRoute(
        path: '/settings/privacy/analytics',
        name: 'product-analytics-privacy',
        builder: (context, state) => DeferredLoaderWidget(
          loader: product_analytics_privacy.loadLibrary,
          builder: () =>
              product_analytics_privacy.ProductAnalyticsPrivacyScreen(),
        ),
      ),
      // Résumé builder (learning.resume_builder). The screen leaves for
      // Library when the switch is off or on a child's profile.
      GoRoute(
        path: '/resume',
        name: 'resume-builder',
        builder: (context, state) => DeferredLoaderWidget(
          loader: resume_builder.loadLibrary,
          builder: () => resume_builder.ResumeBuilderScreen(),
        ),
      ),
      // Schools & programs (content.schools_and_programs). The screen shows
      // nothing while the switch is off or on a child's profile.
      GoRoute(
        path: '/schools-programs',
        name: 'schools-programs',
        builder: (context, state) => DeferredLoaderWidget(
          loader: schools_programs.loadLibrary,
          builder: () => schools_programs.SchoolsProgramsScreen(),
        ),
      ),
      // Training & apprenticeships (content.pathway_directory, NS-7).
      GoRoute(
        path: '/training-apprenticeships',
        name: 'training-apprenticeships',
        builder: (context, state) => DeferredLoaderWidget(
          loader: pathway_topic.loadLibrary,
          builder: () => pathway_topic.PathwayTopicScreen(
            topic: 'training',
            title: PathwayTexts.trainingTitle,
            intro: PathwayTexts.trainingIntro,
          ),
        ),
      ),
      // Put it to use (learning.put_it_to_use, NS-9). Empty while the switch
      // is off or on a child's profile.
      GoRoute(
        path: '/put-it-to-use',
        name: 'put-it-to-use',
        builder: (context, state) => DeferredLoaderWidget(
          loader: put_it_to_use.loadLibrary,
          builder: () => put_it_to_use.PutItToUseScreen(),
        ),
      ),
      GoRoute(
        path: '/put-it-to-use/:door',
        name: 'put-it-to-use-door',
        builder: (context, state) => DeferredLoaderWidget(
          loader: put_it_to_use.loadLibrary,
          builder: () => put_it_to_use.PutToUseDoorScreen(
            doorId: state.pathParameters['door']!,
          ),
        ),
      ),
      // Paying for school (content.pathway_directory, NS-6). Empty while
      // the switch is off or on a child's profile.
      GoRoute(
        path: '/paying-for-school',
        name: 'paying-for-school',
        builder: (context, state) => DeferredLoaderWidget(
          loader: pathway_topic.loadLibrary,
          builder: () => pathway_topic.PathwayTopicScreen(
            topic: 'paying',
            title: PathwayTexts.payingTitle,
            intro: PathwayTexts.payingIntro,
            statesIntro: PathwayTexts.payingIntroStates,
          ),
        ),
      ),
      GoRoute(
        path: '/settings/delete-account',
        name: 'delete-account',
        builder: (context, state) => DeferredLoaderWidget(
          loader: delete_account.loadLibrary,
          builder: () => delete_account.DeleteAccountScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/connected-assistants',
        name: 'connected-assistants',
        builder: (context, state) => DeferredLoaderWidget(
          loader: connected_assistants.loadLibrary,
          builder: () => connected_assistants.ConnectedAssistantsScreen(),
        ),
      ),
      // Opened by web/connect-assistant.html when someone connects an outside
      // assistant (MKT-205).
      GoRoute(
        path: '/connect-assistant',
        name: 'connect-assistant',
        builder: (context, state) => DeferredLoaderWidget(
          loader: connect_assistant.loadLibrary,
          builder: () => connect_assistant.ConnectAssistantScreen(
            requestId: state.uri.queryParameters['authorization_id'],
          ),
        ),
      ),
      GoRoute(
        path: '/community/wanted',
        name: 'wanted-board',
        builder: (context, state) => const WantedBoardScreen(),
      ),
      GoRoute(
        path: '/community/lessons',
        name: 'community-lessons',
        builder: (context, state) => const CommunityLessonsScreen(),
      ),
      GoRoute(
        path: '/moderation/contributions',
        name: 'contribution-review',
        builder: (context, state) => const ContributionReviewScreen(),
      ),
      GoRoute(
        path: '/moderation/check-disputes',
        name: 'check-dispute-review',
        builder: (context, state) => const CheckDisputeReviewScreen(),
      ),
      GoRoute(
        path: '/moderation/resource-suggestions',
        name: 'resource-suggestion-review',
        builder: (context, state) => const ResourceNominationsScreen(),
      ),
      GoRoute(
        path: '/moderation',
        name: 'moderation-queue',
        builder: (context, state) => DeferredLoaderWidget(
          loader: moderation_queue.loadLibrary,
          builder: () => moderation_queue.ModerationQueueScreen(),
        ),
      ),
      GoRoute(
        path: '/observability',
        name: 'cost-observability',
        builder: (context, state) => DeferredLoaderWidget(
          loader: cost_observability.loadLibrary,
          builder: () => cost_observability.CostObservabilityScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/features',
        name: 'feature-control-center',
        builder: (context, state) => DeferredLoaderWidget(
          loader: feature_control_center.loadLibrary,
          builder: () => feature_control_center.FeatureControlCenterScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/freshness',
        name: 'curriculum-freshness',
        builder: (context, state) => AdminOnlyGate(
          title: 'Curriculum freshness',
          child: DeferredLoaderWidget(
            loader: curriculum_freshness.loadLibrary,
            builder: () => curriculum_freshness.CurriculumFreshnessScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/goal-requests',
        name: 'goal-requests-review',
        builder: (context, state) => AdminOnlyGate(
          title: 'Ask us to add this: requests',
          child: DeferredLoaderWidget(
            loader: goal_requests_review.loadLibrary,
            builder: () => goal_requests_review.GoalRequestsReviewScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/prompt-signals',
        name: 'prompt-pack-signals',
        builder: (context, state) => AdminOnlyGate(
          title: 'Prompt pack signals',
          child: DeferredLoaderWidget(
            loader: prompt_pack_signals.loadLibrary,
            builder: () => prompt_pack_signals.PromptPackSignalsScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/coverage',
        name: 'coverage-matrix',
        builder: (context, state) => AdminOnlyGate(
          title: 'Coverage matrix',
          child: DeferredLoaderWidget(
            loader: coverage_matrix.loadLibrary,
            builder: () => coverage_matrix.CoverageMatrixScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/learner-signals',
        name: 'learner-signals',
        builder: (context, state) => AdminOnlyGate(
          title: 'Learner signals',
          child: DeferredLoaderWidget(
            loader: learner_signals.loadLibrary,
            builder: () => learner_signals.LearnerSignalsScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/companion-outcomes',
        name: 'companion-outcomes',
        builder: (context, state) => AdminOnlyGate(
          title: 'Outside study outcomes',
          child: DeferredLoaderWidget(
            loader: companion_outcome.loadLibrary,
            builder: () => companion_outcome.CompanionOutcomeScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/support',
        name: 'support-summary',
        builder: (context, state) => AdminOnlyGate(
          title: 'Support and costs',
          child: DeferredLoaderWidget(
            loader: support_summary.loadLibrary,
            builder: () => support_summary.SupportSummaryScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/schools',
        name: 'school-agreements',
        builder: (context, state) => AdminOnlyGate(
          title: 'Schools',
          child: DeferredLoaderWidget(
            loader: school_agreements.loadLibrary,
            builder: () => school_agreements.SchoolAgreementsScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/admin/analytics',
        name: 'product-analytics-overview',
        builder: (context, state) => DeferredLoaderWidget(
          loader: product_analytics_overview.loadLibrary,
          builder: () =>
              product_analytics_overview.ProductAnalyticsOverviewScreen(),
        ),
      ),
      GoRoute(
        path: '/test/hands-free',
        name: 'hands-free-test',
        builder: (context, state) => DeferredLoaderWidget(
          loader: hands_free_test.loadLibrary,
          builder: () => hands_free_test.HandsFreeTestScreen(),
        ),
      ),

      // Lesson editor routes
      GoRoute(
        path: '/lesson-editor',
        name: 'lesson-editor-new',
        builder: (context, state) {
          final tabParam = state.uri.queryParameters['tab'];
          int initialTab = 0;
          if (tabParam == 'mcq' || tabParam == 'question') {
            initialTab = 1;
          } else if (tabParam == 'concept') {
            initialTab = 2;
          }

          return DeferredLoaderWidget(
            loader: lesson_editor.loadLibrary,
            builder: () =>
                lesson_editor.LessonEditorScreen(initialTabIndex: initialTab),
          );
        },
      ),
      GoRoute(
        path: '/lesson-editor/:lessonId',
        name: 'lesson-editor',
        builder: (context, state) {
          final lessonId = state.pathParameters['lessonId'];
          final tabParam = state.uri.queryParameters['tab'];
          int initialTab = 0;
          if (tabParam == 'mcq' || tabParam == 'question') {
            initialTab = 1;
          } else if (tabParam == 'concept') {
            initialTab = 2;
          }

          return DeferredLoaderWidget(
            loader: lesson_editor.loadLibrary,
            builder: () => lesson_editor.LessonEditorScreen(
              lessonId: lessonId,
              initialTabIndex: initialTab,
            ),
          );
        },
      ),

      // Course builder routes
      GoRoute(
        path: '/course-builder',
        name: 'course-builder-new',
        builder: (context, state) => DeferredLoaderWidget(
          loader: course_builder.loadLibrary,
          builder: () => course_builder.CourseBuilderScreen(),
        ),
      ),
      GoRoute(
        path: '/course-builder/:courseId',
        name: 'course-builder',
        builder: (context, state) {
          final courseId = state.pathParameters['courseId'];
          return DeferredLoaderWidget(
            loader: course_builder.loadLibrary,
            builder: () =>
                course_builder.CourseBuilderScreen(courseId: courseId),
          );
        },
      ),

      // Career paths routes (Legacy retirement redirects to Learning Architecture v2 targets)
      GoRoute(path: '/career-paths', redirect: (context, state) => '/library'),
      GoRoute(
        path: '/careers',
        name: 'career-paths',
        redirect: (context, state) => '/library',
      ),
      GoRoute(
        path: '/careers/create',
        redirect: (context, state) => '/library',
      ),
      GoRoute(
        path: '/careers/:careerPathId',
        name: 'career-path-detail',
        redirect: (context, state) {
          final careerPathId = state.pathParameters['careerPathId']!;
          return '/target/$careerPathId';
        },
      ),
      GoRoute(path: '/my-careers', redirect: (context, state) => '/library'),

      // Canonical Taxonomy & Career Pathway Explorer routes (Phase F.2)
      GoRoute(
        path: '/taxonomy',
        name: 'taxonomy-explorer',
        builder: (context, state) {
          final tabParam = state.uri.queryParameters['tab'];
          final queryParam =
              state.uri.queryParameters['q'] ??
              state.uri.queryParameters['search'];
          int initialTab = 0;
          if (tabParam == 'cip' || tabParam == 'programs') {
            initialTab = 1;
          } else if (tabParam == 'clusters' || tabParam == 'disciplines') {
            initialTab = 2;
          }
          return DeferredLoaderWidget(
            loader: taxonomy_explorer.loadLibrary,
            builder: () => taxonomy_explorer.TaxonomyExplorerScreen(
              initialTab: initialTab,
              initialQuery: queryParam,
            ),
          );
        },
      ),
      GoRoute(path: '/pathways', redirect: (context, state) => '/taxonomy'),
      GoRoute(
        path: '/taxonomy/occupation/:code',
        name: 'occupation-detail',
        builder: (context, state) {
          final code = state.pathParameters['code']!;
          return DeferredLoaderWidget(
            loader: occupation_detail.loadLibrary,
            builder: () =>
                occupation_detail.OccupationDetailScreen(occupationCode: code),
          );
        },
      ),

      // Contributor profiles (learning.educator_profiles; entry points are
      // gated, and public reads are gated again by the server).
      GoRoute(
        path: '/educators/:educatorId',
        name: 'educator-profile',
        builder: (context, state) => EducatorProfileScreen(
          educatorId: state.pathParameters['educatorId']!,
        ),
      ),
      // Skills routes
      GoRoute(
        path: '/skills',
        name: 'skills-profile',
        builder: (context, state) => const SkillsProfileScreen(),
      ),
      GoRoute(
        path: '/skills/:skillSlug',
        name: 'skill-detail',
        builder: (context, state) {
          final skillSlug = state.pathParameters['skillSlug']!;
          return SkillDetailScreen(skillSlug: skillSlug);
        },
      ),

      // Assessment route
      GoRoute(
        path: '/assess/:assessmentId',
        name: 'assessment',
        builder: (context, state) {
          final assessmentId = state.pathParameters['assessmentId']!;
          return AssessmentScreen(assessmentId: assessmentId);
        },
      ),

      // Slot-based manual generator (PR-C, ai.manual_generation_v2).
      GoRoute(
        path: '/manual-generation-v2',
        name: 'manual-generation-v2',
        builder: (context, state) => ManualGenerationV2Screen(
          initialSubject: state.uri.queryParameters['subject'],
          initialIdeas: state.uri.queryParameters['ideas'],
        ),
      ),

      // Guided generation route
      GoRoute(
        path: '/guided-generation',
        name: 'guided-generation',
        builder: (context, state) {
          final q = state.uri.queryParameters;
          return DeferredLoaderWidget(
            loader: guided_generation.loadLibrary,
            builder: () => guided_generation.GuidedGenerationScreen(
              initialSubject: q['subject'],
              initialAudience: q['audience'],
              initialDuration: int.tryParse(q['duration'] ?? ''),
              initialDifficulty: q['difficulty'],
              initialFocus: q['focus'],
              nodeId: q['nodeId'],
              targetVersionId: q['targetVersionId'],
              attachmentIntent: q['attachmentIntent'],
            ),
          );
        },
      ),

      // Reset center route
      GoRoute(
        path: '/settings/reset',
        name: 'reset-center',
        builder: (context, state) => DeferredLoaderWidget(
          loader: reset_center.loadLibrary,
          builder: () => reset_center.ResetCenterScreen(),
        ),
      ),
    ],

    // Error handling
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text('Page not found: ${state.error}'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.go('/'),
              child: const Text('Go Home'),
            ),
          ],
        ),
      ),
    ),
  );
});
