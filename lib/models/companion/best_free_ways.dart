import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/companion/resource_catalog.dart';
import 'package:learning_pwa/models/content_generation/coverage_matrix.dart';
import 'package:learning_pwa/models/learning_support/external_companion.dart';

/// "Best free ways to learn this" (figure-it-out plan §6, FIO-9): one list
/// per goal, with our own lessons scored on the same measures as outside
/// courses. Only free ways are listed; a paid resource never is.
///
/// The measures, in the order they count:
/// 1. it pays the official exam fee (§6.4), because that saves real money;
/// 2. how much of the goal it covers;
/// 3. who made and checked it (a university or government body, or a
///    person's review, before AI-written and AI-checked);
/// 4. real practice;
/// 5. captions.
/// On a full tie an outside way comes first: ours leads only when it scores
/// better. Pay, partnerships and popularity are not measures, and nothing
/// else can move a way up: neither the catalog nor this file has a field
/// for it, and a test reads this file to make sure no such word appears.

/// What LearningApp itself has for a goal, from its published Coverage
/// Matrix: the objectives it teaches, those with practice or checks, and
/// how its lessons were made.
class OurLessons {
  const OurLessons({
    required this.covered,
    required this.practised,
    this.madeWith,
  });

  /// Objective codes with lessons here.
  final Set<String> covered;

  /// Objective codes with practice or checks here.
  final Set<String> practised;

  /// How the lessons were made, in plain words ("written with AI").
  final String? madeWith;

  factory OurLessons.fromRows(Iterable<CoverageRow> rows) {
    bool real(CoverageState? s) =>
        s != null &&
        s != CoverageState.gap &&
        s != CoverageState.draft &&
        s != CoverageState.external;
    final covered = <String>{};
    final practised = <String>{};
    var ai = false;
    var unreviewed = false;
    for (final r in rows) {
      final code = r.code;
      final teach = r.cells[CoverageRole.teach];
      if (code == null || !real(teach)) continue;
      covered.add(code);
      ai |= teach == CoverageState.aiWritten;
      // The matrix marks lessons nobody has reviewed yet as imported.
      unreviewed |= teach == CoverageState.imported;
      if (real(r.cells[CoverageRole.practice]) ||
          real(r.cells[CoverageRole.check])) {
        practised.add(code);
      }
    }
    return OurLessons(
      covered: covered,
      practised: practised,
      madeWith: switch ((ai, unreviewed)) {
        (true, true) => 'written with AI, some not reviewed yet',
        (true, false) => 'written with AI',
        (false, true) => 'some not reviewed yet',
        _ => null,
      },
    );
  }
}

enum FreeWaySource { ours, outside }

/// One free way to learn a goal, with why it is where it is.
class FreeWay {
  const FreeWay({
    required this.source,
    required this.title,
    required this.publisher,
    required this.access,
    required this.coverage,
    required this.practiceShare,
    required this.trusted,
    this.url,
    this.paysFee,
    this.captions,
    this.checkedOn,
    this.reviewerKind,
    this.minAge,
    this.madeWith,
    this.resource,
    this.map,
  });

  final FreeWaySource source;
  final String title;
  final String publisher;
  final String? url;
  final ExternalAccess access;

  /// Share of the goal it teaches or practises, 0.0 to 1.0.
  final double coverage;
  final double practiceShare;

  /// Made by a university or government body, or reviewed by a person.
  final bool trusted;
  final ExamFeeVoucher? paysFee;
  final bool? captions;

  /// YYYY-MM-DD the facts were last checked (outside ways).
  final String? checkedOn;

  /// ai or human (outside ways).
  final String? reviewerKind;
  final int? minAge;

  /// How our own lessons were made (ours only).
  final String? madeWith;

  /// The catalog record and map, for "Use this" (outside ways).
  final CatalogResource? resource;
  final CatalogMap? map;

  bool get ours => source == FreeWaySource.ours;

  /// Stable id for keys: the catalog id, or "ours".
  String get id => ours ? 'ours' : (resource?.id ?? title);

  /// Plain reasons, in the order a learner weighs them.
  List<String> get reasons {
    final fee = paysFee;
    return [
      if (fee != null) ...[
        'free course',
        'pays the \$${fee.feeUsd} ${fee.exam} fee when you ${fee.condition}',
        if (fee.notCovered != null) '${fee.notCovered} not covered',
      ],
      'covers about ${(coverage * 100).round()}% of this goal',
      if (fee == null) 'free',
      switch (access) {
        ExternalAccess.freeWithLogin =>
          minAge == null ? 'free sign-up' : 'free sign-up, $minAge+',
        _ => 'no sign-in',
      },
      if (practiceShare >= 0.5) 'has practice for most of it',
      if (practiceShare > 0 && practiceShare < 0.5)
        'has practice for some of it',
      if (captions == true) 'captions',
    ];
  }

