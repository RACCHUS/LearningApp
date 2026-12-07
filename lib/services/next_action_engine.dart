import 'package:learning_pwa/models/daily_plan.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/services/daily_plan_service.dart';
import 'package:learning_pwa/services/return_catch_up_policy.dart';

/// The welcome back on a review card while catching up after a break
/// (`docs/ui/next-action-engine.md` §5.2.2). No days away, no pile size.
const String kCatchUpRationale =
    'Welcome back. Start with a short catch-up; the rest can wait for '
    'another day.';

/// What the learner would actually do next.
///
/// The engine selects an activity; the UI renders whatever kind came back.
/// Nothing here is lesson-shaped, which is what lets a bare study set produce
/// a valid primary action (spec B2).
sealed class LearningActivity {
  const LearningActivity();

  String get title;
  Duration get estimate;
}

class LessonActivity extends LearningActivity {
  final String lessonId;
  @override
  final String title;
  @override
  final Duration estimate;

  /// Breadcrumb only — absent for a bare `lesson`-rooted context.
  final String? courseId;
  final String? courseTitle;
  final String? moduleTitle;
  final int? position;
  final int? total;

  const LessonActivity({
    required this.lessonId,
    required this.title,
    this.estimate = const Duration(minutes: 10),
    this.courseId,
    this.courseTitle,
    this.moduleTitle,
    this.position,
    this.total,
  });
}

class StudySetActivity extends LearningActivity {
  final String studySetId;
  @override
  final String title;
  @override
  final Duration estimate;
  final int itemCount;

  /// True when the batch was narrowed to items already due.
  final bool isDueSubset;

  const StudySetActivity({
    required this.studySetId,
    required this.title,
    required this.itemCount,
    this.estimate = const Duration(minutes: 6),
    this.isDueSubset = false,
  });
}

class ReviewActivity extends LearningActivity {
  final List<String> conceptIds;
  @override
  final Duration estimate;

  const ReviewActivity({
    required this.conceptIds,
    this.estimate = const Duration(minutes: 4),
  });

  int get count => conceptIds.length;

  @override
  String get title => count == 1 ? '1 concept' : '$count concepts';
}

/// The way onward when a context runs out of material.
///
/// Surfaced whenever the context is exhausted, never gated on `dueCount`
/// (spec C1) — reviews regenerate forever, so gating would hide the exit
/// from every finished course permanently.
class ForwardOffer {
  final String label;

  /// Null when the only way onward is to switch context or browse.
  final String? nextContextRootId;
  final ContextRootType? nextContextRootType;

  const ForwardOffer({
    required this.label,
    this.nextContextRootId,
    this.nextContextRootType,
  });

  static const ForwardOffer browse = ForwardOffer(
    label: 'Choose something new',
  );
}

/// A goal, course or lesson someone in People suggested (Manager mode).
///
/// [leads] is true only for a parent's or guardian's suggestion to their
/// under-18 child (owner decision 2): then it can be the primary action.
/// For everyone else a suggestion is one quiet line beside the primary
/// action and never replaces it.
class AssignedItem {
  final String id;

  /// `target`, `course` or `lesson`.
  final String kind;
  final String itemId;
  final String title;
  final String fromName;
  final String? note;
  final DateTime? dueOn;
  final DateTime? createdAt;
  final bool done;
  final bool leads;

  const AssignedItem({
    required this.id,
    required this.kind,
    required this.itemId,
    required this.title,
    required this.fromName,
    this.note,
    this.dueOn,
    this.createdAt,
    this.done = false,
    this.leads = false,
  });

  /// Where the item opens: its goal page, course outline or lesson.
  String get route => switch (kind) {
        'target' => '/target/$itemId',
        'course' => '/course/$itemId/outline',
        _ => '/lesson/$itemId',
      };

  bool matches(LearningContext context) {
    final rootKind = switch (context.rootType) {
      ContextRootType.target => 'target',
      ContextRootType.course => 'course',
      ContextRootType.lesson => 'lesson',
      _ => null,
    };
    return rootKind == kind && context.rootId == itemId;
  }
}

// ---------------------------------------------------------------------------
// Actions
// ---------------------------------------------------------------------------

