import 'package:learning_pwa/models/goal_finder/job_finder.dart';

/// Help me figure it out, FIO-10 (LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09
/// .md §7): the topic directory, a reviewed list of well-known things people
/// learn, whether or not the app has lessons for them. The files live in
/// `data/directory/` and are checked by `tool/verify_topic_directory.py`.
/// Everything here runs on the device; what a learner types is never sent
/// anywhere.

/// The directory's files, in the order they are read. Each is listed under
/// assets in pubspec.yaml (the validator checks that).
const topicDirectoryFiles = [
  'data/directory/sources.json',
  'data/directory/life_tests.json',
  'data/directory/school.json',
  'data/directory/skills.json',
  'data/directory/hobbies.json',
  'data/directory/sports.json',
];

/// What kind of thing an entry is, in plain words.
const topicKindLabels = {
  'life_test': 'Life test',
  'driving_test': 'Driving test',
  'safety_training': 'Safety training',
  'equivalency_exam': 'High-school equivalency test',
  'exam': 'Exam',
  'ap_exam': 'AP exam',
  'clep_exam': 'CLEP exam',
  'school_subject': 'School subject',
  'college_course': 'College course',
  'everyday_skill': 'Everyday skill',
  'digital_skill': 'Phone and computer skill',
  'money_skill': 'Money skill',
  'health_skill': 'Health and safety',
  'hobby': 'Hobby',
  'art_music': 'Art and music',
  'sport': 'Sport',
  'game': 'Game',
  'language': 'Language',
};

/// Who runs an outside site, and what we may do with it (plan §11).
class DirectorySource {
  const DirectorySource({
    required this.id,
    required this.publisher,
    required this.reuse,
  });

  final String id;
  final String publisher;

  /// 'public_domain', 'copy_with_credit' or 'link_only'.
  final String reuse;
}

/// One free way to learn an entry: an outside page, linked as-is.
class DirectoryLink {
  const DirectoryLink({
    required this.title,
    required this.url,
    required this.source,
    this.signup = false,
  });

  final String title;
  final Uri url;
  final DirectorySource source;

  /// The site needs a (free) account.
  final bool signup;
}

/// The official credential an entry leads to, and who issues it.
class DirectoryCredential {
  const DirectoryCredential({
    required this.name,
    required this.issuer,
    this.url,
  });

  final String name;
  final String issuer;
  final Uri? url;
}

class DirectoryEntry {
  const DirectoryEntry({
    required this.id,
    required this.name,
    required this.spoken,
    required this.picture,
    required this.kind,
    required this.region,
    required this.checkedOn,
    required this.checkedBy,
    required this.checkBy,
    this.alsoCalled = const [],
    this.group,
    this.credential,
    this.freeWays = const [],
    this.goalSlug,
    this.route,
    this.routeTitle,
    this.leadsTo = const [],
  });

  final String id;
  final String name;
  final String spoken;
  final String picture;
  final String kind;

  /// 'US', or a state code.
  final String region;
  final List<String> alsoCalled;
  final String? group;

  /// Null when there is no official credential.
  final DirectoryCredential? credential;

  /// Best first, in the reviewed order.
  final List<DirectoryLink> freeWays;

  /// Ours: a goal (by slug) or a page of the app with its title.
  final String? goalSlug;
  final String? route;
  final String? routeTitle;

  /// Ids of entries that usually come next.
  final List<String> leadsTo;

  final DateTime checkedOn;

  /// 'ai', 'person' or 'automatic'.
  final String checkedBy;
  final DateTime checkBy;

  String get kindLabel => topicKindLabels[kind] ?? 'Topic';

  bool get hasOurs => goalSlug != null || route != null;

  /// Nothing to learn from yet: on the owner's review list (§7).
  bool get isGap => freeWays.isEmpty && !hasOurs;
}

/// Entries that are one thing in many states (the driving tests).
class DirectoryGroup {
  const DirectoryGroup({
    required this.id,
    required this.name,
    required this.spoken,
    required this.picture,
  });

  final String id;
  final String name;
  final String spoken;
  final String picture;
}

/// One search result: an entry, or a group of matching entries.
class DirectoryHit {
  const DirectoryHit.entry(DirectoryEntry this.entry, {this.alsoCalled})
    : group = null,
      entries = const [];

  const DirectoryHit.group(DirectoryGroup this.group, this.entries)
    : entry = null,
      alsoCalled = null;

  final DirectoryEntry? entry;

  /// The other name that matched, when the name itself didn't.
  final String? alsoCalled;
  final DirectoryGroup? group;
  final List<DirectoryEntry> entries;
}

class TopicDirectory {
  TopicDirectory({required this.entries, required this.groups})
    : byId = {for (final e in entries) e.id: e};