  /// Who made it and who checked it, said plainly.
  String get checkedLine {
    if (ours) {
      return madeWith == null
          ? "LearningApp's own lessons."
          : "LearningApp's own lessons, $madeWith.";
    }
    final by = reviewerKind == 'human' ? 'a person' : 'AI';
    final on = checkedOn == null ? '' : ' ${readableDate(checkedOn!)}';
    return 'Checked$on by $by. Not affiliated with $publisher.';
  }
}

/// The ranked list for one goal.
class BestFreeWays {
  const BestFreeWays(this.ways);

  final List<FreeWay> ways;

  bool get isEmpty => ways.isEmpty;

  /// Nothing covers at least half the goal: say so, and offer to add what
  /// the learner is using (§6.2, the §5.2 order).
  bool get weak => ways.every((w) => w.coverage < 0.5);
}

/// Ranks the free ways to learn [targetSlug]. An outside way is listed only
/// when its record and its map for this goal are both approved and it is
/// free; ours is listed when [ours] has lessons for any objective. [age],
/// when known, leaves out what the publisher doesn't allow at that age.
BestFreeWays bestFreeWays({
  required String targetSlug,
  required ResourceOutline outline,
  required ResourceCatalog catalog,
  OurLessons? ours,
  int? age,
}) {
  final byId = {for (final r in catalog.resources) r.id: r};
  final keys = {
    for (final g in outline.groups)
      for (final i in g.items) i.code ?? i.key: i.key,
  };
  final ways = <FreeWay>[];
  for (final m in catalog.maps) {
    final r = byId[m.resourceId];
    if (m.targetSlug != targetSlug || !m.approved || r == null || !r.approved) {
      continue;
    }
    if (r.access == ExternalAccess.paid) continue;
    if (age != null && r.minAge != null && age < r.minAge!) continue;
    final covered = <String>{};
    var withPractice = 0;
    for (final e in m.coverage.entries) {
      final real = e.value.where((s) => s.depth != 'introduces').toList();
      final key = keys[e.key];
      if (real.isEmpty || key == null) continue;
      covered.add(key);
      if (real.any((s) => s.hasPractice == true)) withPractice++;
    }
    if (covered.isEmpty) continue;
    ways.add(
      FreeWay(
        source: FreeWaySource.outside,
        title: r.title,
        publisher: r.publisher,
        url: r.url,
        access: r.access,
        coverage: outline.coverageShare(covered),
        practiceShare: withPractice / covered.length,
        trusted:
            r.publisherKind == 'university' ||
            r.publisherKind == 'government' ||
            r.reviewerKind == 'human',
        paysFee: r.paysExamFee,
        captions: r.captions,
        checkedOn: r.checkedOn,
        reviewerKind: r.reviewerKind,
        minAge: r.minAge,
        resource: r,
        map: m,
      ),
    );
  }
  if (ours != null) {
    final covered = {
      for (final c in ours.covered)
        if (keys[c] case final key?) key,
    };
    if (covered.isNotEmpty) {
      final practised = {
        for (final c in ours.practised)
          if (keys[c] case final key? when covered.contains(key)) key,
      };
      ways.add(
        FreeWay(
          source: FreeWaySource.ours,
          title: 'LearningApp lessons',
          publisher: 'LearningApp',
          access: ExternalAccess.freeNoLogin,
          coverage: outline.coverageShare(covered),
          practiceShare: practised.length / covered.length,
          trusted: false,
          madeWith: ours.madeWith,
        ),
      );
    }
  }
  ways.sort(_byLearnerBenefit);
  return BestFreeWays(ways);
}

int _byLearnerBenefit(FreeWay a, FreeWay b) {
  int first(bool x, bool y) => x == y ? 0 : (x ? -1 : 1);
  final fee = first(a.paysFee != null, b.paysFee != null);
  if (fee != 0) return fee;
  final cover = b.coverage.compareTo(a.coverage);
  if (cover != 0) return cover;
  final made = first(a.trusted, b.trusted);
  if (made != 0) return made;
  final practice = b.practiceShare.compareTo(a.practiceShare);
  if (practice != 0) return practice;
  final captions = first(a.captions == true, b.captions == true);
  if (captions != 0) return captions;
  final outside = first(!a.ours, !b.ours);
  if (outside != 0) return outside;
  return a.title.compareTo(b.title);
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "2026-11-26" as "26 Nov 2026"; anything else as it is.
String readableDate(String ymd) {
  final d = DateTime.tryParse(ymd);
  return d == null ? ymd : '${d.day} ${_months[d.month - 1]} ${d.year}';
}
