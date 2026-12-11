import '../learning_target.dart';
import '../reminders/content_date.dart';

/// A checked list of what is usually needed for a next step (a job, college,
/// the FAFSA, a scholarship, an apprenticeship). Next-steps plan NS-1,
/// section 7. Content only: a learner's ticks stay on their device and are
/// never readiness evidence.
class ReadinessChecklist {
  const ReadinessChecklist({
    required this.id,
    required this.key,
    required this.revision,
    required this.title,
    required this.summary,
    required this.suggestedFor,
    required this.items,
    required this.sources,
  });

  /// The published revision's id: the freshness item key.
  final String id;
  final String key;
  final int revision;
  final String title;
  final String summary;

  /// Goal types this checklist is suggested for, as wire names.
  final List<String> suggestedFor;
  final List<ReadinessChecklistItem> items;
  final List<ReadinessChecklistSource> sources;

  bool isSuggestedFor(TargetType type) => suggestedFor.contains(type.toDbString());

  factory ReadinessChecklist.fromJson(Map<String, dynamic> json) {
    return ReadinessChecklist(
      id: '${json['id']}',
      key: '${json['key']}',
      revision: (json['revision'] as num?)?.toInt() ?? 1,
      title: '${json['title'] ?? ''}',
      summary: '${json['summary'] ?? ''}',
      suggestedFor: [
        for (final t in (json['suggested_for'] as List? ?? const [])) '$t',
      ],
      items: [
        for (final i in (json['items'] as List? ?? const []))
          if (i is Map) ReadinessChecklistItem.fromJson(Map<String, dynamic>.from(i)),
      ],
      sources: ReadinessChecklistSource.listFrom(json['sources']),
    );
  }
}

/// Who an item is only for. The app does not know the learner's age or job,
/// so these items are shown to everyone with a plain label.
enum ReadinessChecklistCondition {
  under18('under_18', 'If you are under 18'),
  federalJob('federal_job', 'For a federal government job');

  const ReadinessChecklistCondition(this.wireName, this.label);
  final String wireName;
  final String label;

  static ReadinessChecklistCondition? parse(Object? wire) {
    for (final c in values) {
      if (c.wireName == wire) return c;
    }
    return null;
  }
}

class ReadinessChecklistItem {
  const ReadinessChecklistItem({
    required this.id,
    required this.text,
    this.why,
    this.onlyIf,
    this.sources = const [],
    this.dates = const [],
  });

  final String id;
  final String text;
  final String? why;
  final ReadinessChecklistCondition? onlyIf;

  /// Empty for general advice: the screen says so instead of a source.
  final List<ReadinessChecklistSource> sources;

  /// Checked dates offered for Remind me and Add to calendar (may be empty).
  final List<ContentDate> dates;

  factory ReadinessChecklistItem.fromJson(Map<String, dynamic> json) {
    return ReadinessChecklistItem(
      id: '${json['id']}',
      text: '${json['text'] ?? ''}',
      why: json['why'] is String ? json['why'] as String : null,
      onlyIf: ReadinessChecklistCondition.parse(json['only_if']),
      sources: ReadinessChecklistSource.listFrom(json['sources']),
      dates: ContentDate.listFrom(json['dates']),
    );
  }
}

class ReadinessChecklistSource {
  const ReadinessChecklistSource({required this.title, required this.url});

  final String title;
  final String url;

  static List<ReadinessChecklistSource> listFrom(Object? raw) => [
        for (final s in (raw as List? ?? const []))
          if (s is Map && s['url'] is String && '${s['url']}'.startsWith('https://'))
            ReadinessChecklistSource(title: '${s['title'] ?? s['url']}', url: '${s['url']}'),
      ];
}

/// What this device keeps for one goal: checklists the learner added or
/// removed against the suggestions, and ticked item ids per checklist key.
class GoalChecklistState {
  const GoalChecklistState({
    this.added = const {},
    this.removed = const {},
    this.ticks = const {},
  });

  final Set<String> added;
  final Set<String> removed;
  final Map<String, Set<String>> ticks;

  static const empty = GoalChecklistState();

  /// The checklists shown on the goal: suggested ones the learner did not
  /// remove, then the ones they added, in catalogue order.
  List<ReadinessChecklist> shown(List<ReadinessChecklist> all, TargetType type) => [
        for (final c in all)
          if (added.contains(c.key) || (c.isSuggestedFor(type) && !removed.contains(c.key))) c,
      ];

  bool isTicked(String checklistKey, String itemId) =>
      ticks[checklistKey]?.contains(itemId) ?? false;

  /// Ticked items that still exist in [checklist]: an item dropped in a later
  /// revision no longer counts.
  int tickedCount(ReadinessChecklist checklist) =>
      checklist.items.where((i) => isTicked(checklist.key, i.id)).length;

  GoalChecklistState toggle(String checklistKey, String itemId) {
    final current = {...?ticks[checklistKey]};
    if (!current.remove(itemId)) current.add(itemId);
    return GoalChecklistState(
      added: added,
      removed: removed,
      ticks: {...ticks, checklistKey: current},
    );
  }

  GoalChecklistState add(String checklistKey) => GoalChecklistState(
        added: {...added, checklistKey},
        removed: {...removed}..remove(checklistKey),
        ticks: ticks,
      );

  GoalChecklistState remove(String checklistKey) => GoalChecklistState(
        added: {...added}..remove(checklistKey),
        removed: {...removed, checklistKey},
        ticks: ticks,
      );

  Map<String, dynamic> toJson() => {
        'added': added.toList()..sort(),
        'removed': removed.toList()..sort(),
        'ticks': {
          for (final e in ticks.entries)
            if (e.value.isNotEmpty) e.key: e.value.toList()..sort(),
        },
      };

  factory GoalChecklistState.fromJson(Map<String, dynamic> json) {
    Set<String> strings(Object? raw) => {for (final s in (raw as List? ?? const [])) '$s'};
    final ticks = json['ticks'];
    return GoalChecklistState(
      added: strings(json['added']),
      removed: strings(json['removed']),
      ticks: {
        if (ticks is Map)
          for (final e in ticks.entries) '${e.key}': strings(e.value),
      },
    );
  }
}
