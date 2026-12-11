/// "Can you do this?": a self-check list built from a goal's outline
/// (figure-it-out plan §4.1 "My level", §10.2, FIO-11), for goals with no
/// short check, or for learners who'd rather tick than answer questions.
///
/// It is the learner's own word, never evidence: readiness still comes only
/// from the app's own checks (plan §3.5). The ticks live in memory on the
/// device and are gone when the page closes.
library;

import 'package:learning_pwa/models/curriculum_node.dart';

/// One thing to tick.
class SelfCheckItem {
  const SelfCheckItem({required this.id, required this.title});

  final String id;
  final String title;
}

/// A top-level topic of the outline and the things in it.
class SelfCheckTopic {
  const SelfCheckTopic({
    required this.id,
    required this.title,
    required this.items,
  });

  final String id;
  final String title;

  /// Its parts, or the topic itself when it has none (or the list is long).
  final List<SelfCheckItem> items;
}

enum CanDo { yes, notYet, notSure }

/// The list for one goal.
class SelfCheckList {
  const SelfCheckList(this.topics);

  /// From the goal's curriculum nodes, in outline order. Each top-level
  /// topic lists its direct parts; when that would be more than [maxItems]
  /// things, each topic is one thing instead, so the list stays short.
  factory SelfCheckList.fromNodes(
    List<CurriculumNode> nodes, {
    int maxItems = 30,
  }) {
    int byOrder(CurriculumNode a, CurriculumNode b) {
      final o = a.sortOrder.compareTo(b.sortOrder);
      return o != 0 ? o : a.title.compareTo(b.title);
    }

    bool shown(CurriculumNode n) => n.title.trim().isNotEmpty;
    final top = [
      for (final n in nodes)
        if (n.parentId == null && shown(n)) n,
    ]..sort(byOrder);
    final children = <String, List<CurriculumNode>>{};
    for (final n in nodes) {
      if (n.parentId != null && shown(n)) {
        children.putIfAbsent(n.parentId!, () => []).add(n);
      }
    }
    for (final list in children.values) {
      list.sort(byOrder);
    }
    var total = 0;
    for (final t in top) {
      final parts = children[t.id]?.length ?? 0;
      total += parts == 0 ? 1 : parts;
    }
    final flat = total > maxItems;
    return SelfCheckList([
      for (final t in top.take(maxItems))
        SelfCheckTopic(
          id: t.id,
          title: t.title,
          items: flat || (children[t.id]?.isEmpty ?? true)
              ? [SelfCheckItem(id: t.id, title: t.title)]
              : [
                  for (final c in children[t.id]!)
                    SelfCheckItem(id: c.id, title: c.title),
                ],
        ),
    ]);
  }

  final List<SelfCheckTopic> topics;

  bool get isEmpty => topics.isEmpty;

  List<SelfCheckItem> get items => [for (final t in topics) ...t.items];
}

/// What the ticks come to. Not a score: a place to start.
class SelfCheckResult {
  SelfCheckResult(this.list, this.answers);

  final SelfCheckList list;

  /// By item id. Unanswered items count as "not sure".
  final Map<String, CanDo> answers;

  CanDo _of(SelfCheckItem i) => answers[i.id] ?? CanDo.notSure;

  int get total => list.items.length;
  int get canDo => list.items.where((i) => _of(i) == CanDo.yes).length;

  /// Every part ticked "Yes".
  List<SelfCheckTopic> get known => [
    for (final t in list.topics)
      if (t.items.every((i) => _of(i) == CanDo.yes)) t,
  ];

  /// Topics with something not yet (or not sure), in outline order.
  List<SelfCheckTopic> get toLearn => [
    for (final t in list.topics)
      if (!t.items.every((i) => _of(i) == CanDo.yes)) t,
  ];

  /// Where to start: the first topic in the outline with a "Not yet",
  /// else the first with a "Not sure". Null when everything is "Yes".
  SelfCheckTopic? get startWith {
    for (final t in list.topics) {
      if (t.items.any((i) => _of(i) == CanDo.notYet)) return t;
    }
    for (final t in list.topics) {
      if (t.items.any((i) => _of(i) == CanDo.notSure)) return t;
    }
    return null;
  }
}
