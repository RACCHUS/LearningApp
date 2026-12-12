import 'package:learning_pwa/data/seed_faqs_catalog.dart';

/// What a learner is told about how current a fact is (content freshness
/// plan FR-3, docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md Part 2).
///
/// Overdue and could-not-confirm items stay visible with a note: they are
/// never hidden for being old (owner decision, 2026-12-06).
enum FreshnessStatus { current, overdue, couldNotConfirm, notChecked }

/// The kinds of item the server read `get_content_freshness` knows.
enum FreshnessItemKind {
  targetVersion('target_version'),
  officialLink('official_link'),
  licensePathway('license_pathway'),
  examReferenceManifest('exam_reference_manifest'),
  readinessChecklist('readiness_checklist'),
  scorecardRelease('scorecard_release'),
  pathwaySection('pathway_section'),
  laborDataRelease('labor_data_release');

  const FreshnessItemKind(this.wireName);
  final String wireName;
}

/// What a learner can report about a dated item (FR-5, plan Part 5). The
/// server accepts the same list.
enum FreshnessReportReason {
  sourceDiffers('source_differs', 'The official source says something different'),
  linkBroken('link_broken', "A link doesn't work"),
  screenChanged('screen_changed', 'The screen or menu looks different now'),
  other('other', 'Something else');

  const FreshnessReportReason(this.wireName, this.label);
  final String wireName;
  final String label;
}

/// The item a report is about: a server item kind, or `seed_faq` for a
/// built-in FAQ answer.
class FreshnessReportTarget {
  const FreshnessReportTarget(this.kind, this.key);

  final String kind;
  final String key;
}

enum FreshnessReportOutcome { sent, alreadySent, rateLimited, failed }

/// What happened to a report (FR-6, plan Part 4 step 6), in plain words.
enum FreshnessReportResult {
  waiting('waiting', 'Waiting to be checked'),
  confirmed('confirmed', 'Checked: still correct'),
  changed('changed', 'Updated'),
  couldNotConfirm('could_not_confirm', "We couldn't confirm it"),
  resolved('resolved', 'Looked at and dealt with'),
  dismissed('dismissed', 'Looked at: no change needed');

  const FreshnessReportResult(this.wireName, this.headline);
  final String wireName;
  final String headline;

  static FreshnessReportResult parse(Object? wire) =>
      values.firstWhere((r) => r.wireName == wire, orElse: () => waiting);
}

/// One of the learner's own reports, from `get_my_content_reports`. Notes
/// and links are never sent back.
class MyFreshnessReport {
  const MyFreshnessReport({
    required this.id,
    required this.itemKind,
    required this.itemKey,
    required this.label,
    required this.reportedAt,
    required this.result,
    this.reason,
    this.resultAt,
    this.checkerKind,
    this.checkerLabel,
  });

  factory MyFreshnessReport.fromJson(Map<String, dynamic> json) {
    DateTime? at(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
    final reason = json['reason'];
    return MyFreshnessReport(
      id: '${json['report_id']}',
      itemKind: '${json['item_kind'] ?? ''}',
      itemKey: '${json['item_key'] ?? ''}',
      label: '${json['label'] ?? 'An item you reported'}',
      reportedAt: at(json['reported_at']) ?? DateTime.now(),
      result: FreshnessReportResult.parse(json['outcome']),
      reason: FreshnessReportReason.values.where((r) => r.wireName == reason).firstOrNull,
      resultAt: at(json['outcome_at']),
      checkerKind: json['checker_kind'] as String?,
      checkerLabel: json['checker_label'] as String?,
    );
  }

  final String id;
  final String itemKind;
  final String itemKey;
  final String label;
  final DateTime reportedAt;
  final FreshnessReportResult result;
  final FreshnessReportReason? reason;
  final DateTime? resultAt;
  final String? checkerKind;
  final String? checkerLabel;

  bool get answered => result != FreshnessReportResult.waiting;

  /// Changes when the answer changes, so a new answer is told once.
  String get tellKey => '$id:${result.wireName}';

  bool isAbout(FreshnessReportTarget target) => itemKind == target.kind && itemKey == target.key;
}

class FreshnessSource {
  const FreshnessSource({required this.title, this.url});

  final String title;
  final Uri? url;

  static FreshnessSource? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'];
    if (title is! String || title.trim().isEmpty) return null;
    final url = raw['url'] is String ? Uri.tryParse(raw['url'] as String) : null;
    return FreshnessSource(
      title: title.trim(),
      url: url != null && url.scheme == 'https' ? url : null,
    );
  }
}

