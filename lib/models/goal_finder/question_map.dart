/// The Help me figure it out question map
/// (`content/figure_it_out/question_map.json`, figure-it-out plan §3.8).
///
/// Every question, answer, picture and spoken label lives in that one file,
/// checked in CI by `tool/verify_figure_it_out.py` (six taps at most, no dead
/// ends, nothing outside or paid on the child path). The app only follows it.
library;

/// One of the interest tiles ("Building and fixing things").
class InterestTile {
  const InterestTile({
    required this.id,
    required this.label,
    required this.spoken,
    required this.picture,
    required this.interests,
    required this.fields,
    required this.jobGroups,
  });

  factory InterestTile.fromJson(Map<String, dynamic> json) => InterestTile(
    id: json['id'] as String,
    label: json['label'] as String,
    spoken: json['spoken'] as String,
    picture: json['picture'] as String,
    interests: [for (final i in json['interests'] as List) i as String],
    fields: [for (final f in json['fields'] as List) f as String],
    jobGroups: [for (final g in json['job_groups'] as List) g as String],
  );

  final String id;
  final String label;
  final String spoken;
  final String picture;

  /// O*NET interest areas (RIASEC names), one or two.
  final List<String> interests;

  /// Catalog cluster slugs.
  final List<String> fields;

  /// Two-digit SOC major groups ("29").
  final List<String> jobGroups;
}

class MapAnswer {
  const MapAnswer({
    required this.id,
    required this.label,
    required this.spoken,
    required this.picture,
    this.next,
    this.child = false,
    this.teen = false,
  });

  factory MapAnswer.fromJson(Map<String, dynamic> json, {String? next}) =>
      MapAnswer(
        id: json['id'] as String,
        label: json['label'] as String,
        spoken: json['spoken'] as String,
        picture: json['picture'] as String,
        next: json['next'] as String? ?? next,
        child: json['child'] == true,
        teen: json['teen'] == true,
      );

  final String id;
  final String label;
  final String spoken;
  final String picture;

  /// A question id or `end:<id>`. Null for ticked answers (pick_many), which
  /// go on with the question's own next.
  final String? next;

  /// Picked for a child under 13: the rest of the run follows the child rules.
  final bool child;

  /// Picked for a 13 to 17 year old: no pay, otherwise as for adults.
  final bool teen;
}

enum QuestionKind {
  pickOne,
  pickMany,
  pickTiles,
  suggestions,
  search,
  pickTopics,
  pickState,
  pickDate;

  static QuestionKind parse(String value) => switch (value) {
    'pick_one' => pickOne,
    'pick_many' => pickMany,
    'pick_tiles' => pickTiles,
    'suggestions' => suggestions,
    'search' => search,
    'pick_topics' => pickTopics,
    'pick_state' => pickState,
    'pick_date' => pickDate,
    _ => throw FormatException('Unknown question kind $value'),
  };
}

class MapQuestion {
  const MapQuestion({
    required this.id,
    required this.kind,
    required this.text,
    required this.spoken,
    required this.answers,
    this.template,
    this.next,
    this.skip,
    this.notSure,
    this.soFar = 'end:plan_card',
    this.max,
    this.suggest,
    this.search = const [],
    this.child = false,
    this.teen = false,
    this.purpose = false,
  });

  final String id;
  final QuestionKind kind;
  final String text;
  final String spoken;
  final List<MapAnswer> answers;

  /// The template it was made from ("level", "have", "state", "date").
  final String? template;
  final String? next;
  final String? skip;

  /// Where "Not sure" leads; null means the same as Skip.
  final String? notSure;
  final String soFar;

  /// pick_tiles: how many may be picked.
  final int? max;

  /// suggestions: "jobs", "goals", "credentials", "goal_jobs" (the jobs the
  /// picked goal leads to), or null for directions.
  final String? suggest;

  /// search: what it searches ("jobs", "goals", "credentials", ...).
  final List<String> search;
  final bool child;
  final bool teen;

  /// Asks what it's for or what they need: its answer is quoted in
  /// "Why this fits".
  final bool purpose;
}

