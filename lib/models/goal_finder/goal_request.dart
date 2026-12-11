/// Ask us to add this (figure-it-out plan §5.3, §5.4; FIO-6).
///
/// A request keeps only the words and the path the learner came from. The
/// need says what it was about, so the same need asked from the interview,
/// a job page or a field sheet is counted once on the owner's list, and
/// what gets made for it shows up in every one of those places.
library;

/// What a request is about. The wire names match
/// `private.goal_finder_needs.need_kind`.
enum GoalNeedKind {
  job('job'),
  field('field'),
  goal('goal'),
  answer('answer'),
  search('search');

  const GoalNeedKind(this.wire);
  final String wire;
}

/// The longest words and path the server keeps.
const goalRequestMaxWords = 120;
const goalRequestMaxPath = 200;

final _link = RegExp(r'(https?:|www\.|://)', caseSensitive: false);
final _spaces = RegExp(r'\s+');

/// Trimmed, spaces collapsed, cut to [max] characters.
String goalRequestText(String s, {int max = goalRequestMaxWords}) {
  final t = s.trim().replaceAll(_spaces, ' ');
  return t.length <= max ? t : t.substring(0, max).trimRight();
}

/// Pasted links are dropped (plan §1 item 4): such words are not sent.
bool goalRequestLooksLikeLink(String s) => _link.hasMatch(s);

class GoalNeed {
  GoalNeed._(this.kind, this.key, String words, String path)
    : words = goalRequestText(words),
      path = goalRequestText(path, max: goalRequestMaxPath);

  /// A job, by its O*NET or SOC code.
  factory GoalNeed.job(String code, String title, {required String path}) =>
      GoalNeed._(GoalNeedKind.job, code, title, path);

  /// A field of study, by its CIP code.
  factory GoalNeed.field(String cip, String title, {required String path}) =>
      GoalNeed._(GoalNeedKind.field, cip, title, path);

  /// A goal LearningApp lists with no lessons yet.
  factory GoalNeed.goal(String id, String title, {required String path}) =>
      GoalNeed._(GoalNeedKind.goal, id, title, path);

  /// The interview's picked tiles (question-map ids).
  factory GoalNeed.answer(
    List<String> tileIds,
    String label, {
    required String path,
  }) => GoalNeed._(GoalNeedKind.answer, tileIds.join(','), label, path);

  /// What the learner searched for.
  factory GoalNeed.search(String words, {required String path}) =>
      GoalNeed._(GoalNeedKind.search, null, words, path);

  final GoalNeedKind kind;
  final String? key;
  final String words;
  final String path;

  /// Whether the server would take it: words present and not a link.
  bool get sendable =>
      words.isNotEmpty && path.isNotEmpty && !goalRequestLooksLikeLink(words);

  /// The need's key in one shape, as `private.goal_finder_need_key` makes
  /// it: job codes without a trailing .00, tile ids sorted, search words in
  /// lower case. Used to remember on the device what was already asked.
  String get normalizedKey => switch (kind) {
    GoalNeedKind.job => (key ?? '').trim().replaceFirst(RegExp(r'\.00$'), ''),
    GoalNeedKind.goal => (key ?? '').trim().toLowerCase(),
    GoalNeedKind.answer =>
      ((key ?? '').split(',').toSet().toList()..sort()).join(','),
    GoalNeedKind.field => (key ?? '').trim(),
    GoalNeedKind.search => words.toLowerCase(),
  };

  String get id => '${kind.wire}:$normalizedKey';

  @override
  bool operator ==(Object other) =>
      other is GoalNeed && other.id == id && other.words == words;

  @override
  int get hashCode => Object.hash(id, words);
}

/// "Help me figure it out → job → Registered Nurses → To get a licence".
String goalRequestPath(List<String?> parts) => goalRequestText(
  [
    for (final p in parts)
      if (p != null && p.trim().isNotEmpty) p.trim(),
  ].join(' → '),
  max: goalRequestMaxPath,
);

enum GoalRequestOutcome { sent, alreadySent, rateLimited, off, failed }

