import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/utils/outline_order.dart';

typedef _Node = ({String id, String? parent, int sort});

List<String> _order(List<_Node> nodes) => inOutlineOrder(
  nodes,
  id: (n) => n.id,
  parentId: (n) => n.parent,
  sortOrder: (n) => n.sort,
).map((n) => n.id).toList();

void main() {
  test('parents come before their children, siblings by position', () {
    // The position restarts under each parent, so 1.1 and 2.1 share 1.
    expect(
      _order([
        (id: '2.1', parent: '2', sort: 1),
        (id: '2', parent: null, sort: 2),
        (id: '1.2', parent: '1', sort: 2),
        (id: '1', parent: null, sort: 1),
        (id: '1.1', parent: '1', sort: 1),
      ]),
      ['1', '1.1', '1.2', '2', '2.1'],
    );
  });

  test('siblings that share a position keep the order they came in', () {
    expect(
      _order([
        (id: 'b', parent: null, sort: 0),
        (id: 'a', parent: null, sort: 0),
      ]),
      ['b', 'a'],
    );
  });

  test('no node is lost when a parent is missing or points in a circle', () {
    expect(
      _order([
        (id: 'x', parent: 'y', sort: 1),
        (id: 'y', parent: 'x', sort: 2),
        (id: 'orphan', parent: 'gone', sort: 3),
      ]),
      ['orphan', 'x', 'y'],
    );
  });
}