sealed class NextAction {
  const NextAction();

  /// One-line justification, shown only when non-trivial (spec §1.2h).
  String? get rationale => null;
}

/// Zero state. [catalogEmpty] swaps which option leads (spec C2).
class ChooseSomething extends NextAction {
  final bool catalogEmpty;
  const ChooseSomething({this.catalogEmpty = false});
}

class ResumeActivity extends NextAction {
  final LearningActivity activity;
  final int itemIndex;
  const ResumeActivity({required this.activity, required this.itemIndex});

  @override
  String get rationale => 'Picking up where you left off.';
}

/// A parent's suggestion leads for their under-18 child (precedence 2a).
class AssignedActivity extends NextAction {
  final AssignedItem item;
  const AssignedActivity({required this.item});

  @override
  String get rationale => 'From ${item.fromName}.';
}

class ReinforceConcepts extends NextAction {
  final ReviewActivity activity;
  const ReinforceConcepts({required this.activity});

  @override
  String get rationale => 'You missed these last time.';
}

/// Spaced reviews elevated to primary action based on learner policy ([ReviewEmphasis]),
/// review backlog debt, or approaching exam consolidation.
///
/// Preserves forward continuity by offering [forwardActivity] as the secondary action.
class PrioritizedReview extends NextAction {
  final ReviewActivity activity;
  final LearningActivity? forwardActivity;
  final String? customRationale;

  const PrioritizedReview({
    required this.activity,
    this.forwardActivity,
    this.customRationale,
  });

  @override
  String get rationale =>
      customRationale ?? 'Reviews prioritized to protect retention.';
}

class StartActivity extends NextAction {
  final LearningActivity activity;
  final String? customRationale;
  const StartActivity({required this.activity, this.customRationale});

  // Deliberately silent in Standard mode: "it's next in the course" is not worth a sentence.
  // When Fast mode selects a prioritized activity, surfaces its truthful rationale.
  @override
  String? get rationale => customRationale;
}

class ReviewOnly extends NextAction {
  final ReviewActivity activity;
  final ForwardOffer offer;
  final String? customRationale;
  const ReviewOnly({
    required this.activity,
    required this.offer,
    this.customRationale,
  });

  @override
  String get rationale =>
      customRationale ?? "You've finished the material here.";
}

class ContextComplete extends NextAction {
  final ForwardOffer offer;
  final String? customRationale;
  const ContextComplete({required this.offer, this.customRationale});

  @override
  String get rationale => customRationale ?? "You've finished this course.";
}

// ---------------------------------------------------------------------------
// Engine input
// ---------------------------------------------------------------------------

/// Everything the engine needs about the active context, resolved by callers.
///
/// Keeping this a plain value object is what makes the engine pure and
/// exhaustively testable without Hive, Supabase, or a widget tree.
class ContextSnapshot {
  final LearningContext context;

  /// Where the learner stopped, if anywhere.
  final ResumePointer? resume;

  /// The activity [resume] refers to. Null if it can no longer be resolved
  /// (deleted lesson, emptied study set) — the engine then falls through
  /// rather than offering a broken Continue.
  final LearningActivity? resumeActivity;

  /// Total items in [resumeActivity]; used to detect a finished activity.
  final int resumeItemCount;

  /// Next available activity in this context, already resolved per rootType.
  final LearningActivity? nextActivity;

  /// Optional one-line rationale for [nextActivity] when selected by Fast planner.
  final String? nextActivityRationale;

  /// Concepts due for review inside this context.
  final List<String> dueConceptIds;

  /// Concepts the learner recently got wrong.
  final List<String> strugglingConceptIds;

  /// Where to go when the context is exhausted.
  final ForwardOffer? forwardOffer;

  /// [dueConceptIds] again, most likely forgotten first (lowest current
  /// retrievability). Empty when the caller did not order them.
  final List<String> dueConceptIdsByNeed;

  /// Total learning activities available in this context's scope.
  final int totalActivityCount;

  /// Total required official activities in this context's scope.
  final int officialRequiredCount;

  /// Completed required official activities in this context's scope.
  final int completedOfficialRequiredCount;