/// Something made or brought in for a need (§5.3).
class GoalMadeLink {
  const GoalMadeLink({
    required this.kind,
    required this.ref,
    required this.title,
  });

  /// goal, lesson or resource (a catalog record id).
  final String kind;
  final String ref;
  final String title;

  static GoalMadeLink? fromJson(Object? j) {
    if (j is! Map) return null;
    final kind = j['kind'];
    final ref = j['ref'];
    if (kind is! String || ref is! String) return null;
    if (!const {'goal', 'lesson', 'resource'}.contains(kind)) return null;
    return GoalMadeLink(kind: kind, ref: ref, title: '${j['title'] ?? ref}');
  }

  /// In-app route; null for an outside resource (opened by its link).
  String? get route => switch (kind) {
    'goal' => '/target/$ref',
    'lesson' => '/lesson/$ref',
    _ => null,
  };

  static List<GoalMadeLink> listFromJson(Object? rows) => [
    if (rows is List)
      for (final r in rows)
        if (GoalMadeLink.fromJson(r) case final l?) l,
  ];
}

/// What happened to a request, in the fixed words learners see.
enum GoalRequestStatus {
  open('open', 'Waiting', 'We have it on our list.'),
  planned('planned', 'Planned', 'We plan to add it.'),
  made('made', 'Added', "It's here now."),
  declined('declined', 'Not for now', "We can't add it for now.");

  const GoalRequestStatus(this.wire, this.label, this.line);
  final String wire;
  final String label;
  final String line;

  static GoalRequestStatus fromWire(Object? v) => GoalRequestStatus.values
      .firstWhere((s) => s.wire == v, orElse: () => GoalRequestStatus.open);
}

/// One of a signed-in learner's own requests (Things you asked for).
class MyGoalRequest {
  const MyGoalRequest({
    required this.id,
    required this.words,
    required this.path,
    required this.askedAt,
    required this.status,
    this.decidedAt,
    this.made = const [],
  });

  final String id;
  final String words;
  final String path;
  final DateTime askedAt;
  final GoalRequestStatus status;
  final DateTime? decidedAt;
  final List<GoalMadeLink> made;

  /// Told once on opening the app: when it is made (§5.4 report-back).
  String get tellKey => '$id:${status.wire}';

  factory MyGoalRequest.fromJson(Map<String, dynamic> j) => MyGoalRequest(
    id: '${j['request_id']}',
    words: '${j['words'] ?? ''}',
    path: '${j['path'] ?? ''}',
    askedAt:
        DateTime.tryParse('${j['asked_at']}')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    status: GoalRequestStatus.fromWire(j['outcome']),
    decidedAt: DateTime.tryParse('${j['outcome_at']}')?.toLocal(),
    made: GoalMadeLink.listFromJson(j['made']),
  );
}

/// The one-time message when requests have been made, or null.
String? goalRequestReportBackMessage(List<MyGoalRequest> made) {
  if (made.isEmpty) return null;
  if (made.length == 1) {
    return 'You asked us to add "${made.single.words}". It\'s here now.';
  }
  return '${made.length} things you asked for are here now.';
}

/// One need on the owner's review list, with the counts that feed the
/// demand-driven ingestion plan's priority score as internal demand.
class GoalNeedReview {
  const GoalNeedReview({
    required this.id,
    required this.kind,
    required this.key,
    required this.label,
    required this.lastPath,
    required this.status,
    required this.requestCount,
    required this.accounts,
    required this.visitorRequests,
    required this.last30Days,
    required this.firstAskedAt,
    required this.lastAskedAt,
    this.paths = const [],
    this.links = const [],
  });

  final String id;
  final String kind;
  final String key;
  final String label;
  final String lastPath;
  final GoalRequestStatus status;
  final int requestCount;

  /// Accounts that asked (guests and signed in), each counted once.
  final int accounts;

  /// Requests from visitors with no session; they can't be told apart.
  final int visitorRequests;
  final int last30Days;
  final DateTime firstAskedAt;
  final DateTime lastAskedAt;
  final List<String> paths;
  final List<({String id, String kind, String ref})> links;