class FreshnessCheck {
  const FreshnessCheck({
    required this.checkedAt,
    required this.checkerKind,
    required this.checkerLabel,
    required this.result,
    this.method,
    this.sources = const [],
    this.comparisonRecorded = true,
  });

  final DateTime checkedAt;

  /// 'ai', 'person' or 'automatic'.
  final String checkerKind;
  final String checkerLabel;

  /// 'confirmed', 'changed' or 'could_not_confirm'.
  final String result;
  final String? method;
  final List<FreshnessSource> sources;

  /// False when the record says only that the item was marked as checked.
  final bool comparisonRecorded;
}

class ContentFreshness {
  const ContentFreshness({
    required this.status,
    this.lastChangedAt,
    this.sourceEdition,
    this.checkBy,
    this.sourceChanged = false,
    this.lastCheck,
  });

  final FreshnessStatus status;
  final DateTime? lastChangedAt;
  final String? sourceEdition;
  final DateTime? checkBy;

  /// The publisher released something newer since the last check.
  final bool sourceChanged;
  final FreshnessCheck? lastCheck;

  /// The first source with a link, to point learners at the official text.
  Uri? get officialUrl {
    for (final s in lastCheck?.sources ?? const <FreshnessSource>[]) {
      if (s.url != null) return s.url;
    }
    return null;
  }

  /// The same rules as the server read, for items checked on the device.
  static FreshnessStatus statusFor({
    required DateTime today,
    DateTime? checkedAt,
    String? result,
    DateTime? checkBy,
    bool sourceChanged = false,
  }) {
    if (result == 'could_not_confirm') return FreshnessStatus.couldNotConfirm;
    // Compare calendar days, whatever time zone each date was parsed in.
    final day = DateTime.utc(today.year, today.month, today.day);
    final due = checkBy == null ? null : DateTime.utc(checkBy.year, checkBy.month, checkBy.day);
    if (sourceChanged || (due != null && !due.isAfter(day))) {
      return FreshnessStatus.overdue;
    }
    if (checkedAt == null) return FreshnessStatus.notChecked;
    return FreshnessStatus.current;
  }

  /// One row of `get_content_freshness`.
  factory ContentFreshness.fromJson(Map<String, dynamic> json) {
    final check = json['last_check'];
    FreshnessCheck? lastCheck;
    if (check is Map) {
      final at = DateTime.tryParse('${check['checked_at']}');
      if (at != null) {
        lastCheck = FreshnessCheck(
          checkedAt: at,
          checkerKind: '${check['checker_kind'] ?? ''}',
          checkerLabel: '${check['checker_label'] ?? ''}',
          result: '${check['result'] ?? ''}',
          method: check['method'] as String?,
          sources: [
            for (final s in (check['sources'] as List? ?? const []))
              if (FreshnessSource.fromJson(s) case final source?) source,
          ],
        );
      }
    }
    return ContentFreshness(
      status: switch (json['status']) {
        'current' => FreshnessStatus.current,
        'overdue' => FreshnessStatus.overdue,
        'could_not_confirm' => FreshnessStatus.couldNotConfirm,
        _ => FreshnessStatus.notChecked,
      },
      lastChangedAt: DateTime.tryParse('${json['last_changed_at']}'),
      sourceEdition: json['source_edition'] as String?,
      checkBy: DateTime.tryParse('${json['check_by']}'),
      sourceChanged: json['source_changed'] == true,
      lastCheck: lastCheck,
    );
  }

  /// A built-in FAQ answer, dated in `data/seed_faqs/seed_faqs_manifest.json`.
  factory ContentFreshness.fromSeedFaq(SeedFaqFreshness f, {required DateTime today}) {
    final url = f.checkedAgainstUrl == null ? null : Uri.tryParse(f.checkedAgainstUrl!);
    return ContentFreshness(
      status: statusFor(today: today, checkedAt: f.checkedAt, result: 'confirmed', checkBy: f.checkBy),
      lastChangedAt: f.lastChanged,
      checkBy: f.checkBy,
      lastCheck: FreshnessCheck(
        checkedAt: f.checkedAt,
        checkerKind: f.checkerKind,
        checkerLabel: f.checkerLabel,
        result: 'confirmed',
        sources: [FreshnessSource(title: f.checkedAgainst, url: url)],
        comparisonRecorded: f.comparisonRecorded,
      ),
    );
  }
}