  const ContextSnapshot({
    required this.context,
    this.resume,
    this.resumeActivity,
    this.resumeItemCount = 0,
    this.nextActivity,
    this.nextActivityRationale,
    this.dueConceptIds = const [],
    this.dueConceptIdsByNeed = const [],
    this.strugglingConceptIds = const [],
    this.forwardOffer,
    this.totalActivityCount = 0,
    this.officialRequiredCount = 0,
    this.completedOfficialRequiredCount = 0,
  });

  int get dueCount => dueConceptIds.length;

  /// True only when the required count is nonzero and all required official activities are complete.
  bool get officialRequirementsComplete =>
      officialRequiredCount > 0 &&
      completedOfficialRequiredCount >= officialRequiredCount;
}

/// Minimum number of missed concepts before remediation outranks new material.
const int kReinforcementThreshold = 3;

/// Resolves the single primary action for the Learn screen.
///
/// Precedence is documented in `UI_ARCHITECTURE_LOCKED.md` §5.2 and ARCH-review Phase 1.
/// Two invariants are load-bearing:
///
/// 1. Review precedence respects learner policy ([ReviewEmphasis]):
///    - `prioritiseReviews`: reviews outrank new material whenever any items are due.
///    - `balanced` (default): forward progress leads, unless due backlog reaches
///      [kBalancedBacklogReviewThreshold] or an approaching exam mandates consolidation.
///    - `prioritiseNew`: forward progress always leads while material remains.
/// 2. No state is reachable-but-terminal — every result offers a way onward
///    that is not a repeat of itself (§1.6).
const int kBalancedBacklogReviewThreshold = DailyPlanService.defaultBalancedBacklogThreshold;

class NextActionEngine {
  const NextActionEngine();

  NextAction resolve({
    required List<LearningContext> contexts,
    ContextSnapshot? active,
    bool catalogEmpty = false,
    ReviewEmphasis reviewEmphasis = ReviewEmphasis.balanced,
    DailyPlan? dailyPlan,
    List<AssignedItem> assignments = const [],
    CatchUpPlan? catchUp,
  }) {
    final live = contexts.where((c) => !c.isArchived).toList();
    final leading = firstAssignment(assignments.where((a) => a.leads));

    // 1 — nothing to learn yet, unless a parent has suggested something.
    if (live.isEmpty || active == null) {
      if (leading != null) return AssignedActivity(item: leading);
      return ChooseSomething(catalogEmpty: catalogEmpty);
    }

    // 2 — a partially completed activity outranks everything else.
    final resume = active.resume;
    final resumeActivity = active.resumeActivity;
    if (resume != null && resumeActivity != null) {
      final index = resume.itemIndex ?? 0;
      final isPartial = index > 0 && index < active.resumeItemCount;
      if (isPartial) {
        return ResumeActivity(activity: resumeActivity, itemIndex: index);
      }
    }

    // 2a — a parent's suggestion leads for their under-18 child, unless the
    // child is already studying it (then it simply continues below).
    if (leading != null && !leading.matches(active.context)) {
      return AssignedActivity(item: leading);
    }

    // 3 — targeted remediation before new material.
    if (active.strugglingConceptIds.length >= kReinforcementThreshold) {
      // §5.2.2: after a break, no more than one short batch at a time.
      final struggling = catchUp == null
          ? active.strugglingConceptIds
          : active.strugglingConceptIds
              .take(ReturnCatchUpPolicy.batchSize)
              .toList();
      return ReinforceConcepts(
        activity: ReviewActivity(conceptIds: struggling),
      );
    }

    // 4 — review policy and forward progress.
    final next = active.nextActivity;
    final dueCount = active.dueCount;

    if (next != null && dueCount > 0) {
      final shouldPrioritizeReview = switch (reviewEmphasis) {
        ReviewEmphasis.prioritiseReviews => true,
        ReviewEmphasis.balanced =>
          dueCount >= kBalancedBacklogReviewThreshold ||
              (dailyPlan?.isReviewUrgent ?? false),
        ReviewEmphasis.prioritiseNew => false,
      };

      if (shouldPrioritizeReview) {
        final rationale = dailyPlan != null &&
                dailyPlan.isReviewUrgent &&
                dailyPlan.daysUntilExam != null &&
                dailyPlan.daysUntilExam! <= DailyPlanService.examConsolidationWindowDays
            ? (dailyPlan.daysUntilExam == 0
                ? 'Exam is today: review key concepts first.'
                : 'Exam in ${dailyPlan.daysUntilExam} days: consolidation prioritized.')
            : (reviewEmphasis == ReviewEmphasis.prioritiseReviews
                ? 'Reviews prioritized before new material.'
                : 'Review backlog needs attention.');

        // §5.2.2: after a break, a short batch and a plain welcome back.
        if (catchUp != null) {
          return PrioritizedReview(
            activity: ReviewActivity(conceptIds: catchUp.conceptIds),
            forwardActivity: next,
            customRationale: kCatchUpRationale,
          );
        }
        return PrioritizedReview(
          activity: ReviewActivity(conceptIds: active.dueConceptIds),
          forwardActivity: next,
          customRationale: rationale,
        );
      }
    }

    // 5 — forward progress. Study sets always land here: practice is
    // repeatable, so a studySet context never runs out of material.
    if (next != null) {
      return StartActivity(
        activity: next,
        customRationale: active.nextActivityRationale,
      );
    }

    // 6 — context exhausted. The forward offer appears either way; only its
    // slot changes. Gating it on dueCount would hide it forever (C1).
    final offer = active.forwardOffer ?? ForwardOffer.browse;
    if (active.dueCount > 0) {
      if (catchUp != null) {
        return ReviewOnly(
          activity: ReviewActivity(conceptIds: catchUp.conceptIds),
          offer: offer,
          customRationale: kCatchUpRationale,
        );
      }
      return ReviewOnly(
        activity: ReviewActivity(conceptIds: active.dueConceptIds),
        offer: offer,
      );
    }
    final isTarget = active.context.rootType == ContextRootType.target;
    final String? customRationale;
    if (isTarget) {
      if (active.totalActivityCount == 0) {
        customRationale = 'No lessons are available for this goal yet.';
      } else {
        customRationale = "You've completed the learning material here.";
      }
    } else {
      customRationale = null;
    }
    return ContextComplete(offer: offer, customRationale: customRationale);
  }

