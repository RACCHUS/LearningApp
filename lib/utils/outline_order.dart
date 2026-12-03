/// [nodes] as the outline reads: each parent before its children, siblings by
/// [sortOrder]. Siblings that share a position keep the order they came in.
///
/// Sorting a flat list by `sort_order` alone is not enough: the number
/// restarts under each parent, so 1.1, 2.1 and 3.1 all have the same one.
List<T> inOutlineOrder<T>(
  Iterable<T> nodes, {
  required String Function(T node) id,
  required String? Function(T node) parentId,
  required int Function(T node) sortOrder,
}) {
  final indexed = nodes.indexed.toList()
    ..sort((a, b) {
      final c = sortOrder(a.$2).compareTo(sortOrder(b.$2));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final sorted = [for (final (_, node) in indexed) node];
  final ids = {for (final node in sorted) id(node)};
  // A node whose parent is not in the list is shown at the top level.
  final children = <String?, List<T>>{};
  for (final node in sorted) {
    final parent = parentId(node);
    children
        .putIfAbsent(ids.contains(parent) ? parent : null, () => [])
        .add(node);
  }

  final seen = <String>{};
  final ordered = <T>[];
  void visit(String? parent) {
    for (final node in children[parent] ?? <T>[]) {
      if (!seen.add(id(node))) continue;
      ordered.add(node);
      visit(id(node));
    }
  }

  visit(null);
  // Nodes in a cycle are never reached from a root; they go last.
  for (final node in sorted) {
    if (seen.add(id(node))) ordered.add(node);
  }
  return ordered;
}