  /// Reads the files in [topicDirectoryFiles] order: sources first.
  factory TopicDirectory.fromFiles(List<Map<String, dynamic>> files) {
    final sources = <String, DirectorySource>{};
    final entries = <DirectoryEntry>[];
    final groups = <String, DirectoryGroup>{};
    for (final file in files) {
      for (final raw in file['sources'] as List? ?? const []) {
        final s = raw as Map<String, dynamic>;
        sources[s['id'] as String] = DirectorySource(
          id: s['id'] as String,
          publisher: s['publisher'] as String,
          reuse: s['reuse'] as String,
        );
      }
      final rawGroups = file['groups'] as Map<String, dynamic>? ?? const {};
      for (final g in rawGroups.entries) {
        final v = g.value as Map<String, dynamic>;
        groups[g.key] = DirectoryGroup(
          id: g.key,
          name: v['name'] as String,
          spoken: v['spoken'] as String,
          picture: v['picture'] as String,
        );
      }
      for (final raw in file['entries'] as List? ?? const []) {
        entries.add(_entry(raw as Map<String, dynamic>, sources));
      }
    }
    return TopicDirectory(entries: entries, groups: groups);
  }

  static DirectoryEntry _entry(
    Map<String, dynamic> e,
    Map<String, DirectorySource> sources,
  ) {
    final cred = e['credential'] as Map<String, dynamic>?;
    final ours = e['ours'] as Map<String, dynamic>?;
    final checked = e['checked'] as Map<String, dynamic>;
    return DirectoryEntry(
      id: e['id'] as String,
      name: e['name'] as String,
      spoken: e['spoken'] as String,
      picture: e['picture'] as String,
      kind: e['kind'] as String,
      region: e['region'] as String,
      alsoCalled: [for (final a in e['also_called'] as List? ?? const []) '$a'],
      group: e['group'] as String?,
      credential: cred == null
          ? null
          : DirectoryCredential(
              name: cred['name'] as String,
              issuer: cred['issuer'] as String,
              url: cred['url'] == null
                  ? null
                  : Uri.parse(cred['url'] as String),
            ),
      freeWays: [
        for (final raw in e['free_ways'] as List? ?? const [])
          if (raw is Map<String, dynamic> && sources[raw['source']] != null)
            DirectoryLink(
              title: raw['title'] as String,
              url: Uri.parse(raw['url'] as String),
              source: sources[raw['source']]!,
              signup: raw['signup'] == true,
            ),
      ],
      goalSlug: ours?['goal'] as String?,
      route: ours?['route'] as String?,
      routeTitle: ours?['title'] as String?,
      leadsTo: [for (final l in e['leads_to'] as List? ?? const []) '$l'],
      checkedOn: DateTime.parse(checked['on'] as String),
      checkedBy: checked['by'] as String,
      checkBy: DateTime.parse(checked['check_by'] as String),
    );
  }

  final List<DirectoryEntry> entries;
  final Map<String, DirectoryEntry> byId;
  final Map<String, DirectoryGroup> groups;

  /// Entries for what the learner typed, best first, at most [limit] rows.
  ///
  /// The same forgiving match as the job search: names beat other names,
  /// whole words beat word starts beat typos, then shorter names. When two
  /// or more entries of one group match (every state's driving test), they
  /// share one row, so "permit test" doesn't fill the list with states.
  List<DirectoryHit> search(String query, {int limit = 6}) {
    final typed = jobSearchWords(query);
    if (typed.isEmpty) return const [];
    final hits = <(int, DirectoryEntry, String?)>[];
    for (final e in entries) {
      final nameWords = jobSearchWords(e.name);
      final fit = searchWordsFit(typed, nameWords);
      if (fit != null) {
        final first =
            nameWords.isNotEmpty && nameWords.first.startsWith(typed.first);
        hits.add((fit * 2 + (first ? 0 : 1), e, null));
        continue;
      }
      int? best;
      String? bestName;
      for (final name in e.alsoCalled) {
        final f = searchWordsFit(typed, jobSearchWords(name));
        if (f != null && (best == null || f < best)) {
          best = f;
          bestName = name;
        }
      }
      if (best != null) hits.add((7 + best, e, bestName));
    }
    hits.sort((a, b) {
      final rank = a.$1.compareTo(b.$1);
      return rank != 0 ? rank : a.$2.name.length.compareTo(b.$2.name.length);
    });
    final byGroup = <String, List<DirectoryEntry>>{};
    for (final h in hits) {
      if (h.$2.group case final g?) byGroup.putIfAbsent(g, () => []).add(h.$2);
    }
    final rows = <DirectoryHit>[];
    final shownGroups = <String>{};
    for (final h in hits) {
      final g = h.$2.group;
      if (g != null && byGroup[g]!.length > 1 && groups[g] != null) {
        if (shownGroups.add(g)) {
          final members = [...byGroup[g]!]
            ..sort((a, b) => a.name.compareTo(b.name));
          rows.add(DirectoryHit.group(groups[g]!, members));
        }
        continue;
      }
      rows.add(DirectoryHit.entry(h.$2, alsoCalled: h.$3));
    }
    return rows.take(limit).toList();
  }

  /// The entries [entry] leads to that exist.
  List<DirectoryEntry> next(DirectoryEntry entry) => [
    for (final id in entry.leadsTo)
      if (byId[id] case final e?) e,
  ];

  /// Entries with nothing to learn from yet, for the owner's review list.
  List<DirectoryEntry> get gaps => [
    for (final e in entries)
      if (e.isGap) e,
  ];
}