  /// Switcher ordering: pinned first by [LearningContext.sortOrder] ascending,
  /// then the rest by recency (spec B4).
  List<LearningContext> orderForSwitcher(List<LearningContext> contexts) {
    final live = contexts.where((c) => !c.isArchived).toList();
    final pinned = live.where((c) => c.isPinned).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final rest = live.where((c) => !c.isPinned).toList()
      ..sort((a, b) => b.lastActiveAt.compareTo(a.lastActiveAt));
    return [...pinned, ...rest];
  }

  /// The open suggestion to show first: the nearest date, else the oldest.
  static AssignedItem? firstAssignment(Iterable<AssignedItem> assignments) {
    final open = assignments.where((a) => !a.done).toList();
    if (open.isEmpty) return null;
    final far = DateTime.utc(9999);
    open.sort((a, b) {
      final byDate = (a.dueOn ?? far).compareTo(b.dueOn ?? far);
      if (byDate != 0) return byDate;
      return (a.createdAt ?? far).compareTo(b.createdAt ?? far);
    });
    return open.first;
  }

  /// The one quiet suggestion line under the primary action: an open
  /// suggestion that is not already the primary action and not what the
  /// learner is studying now. At most one; the learner's choice still leads.
  AssignedItem? suggestionLine(
    NextAction action,
    List<AssignedItem> assignments, {
    LearningContext? activeContext,
  }) {
    final primary = action is AssignedActivity ? action.item.id : null;
    return firstAssignment(assignments.where((a) =>
        a.id != primary &&
        (activeContext == null || !a.matches(activeContext))));
  }

  /// Whether the secondary review prompt renders beneath the primary action.
  ///
  /// Suppressed when review is already the primary action (ReviewOnly, ReinforceConcepts, or PrioritizedReview).
  bool showSecondaryReviewPrompt(NextAction action, int dueCount) {
    if (dueCount <= 0) return false;
    return action is! ReviewOnly &&
        action is! ReinforceConcepts &&
        action is! PrioritizedReview;
  }
}
