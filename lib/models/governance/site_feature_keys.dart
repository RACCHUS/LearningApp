/// Immutable feature-key catalog shared by Flutter and CI validation.
/// When adding a substantial new feature, add the registry key here, seed it
/// default OFF in the additive migration, and implement both UI/off-path and
/// authoritative server-side guards before marking it release-ready.
///
/// This list does not make the corresponding feature operational by itself.
abstract final class SiteFeatureKeys {
  static const String telFast = 'tel.fast';
  static const String telOverview = 'tel.overview';
  static const String aiByok = 'ai.byok';
  static const String aiManaged = 'ai.managed';
  static const String aiManagedClaude = 'ai.managed_claude';
  static const String aiClaude = 'ai.claude';
  static const String aiClaudeContentBuilder = 'ai.claude_content_builder';
  static const String aiExternalMcp = 'ai.external_mcp';
  static const String aiLocalExperimental = 'ai.local_experimental';
  static const String mcpRemote = 'mcp.remote';
  static const String mcpPersonalRead = 'mcp.personal_read';
  static const String mcpWriteReview = 'mcp.write_review';
  static const String analyticsProductEvents = 'analytics.product_events';
  static const String analyticsPromptQuality = 'analytics.prompt_quality';
  static const String supportDonations = 'support.donations';
  static const String marketingSponsorCards = 'marketing.sponsor_cards';
  static const String marketingAffiliateLinks = 'marketing.affiliate_links';
  static const String marketingDisplayAds = 'marketing.display_ads';
  static const String marketingPaidAcquisition = 'marketing.paid_acquisition';
  static const String seoDynamicEndpoints = 'seo.dynamic_endpoints';
  static const String opsBackgroundJobs = 'ops.nonessential_background_jobs';
  static const String learningCommunityQa = 'learning.community_qa';
  static const String learningSimulations = 'learning.simulations';
  static const String learningQuickRescue = 'learning.quick_rescue';
  static const String aiManualGenerationV2 = 'ai.manual_generation_v2';
  static const String learningAutoGapSuggestions =
      'learning.auto_gap_suggestions';
  static const String contentExternalCompanion = 'content.external_companion';
  static const String contentPublicContribution = 'content.public_contribution';
  static const String contentRefreshProposals = 'content.refresh_proposals';
  static const String learningXpAchievements = 'learning.xp_achievements';
  static const String learningAvatarCustomizer = 'learning.avatar_customizer';
  static const String learningStudyReminders = 'learning.study_reminders';
  static const String learningLessonComparisons = 'learning.lesson_comparisons';
  static const String learningExcelWorkbookCheck =
      'learning.excel_workbook_check';
  static const String learningScratchpad = 'learning.scratchpad';
  static const String learningAnswerRevisions = 'learning.answer_revisions';
  static const String learningReinforcementSuggestions =
      'learning.reinforcement_suggestions';
  static const String learningEducatorProfiles = 'learning.educator_profiles';
  static const String learningCheckDisputes = 'learning.check_disputes';
  static const String contentWantedBoard = 'content.wanted_board';
  static const String contentParametricPractice = 'content.parametric_practice';
  static const String contentFeedbackChips = 'content.feedback_chips';
  static const String learningReadinessCoverageGate =
      'learning.readiness_coverage_gate';
  static const String learningObjectiveReadinessView =
      'learning.objective_readiness_view';
  static const String learningReadinessProjection =
      'learning.readiness_projection';
  static const String contentLearnerResources = 'content.learner_resources';
  static const String contentCompanionCapture = 'content.companion_capture';
  static const String contentCompanionEmbeds = 'content.companion_embeds';
  static const String contentCompanionExtension =
      'content.companion_extension';
  static const String contentResourceRecommendations =
      'content.resource_recommendations';
  static const String contentResourceNominations =
      'content.resource_nominations';

  /// Best free ways to learn a goal (figure-it-out plan FIO-9, §6): one
  /// ranked list with our lessons scored alongside outside courses; paid
  /// resources never listed. Off: "Other ways to study this" stays.
  static const String contentFreeFirstRanking = 'content.free_first_ranking';

  /// Ask us to add this (figure-it-out plan FIO-6, §5.3-§5.4): the only
  /// server write of the goal finder, gated inside the request RPC. Off:
  /// nothing about it shows and the server refuses requests.
  static const String contentGoalFinderRequests =
      'content.goal_finder_requests';