/// Where a run ends.
class MapEnd {
  const MapEnd({
    required this.id,
    required this.label,
    required this.audience,
    required this.outsideLinks,
    required this.pay,
    this.route,
  });

  factory MapEnd.fromJson(String id, Map<String, dynamic> json) => MapEnd(
    id: id,
    label: json['label'] as String,
    audience: json['audience'] as String,
    outsideLinks: json['outside_links'] as bool,
    pay: json['pay'] as String,
    route: json['route'] as String?,
  );

  final String id;
  final String label;

  /// "adult", "child" or "any".
  final String audience;
  final bool outsideLinks;

  /// "never" or "adults_only".
  final String pay;
  final String? route;

  bool get forChild => audience == 'child';
}

class QuestionMap {
  QuestionMap({
    required this.start,
    required this.maxTaps,
    required this.interestAreas,
    required this.tiles,
    required this.questions,
    required this.ends,
  });

  factory QuestionMap.fromJson(Map<String, dynamic> json) {
    final templates = (json['templates'] as Map<String, dynamic>? ?? const {});
    final questions = <String, MapQuestion>{};
    for (final entry in (json['questions'] as Map<String, dynamic>).entries) {
      var raw = entry.value as Map<String, dynamic>;
      final template = raw['use'] as String?;
      if (template != null) {
        final base = templates[template] as Map<String, dynamic>?;
        if (base == null) {
          throw FormatException('Unknown template $template');
        }
        raw = {...base, ...raw};
      }
      final kind = QuestionKind.parse(raw['kind'] as String);
      // Template answers lead on with the question's own next.
      final answerNext = kind == QuestionKind.pickOne && template != null
          ? raw['next'] as String?
          : null;
      questions[entry.key] = MapQuestion(
        id: entry.key,
        kind: kind,
        text: raw['text'] as String,
        spoken: raw['spoken'] as String,
        answers: [
          for (final a in (raw['answers'] as List? ?? const []))
            MapAnswer.fromJson(a as Map<String, dynamic>, next: answerNext),
        ],
        template: template,
        next: raw['next'] as String?,
        skip: raw['skip'] as String?,
        notSure: raw['not_sure'] as String?,
        soFar: raw['so_far'] as String? ?? 'end:plan_card',
        max: raw['max'] as int?,
        suggest: raw['suggest'] as String?,
        search: [
          for (final s in (raw['search'] as List? ?? const [])) s as String,
        ],
        child: raw['child'] == true,
        teen: raw['teen'] == true,
        purpose: raw['purpose'] == true,
      );
    }
    return QuestionMap(
      start: json['start'] as String,
      maxTaps: json['max_taps'] as int,
      interestAreas: [
        for (final a in json['interest_areas'] as List) a as String,
      ],
      tiles: [
        for (final t in json['tiles'] as List)
          InterestTile.fromJson(t as Map<String, dynamic>),
      ],
      questions: questions,
      ends: {
        for (final e in (json['ends'] as Map<String, dynamic>).entries)
          e.key: MapEnd.fromJson(e.key, e.value as Map<String, dynamic>),
      },
    );
  }

  final String start;
  final int maxTaps;
  final List<String> interestAreas;
  final List<InterestTile> tiles;
  final Map<String, MapQuestion> questions;
  final Map<String, MapEnd> ends;

  InterestTile? tile(String id) {
    for (final t in tiles) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// The tiles whose job groups hold the most of [jobCodes] (SOC or O*NET
  /// codes), most first; tiles with none are left out. For opening the
  /// interview from a field of study.
  List<String> tilesForJobs(Iterable<String> jobCodes) {
    final groups = [
      for (final c in jobCodes)
        if (c.length >= 2) c.substring(0, 2),
    ];
    final counts = {
      for (final t in tiles) t.id: groups.where(t.jobGroups.contains).length,
    };
    return [
      for (final t in tiles)
        if (counts[t.id]! > 0) t.id,
    ]..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  /// `end:plan_card` → the plan_card end; a question id → null.
  MapEnd? endFor(String target) =>
      target.startsWith('end:') ? ends[target.substring(4)] : null;
}
