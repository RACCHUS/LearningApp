import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/ingest_curriculum.dart';

/// Ingestion plan D-14 (option B): only approved held-out items are sent.
void main() {
  Map<String, dynamic> loadFile(String name) {
    dynamic toDart(dynamic n) => n is YamlMap
        ? <String, dynamic>{for (final e in n.entries) e.key.toString(): toDart(e.value)}
        : n is YamlList
            ? n.map(toDart).toList()
            : n;
    final raw = File('content/held_out/$name.yaml').readAsStringSync();
    return (toDart(loadYaml(raw)) as Map).cast<String, dynamic>();
  }

  Map<String, dynamic> load() => loadFile('open_openstax_college_algebra_1e_ch1');

  const slug = 'open-openstax-college-algebra-1e';

  test('unreviewed items are never sent', () {
    final file = load();
    for (final item in (file['items'] as List).cast<Map<String, dynamic>>()) {
      item.remove('review');
    }
    final payload = buildHeldOutPayload(file, targetSlug: slug);
    expect(payload.items, isEmpty);
    expect(payload.skipped, 36);
  });

  test('the reviewed College Algebra set sends all 36, labelled as AI-reviewed', () {
    final payload = buildHeldOutPayload(load(), targetSlug: slug);
    expect(payload.items, hasLength(36));
    expect(payload.items.every((i) => (i['review'] as Map)['reviewer_kind'] == 'ai'), isTrue);
    expect(payload.items.every((i) => (i['review'] as Map)['reviewer_model'] == 'claude-sonnet-5-5'), isTrue);
  });

  test('an approved item is sent with its concepts and the file author', () {
    final file = load();
    final items = (file['items'] as List).cast<Map<String, dynamic>>();
    for (final item in items) {
      item.remove('review');
    }
    items.first['review'] = {
      'reviewer_ref': 'ai-review:claude-sonnet-5-5',
      'reviewer_kind': 'ai',
      'reviewer_model': 'claude-sonnet-5-5',
      'reviewer_qualification': 'AI review checklist v1 + independent SymPy check',
      'reviewed_on': '2026-11-20',
      'review_status': 'approved',
      'rights_review_status': 'approved',
    };
    items[1]['review'] = {'review_status': 'pending'};
    final payload = buildHeldOutPayload(file, targetSlug: slug);
    expect(payload.items, hasLength(1));
    expect(payload.skipped, 35);
    final sent = payload.items.single;
    expect(sent['key'], 'ca1e-ho-1-1-a');
    expect(sent['concept_slugs'], ['open-openstax-college-algebra-1e-1-1']);
    expect((sent['review'] as Map)['author_ref'], 'ai-drafted-by-claude');
    expect((sent['review'] as Map)['ai_drafted'], isTrue);
    expect((sent['review'] as Map)['reviewer_kind'], 'ai');
    expect((sent['review'] as Map)['reviewer_model'], 'claude-sonnet-5-5');
    expect(sent.containsKey('verify'), isFalse, reason: 'the sympy block stays in the repository');
  });

  test('each Excel item is linked only to the concepts it names', () {
    final payload = buildHeldOutPayload(loadFile('excel_fundamentals'), targetSlug: 'software-excel-fundamentals');
    expect(payload.items, hasLength(15));
    final byKey = {for (final i in payload.items) i['key']: i['concept_slugs']};
    expect(byKey['xl-ho-1-1-a'], ['spreadsheet-range-summation']);
    expect(byKey['xl-ho-1-1-f'], ['spreadsheet-cell-reference']);
    expect(byKey['xl-ho-1-1-g'], ['spreadsheet-formula-recalculation']);
  });

  test('an item that names no concepts gets all of its objective\'s', () {
    final file = loadFile('excel_fundamentals');
    final first = (file['items'] as List).cast<Map<String, dynamic>>().first..remove('concepts');
    final payload = buildHeldOutPayload(file, targetSlug: 'software-excel-fundamentals');
    expect(payload.items.firstWhere((i) => i['key'] == first['id'])['concept_slugs'], [
      'spreadsheet-cell-reference',
      'spreadsheet-formula-recalculation',
      'spreadsheet-range-summation',
    ]);
  });

  test('an item naming no concept, or one outside its objective, is refused', () {
    for (final bad in [
      <String>[],
      ['document-heading-styles'],
      'spreadsheet-cell-reference',
      null,
    ]) {
      final file = loadFile('excel_fundamentals');
      (file['items'] as List).cast<Map<String, dynamic>>().first['concepts'] = bad;
      expect(() => buildHeldOutPayload(file, targetSlug: 'software-excel-fundamentals'),
          throwsA(isA<Exception>()), reason: '$bad');
    }
  });

  test('a file for another target is refused', () {
    expect(() => buildHeldOutPayload(load(), targetSlug: 'software-excel-fundamentals'),
        throwsA(isA<Exception>()));
  });
}