  static const String contentFreshnessLabels = 'content.freshness_labels';
  static const String contentFreshnessReports = 'content.freshness_reports';
  static const String contentSchoolsAndPrograms = 'content.schools_and_programs';
  static const String contentPathwayDirectory = 'content.pathway_directory';

  /// Typical pay and job openings from BLS (GJ-4): the national median wage
  /// and projected openings a year on job pages, job lists, the goal page's
  /// careers and the plan card, gated in `get_pay_and_demand`. Pay never
  /// shows for a stated age under 18 or on a child's profile. Off: the read
  /// returns nothing and the pages are as before.
  static const String contentPayAndDemand = 'content.pay_and_demand';
  static const String contentStateDirectory = 'content.state_directory';
  static const String accountSelfServiceDeletion =
      'account.self_service_deletion';
  static const String peopleManagerMode = 'people.manager_mode';
  static const String peopleAssignmentsInLearn = 'people.assignments_in_learn';
  static const String peopleNoteReplies = 'people.note_replies';
  static const String peopleStudyPartners = 'people.study_partners';
  static const String peopleChildProfiles = 'people.child_profiles';
  static const String peopleGroupTools = 'people.group_tools';
  static const String peopleOrganisations = 'people.organisations';
  static const String peopleSchools = 'people.schools';
  static const String learningHints = 'learning.hints';
  static const String learningReturnCatchUp = 'learning.return_catch_up';
  static const String learningReadinessChecklists =
      'learning.readiness_checklists';
  static const String learningJobSearchGuide = 'learning.job_search_guide';
  static const String learningResumeBuilder = 'learning.resume_builder';
  static const String learningResumeFromApp = 'learning.resume_from_app';
  static const String learningPutItToUse = 'learning.put_it_to_use';
  static const String learningLearnedItems = 'learning.learned_items';
  static const String contentFederalJobs = 'content.federal_jobs';
  static const String learningDeadlineReminders =
      'learning.deadline_reminders';
  static const String learningDateTools = 'learning.date_tools';
  static const String learningGoalFinder = 'learning.goal_finder';
  static const String learningAiChatHandoff = 'learning.ai_chat_handoff';

  static const Set<String> all = {
    telFast,
    telOverview,
    aiByok,
    aiManaged,
    aiManagedClaude,
    aiClaude,
    aiClaudeContentBuilder,
    aiExternalMcp,
    aiLocalExperimental,
    mcpRemote,
    mcpPersonalRead,
    mcpWriteReview,
    analyticsProductEvents,
    analyticsPromptQuality,
    supportDonations,
    marketingSponsorCards,
    marketingAffiliateLinks,
    marketingDisplayAds,
    marketingPaidAcquisition,
    seoDynamicEndpoints,
    opsBackgroundJobs,
    learningCommunityQa,
    learningSimulations,
    learningQuickRescue,
    aiManualGenerationV2,
    learningAutoGapSuggestions,
    contentExternalCompanion,
    contentPublicContribution,
    contentRefreshProposals,
    learningXpAchievements,
    learningAvatarCustomizer,
    learningStudyReminders,
    learningExcelWorkbookCheck,
    learningScratchpad,
    learningAnswerRevisions,
    learningReinforcementSuggestions,
    learningEducatorProfiles,
    learningCheckDisputes,
    contentWantedBoard,
    contentParametricPractice,
    contentFeedbackChips,
    learningReadinessCoverageGate,
    learningObjectiveReadinessView,
    learningReadinessProjection,
    contentLearnerResources,
    contentCompanionCapture,
    contentCompanionEmbeds,
    contentCompanionExtension,
    contentResourceRecommendations,
    contentResourceNominations,
    contentFreeFirstRanking,
    contentGoalFinderRequests,
    contentFreshnessLabels,
    contentFreshnessReports,
    accountSelfServiceDeletion,
    learningLessonComparisons,
    peopleManagerMode,
    peopleAssignmentsInLearn,
    peopleNoteReplies,
    peopleStudyPartners,
    peopleChildProfiles,
    peopleGroupTools,
    peopleOrganisations,
    peopleSchools,
    learningHints,
    learningReturnCatchUp,
    learningReadinessChecklists,
    learningJobSearchGuide,
    learningResumeBuilder,
    learningResumeFromApp,
    learningPutItToUse,
    learningLearnedItems,
    contentFederalJobs,
    learningDeadlineReminders,
    learningDateTools,
    learningGoalFinder,
    learningAiChatHandoff,
    contentSchoolsAndPrograms,
    contentPathwayDirectory,
    contentPayAndDemand,
    contentStateDirectory,
  };
}