  /// People who asked, as far as we can tell.
  int get askers => accounts + visitorRequests;

  static int _int(Object? v) => v is num ? v.toInt() : 0;
  static DateTime _date(Object? v) =>
      DateTime.tryParse('$v')?.toLocal() ??
      DateTime.fromMillisecondsSinceEpoch(0);

  factory GoalNeedReview.fromJson(Map<String, dynamic> j) => GoalNeedReview(
    id: '${j['id']}',
    kind: '${j['need_kind']}',
    key: '${j['need_key']}',
    label: '${j['label'] ?? ''}',
    lastPath: '${j['last_path'] ?? ''}',
    status: GoalRequestStatus.fromWire(j['status']),
    requestCount: _int(j['request_count']),
    accounts: _int(j['accounts']),
    visitorRequests: _int(j['visitor_requests']),
    last30Days: _int(j['last_30_days']),
    firstAskedAt: _date(j['first_asked_at']),
    lastAskedAt: _date(j['last_asked_at']),
    paths: [
      if (j['paths'] case final List ps)
        for (final p in ps) '$p',
    ],
    links: [
      if (j['links'] case final List ls)
        for (final l in ls)
          if (l is Map)
            (id: '${l['id']}', kind: '${l['kind']}', ref: '${l['ref']}'),
    ],
  );
}

String _isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _yamlQuote(String s) => "'${s.replaceAll("'", "''")}'";

/// An `internal_demand` observation for a research file in
/// `data/research/opportunities/` (ingestion plan v1.2 §4.1, checked by
/// `tool/verify_research.py`). Counts only: never who asked.
String goalNeedResearchObservation(
  GoalNeedReview n, {
  required DateTime today,
  required String sourceLocator,
}) {
  final metric = '"Ask us to add this" requests for ${n.label}';
  final note =
      'From ${n.accounts} account${n.accounts == 1 ? '' : 's'} and '
      '${n.visitorRequests} visitor request${n.visitorRequests == 1 ? '' : 's'}; '
      '${n.last30Days} in the last 30 days. Need: ${n.kind} ${n.key}. '
      'Internal demand is sparse and selection-biased (plan v1.2 §4.1).';
  return [
    '- evidence_class: internal_demand',
    '  metric: ${_yamlQuote(metric)}',
    '  state: observed',
    '  value: ${n.requestCount}',
    '  unit: requests',
    '  period: ${_isoDay(n.firstAskedAt)} to ${_isoDay(today)}',
    '  geography: LearningApp learners (all places)',
    '  publisher: LearningApp (Ask us to add this)',
    '  source_locator: $sourceLocator',
    '  directness: direct',
    "  checked_on: '${_isoDay(today)}'",
    '  note: ${_yamlQuote(note)}',
  ].join('\n');
}

/// The need behind a plan card (§5.4): the job or goal it ended on, else
/// the picked tiles, else the search words. Null when there is nothing to
/// ask for. The path names where it came from and, when one was picked,
/// what it's for (an approved purpose answer, never an age or a state).
GoalNeed? planCardNeed({
  String? jobCode,
  String? jobTitle,
  String? goalId,
  String? goalTitle,
  List<String> tileIds = const [],
  String? tilesLabel,
  String? searchWords,
  String? purpose,
}) {
  String path(String kind, String what) =>
      goalRequestPath(['Help me figure it out', kind, what, purpose]);
  if (goalId != null && goalTitle != null) {
    return GoalNeed.goal(goalId, goalTitle, path: path('goal', goalTitle));
  }
  if (jobCode != null && jobTitle != null) {
    return GoalNeed.job(jobCode, jobTitle, path: path('job', jobTitle));
  }
  if (tileIds.isNotEmpty && tilesLabel != null && tilesLabel.isNotEmpty) {
    return GoalNeed.answer(tileIds, tilesLabel, path: path('area', tilesLabel));
  }
  final words = searchWords?.trim() ?? '';
  if (words.isEmpty || goalRequestLooksLikeLink(words)) return null;
  return GoalNeed.search(words, path: path('search', goalRequestText(words)));
}
