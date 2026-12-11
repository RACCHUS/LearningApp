import 'package:learning_pwa/models/goal_finder/interview.dart';

/// Where Help me figure it out starts (plan §3.1 context jumps, §14 ways
/// in), from the address: `?plan=` reopens a saved plan; `?goal=&title=`
/// comes from a goal page (`&ask=leads` for "What does this lead to?");
/// `?job=&title=` from a job page; `?area=` (tile ids) from a field of
/// study; `?handoff=back` comes back from a hand-off. Anything that doesn't fit the question map starts at Step 1.
class FigureItOutStart {
  const FigureItOutStart({
    this.planId,
    this.goalId,
    this.leadsTo = false,
    this.jobCode,
    this.title,
    this.areas = const [],
    this.handOffBack = false,
  });

  /// Back from a hand-off (plan §4.3): "I'm back: what did you find?".
  static const handOffBackRoute = '/figure-it-out?handoff=back';

  factory FigureItOutStart.fromQuery(Map<String, String> q) {
    String? text(String key) {
      final v = q[key]?.trim();
      return v == null || v.isEmpty ? null : v;
    }

    return FigureItOutStart(
      planId: text('plan'),
      goalId: text('goal'),
      leadsTo: q['ask'] == 'leads',
      jobCode: text('job'),
      title: text('title'),
      areas: [
        for (final a in (q['area'] ?? '').split(','))
          if (a.trim().isNotEmpty) a.trim(),
      ],
      handOffBack: q['handoff'] == 'back',
    );
  }

  final String? planId;
  final String? goalId;
  final bool leadsTo;
  final String? jobCode;

  /// The goal's or job's title, shown on the plan card.
  final String? title;
  final List<String> areas;

  /// Opened from "What did you find?": the pending hand-off's way back.
  final bool handOffBack;

  /// The address for these choices.
  static String route({
    String? goalId,
    bool leadsTo = false,
    String? jobCode,
    String? title,
    List<String> areas = const [],
  }) => Uri(
    path: '/figure-it-out',
    queryParameters: {
      if (goalId != null) 'goal': goalId,
      if (goalId != null && leadsTo) 'ask': 'leads',
      if (jobCode != null) 'job': jobCode,
      if (title != null) 'title': title,
      if (areas.isNotEmpty) 'area': areas.join(','),
    },
  ).toString();

  InterviewState? jump(InterviewEngine engine) {
    if (goalId != null) {
      return engine.forGoal(goalId!, title ?? '', leadsTo: leadsTo);
    }
    if (jobCode != null) return engine.forJob(jobCode!, title ?? '');
    if (areas.isNotEmpty) return engine.forArea(areas);
    return null;
  }
}
