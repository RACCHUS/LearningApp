import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

/// Every wrong answer that carries a `misconception_id` must be the number a
/// learner gets by making exactly the mistake the label names. Otherwise a
/// "you may be mixing up…" suggestion could be shown for a different slip.
///
/// This is a deterministic check, not a review of the teaching: it proves
/// the labelled numbers follow from the named mistake. It was added with the
/// AI review of 2026-11-30 (not a person's review; `evidence.human_reviewed`
/// stays false in the Bridge files).
num _n(Object? v) => num.parse(v.toString());

/// The value a learner reaches by making the named mistake, from the check's
/// own inputs. A label with no rule here fails the test, so a new label
/// cannot ship without one.
final Map<String, num Function(String template, Map<String, dynamic> i)>
_rules = {
  // 4⁻² read as −(4²).
  'exp-negative-makes-negative': (t, i) =>
      -math.pow(_n(i['base']), _n(i['exponent']).abs()),
  // a/b + c/d read as (a+c)/(b+d).
  'fra-adds-bottoms': (t, i) =>
      (_n(i['a']) + _n(i['c'])) / (_n(i['b']) + _n(i['d'])),
  'rem-is-quotient': (t, i) => _n(i['dividend']) ~/ _n(i['divisor']),
  'rem-is-decimal': (t, i) => _n(i['dividend']) / _n(i['divisor']),
  // The stop value counted as one more value.
  'include-stop': (t, i) {
    final start = _n(i['start']).toInt();
    final stop = _n(i['stop']).toInt();
    final step = _n(i['step']).toInt();
    var count = 0;
    for (var v = start; step > 0 ? v < stop : v > stop; v += step) {
      count++;
    }
    return count + 1;
  },
  'ooo-left-to-right': (t, i) => switch (t) {
    'add_product' => (_n(i['a']) + _n(i['b'])) * _n(i['c']),
    'subtract_quotient' => (_n(i['a']) - _n(i['b'])) / _n(i['c']),
    _ => throw StateError('no left-to-right rule for template $t'),
  },
  'pc-new-value-as-base': (t, i) =>
      (_n(i['new']) - _n(i['original'])) / _n(i['new']) * 100,
  'pof-forgets-hundred': (t, i) => _n(i['percent']) * _n(i['whole']),
  'sci-wrong-direction': (t, i) =>
      _n(i['coefficient']) * math.pow(10, -_n(i['exponent'])),
  'pf-adds-sign-only': (t, i) => _n(i['value']),
  'sqrt-halves': (t, i) => _n(i['radicand']) / 2,
};

void _collectItems(Object? node, List<Map<String, dynamic>> out) {
  if (node is Map<String, dynamic>) {
    if (node['options'] is List) out.add(node);
    for (final v in node.values) {
      _collectItems(v, out);
    }
  } else if (node is List) {
    for (final v in node) {
      _collectItems(v, out);
    }
  }
}

void main() {
  final files =
      Directory('content/bridges')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.bridge.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('every labelled wrong answer is the result of the named mistake', () {
    var labelled = 0;
    for (final file in files) {
      final bridge =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final declared = {
        for (final m in (bridge['misconceptions'] as List? ?? const []))
          (m as Map<String, dynamic>)['misconception_id'] as String,
      };
      final items = <Map<String, dynamic>>[];
      _collectItems(bridge, items);
      for (final item in items) {
        for (final option in (item['options'] as List)) {
          final o = option as Map<String, dynamic>;
          final id = o['misconception_id'] as String?;
          if (id == null) continue;
          labelled++;
          final where =
              '${bridge['bridge_id']} ${item['item_id']} option '
              '${o['option_id']} ($id)';
          expect(declared, contains(id), reason: '$where: label not declared');
          expect(
            o['option_id'],
            isNot(item['correct_option_id']),
            reason: '$where: the correct answer carries a label',
          );
          final rule = _rules[id];
          expect(rule, isNotNull, reason: '$where: no rule for this label');
          final expected = rule!(
            item['template'] as String,
            item['inputs'] as Map<String, dynamic>,
          );
          final shown = _n(o['value']);
          // Shown values may be rounded for display (6.33, −33.3).
          final tolerance = 0.002 * math.max(expected.abs(), 1e-12);
          expect(
            (shown - expected).abs() <= tolerance,
            isTrue,
            reason: '$where: shows $shown, the named mistake gives $expected',
          );
        }
      }
    }
    // Guards against the walker silently finding nothing.
    expect(labelled, greaterThanOrEqualTo(21));
  });
}
