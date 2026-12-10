import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/companion/best_free_ways.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/companion/resource_catalog.dart';
import 'package:learning_pwa/models/content_generation/coverage_matrix.dart';
import 'package:learning_pwa/models/curriculum_node.dart';
import 'package:learning_pwa/models/learning_support/external_companion.dart';

CurriculumNode node(
  String id,
  String title, {
  String? parent,
  String? code,
  double? weight,
  int order = 0,
}) => CurriculumNode(
  id: id,
  targetVersionId: 'v1',
  parentId: parent,
  nodeType: parent == null ? 'domain' : 'objective',
  title: title,
  code: code,
  weight: weight,
  sortOrder: order,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

// 1.1 and 1.2 are a quarter each, 2.1 is half.
final outline = ResourceOutline.fromNodes([
  node('d1', 'Algebra', weight: 50, order: 1),
  node('d2', 'Functions', weight: 50, order: 2),
  node('o1', 'Exponents', parent: 'd1', code: '1.1', order: 1),
  node('o2', 'Radicals', parent: 'd1', code: '1.2', order: 2),
  node('o3', 'Graphs', parent: 'd2', code: '2.1', order: 1),
]);

Map<String, dynamic> record(
  String id, {
  String access = 'free_no_login',
  String status = 'approved',
  String reviewer = 'ai',
  String? publisherKind,
  int? minAge,
  bool fee = false,
  bool? captions,
}) => {
  'id': id,
  'kind': 'course',
  'publisher': 'Pub $id',
  'title': 'Course $id',
  'canonical_url': 'https://example.org/$id',
  'access': access,
  'price': access == 'paid'
      ? {'band': 'under_25', 'currency': 'USD', 'checked_at': '2026-11-01'}
      : null,
  'captions': captions,
  'metadata_checked_at': '2026-11-26',
  'publisher_kind': publisherKind,
  'min_age': minAge,
  'pays_exam_fee': fee
      ? {
          'exam': 'CLEP',
          'fee_usd': 97,
          'condition': 'pass the course',
          'not_covered': 'test centre fee',
          'source_url': 'https://example.org/faq',
          'fee_source_url': 'https://example.org/fee',
        }
      : null,
  'review': {
    'status': status,
    'reviewer_kind': reviewer,
    'reviewer_model': 'm',
    'reviewed_on': '2026-11-25',
  },
};

Map<String, dynamic> map(
  String id,
  List<String> codes, {
  bool practice = false,
  String status = 'approved',
  String depth = 'teaches',
}) => {
  'target_slug': 's1',
  'resource_id': id,
  'review': {'status': status},
  'coverage': [
    for (final c in ['1.1', '1.2', '2.1'])
      {
        'objective': c,
        'covered': codes.contains(c),
        'sections': [
          if (codes.contains(c))
            {
              'label': 'Part $c',
              'locator': null,
              'start_seconds': null,
              'end_seconds': null,
              'depth': depth,
              'has_practice': practice,
              'confidence': 'high',
            },
        ],
      },
  ],
};

ResourceCatalog catalogOf(
  List<Map<String, dynamic>> resources,
  List<Map<String, dynamic>> maps,
) => ResourceCatalog.fromJson({
  'format': 'la-resource-catalog/1',
  'resources': resources,
  'maps': maps,
});

List<String> order(BestFreeWays w) => [
  for (final x in w.ways) x.ours ? 'ours' : x.resource!.id,
];

const all = {'1.1', '1.2', '2.1'};

void main() {
  test('a course that pays the exam fee comes first, even covering less', () {
    final list = bestFreeWays(
      targetSlug: 's1',
      outline: outline,
      catalog: catalogOf(
        [record('wide'), record('fee', fee: true, access: 'free_with_login')],
        [
          map('wide', ['1.1', '1.2', '2.1'], practice: true),
          map('fee', ['1.1', '2.1']),
        ],
      ),
      ours: const OurLessons(covered: all, practised: all),
    );
    expect(order(list), ['fee', 'wide', 'ours']);
    expect(
      list.ways.first.reasons,
      containsAllInOrder([
        'free course',
        'pays the \$97 CLEP fee when you pass the course',
        'test centre fee not covered',
        'covers about 75% of this goal',
        'free sign-up',
      ]),
    );
  });

  test('our lessons lead only when they score better', () {
    final catalog = catalogOf(
      [record('a')],
      [
        map('a', ['1.1', '2.1']),
      ],
    );
    // Ours covers more: first.
    expect(
      order(
        bestFreeWays(
          targetSlug: 's1',
          outline: outline,
          catalog: catalog,
          ours: const OurLessons(covered: all, practised: {}),
        ),
      ),
      ['ours', 'a'],
    );
    // A full tie: the outside course comes first.
    expect(
      order(
        bestFreeWays(
          targetSlug: 's1',
          outline: outline,
          catalog: catalog,
          ours: const OurLessons(covered: {'1.1', '2.1'}, practised: {}),
        ),
      ),
      ['a', 'ours'],
    );
    // Same coverage, ours has practice and the course hasn't: ours.
    expect(
      order(
        bestFreeWays(
          targetSlug: 's1',
          outline: outline,
          catalog: catalog,
          ours: const OurLessons(
            covered: {'1.1', '2.1'},
            practised: {'1.1', '2.1'},
          ),
        ),
      ),
      ['ours', 'a'],
    );
  });

  test('who made and checked it counts before practice', () {
    final list = bestFreeWays(
      targetSlug: 's1',
      outline: outline,
      catalog: catalogOf(
        [
          record('company', publisherKind: 'company'),
          record('uni', publisherKind: 'university'),
          record('person', reviewer: 'human'),
        ],
        [
          map('company', ['2.1'], practice: true),
          map('uni', ['2.1']),
          map('person', ['2.1']),
        ],
      ),
    );
    expect(order(list).take(2), unorderedEquals(['uni', 'person']));
    expect(order(list).last, 'company');
  });

  test('paid, unreviewed and other goals are never listed', () {
    final list = bestFreeWays(
      targetSlug: 's1',
      outline: outline,
      catalog: catalogOf(
        [
          record('paid', access: 'paid'),
          record('pending', status: 'pending'),
          record('mapPending'),
          record('ok'),
        ],
        [
          map('paid', ['1.1', '1.2', '2.1']),
          map('pending', ['1.1']),
          map('mapPending', ['1.1'], status: 'pending'),
          map('ok', ['1.1']),
          {
            ...map('ok', ['2.1']),
            'target_slug': 'other',
          },
        ],
      ),
    );
    expect(order(list), ['ok']);
    expect(list.ways.single.coverage, closeTo(0.25, 1e-9));
  });

  test('a course for 13 and older is left out on the under-13 path', () {
    final catalog = catalogOf(
      [record('ms', minAge: 13, fee: true, access: 'free_with_login')],
      [
        map('ms', ['1.1']),
      ],
    );
    expect(
      order(bestFreeWays(targetSlug: 's1', outline: outline, catalog: catalog)),
      ['ms'],
      reason: 'age unknown or a teen: listed',
    );
    expect(
      order(
        bestFreeWays(
          targetSlug: 's1',
          outline: outline,
          catalog: catalog,
          age: 15,
        ),
      ),
      ['ms'],
    );
    expect(
      bestFreeWays(
        targetSlug: 's1',
        outline: outline,
        catalog: catalog,
        age: 12,
      ).isEmpty,
      isTrue,
    );
  });

  test('weak when nothing covers at least half; "introduces" is not cover', () {
    final list = bestFreeWays(
      targetSlug: 's1',
      outline: outline,
      catalog: catalogOf(
        [record('a'), record('b')],
        [
          map('a', ['1.1']),
          map('b', ['1.1', '1.2', '2.1'], depth: 'introduces'),
        ],
      ),
    );
    expect(order(list), ['a']);
    expect(list.weak, isTrue);
    expect(const BestFreeWays([]).weak, isTrue);
  });

  test('our lessons are read from the published Coverage Matrix', () {
    CoverageRow row(
      String code,
      CoverageState teach, {
      CoverageState practice = CoverageState.gap,
    }) => CoverageRow(
      objectiveId: 'id$code',
      code: code,
      title: code,
      cells: {
        CoverageRole.teach: teach,
        CoverageRole.practice: practice,
        CoverageRole.check: CoverageState.gap,
      },
    );
    final ours = OurLessons.fromRows([
      row('1.1', CoverageState.aiWritten, practice: CoverageState.aiWritten),
      row('1.2', CoverageState.draft),
      row('2.1', CoverageState.gap),
    ]);
    expect(ours.covered, {'1.1'});
    expect(ours.practised, {'1.1'});
    expect(ours.madeWith, 'written with AI');
    final list = bestFreeWays(
      targetSlug: 's1',
      outline: outline,
      catalog: catalogOf([], []),
      ours: ours,
    );
    expect(list.ways.single.checkedLine, contains('written with AI'));
    expect(list.ways.single.reasons, contains('no sign-in'));
  });

  test(
    'the shipped catalog: Modern States pays the CLEP fee on both goals',
    () {
      final c = ResourceCatalog.fromJson(
        jsonDecode(
              File('assets/companion/resource_catalog.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
      for (final id in [
        'modern-states-college-algebra',
        'modern-states-introductory-psychology',
      ]) {
        final r = c.resources.firstWhere((r) => r.id == id);
        expect(r.paysExamFee?.feeUsd, 97, reason: id);
        expect(r.paysExamFee?.exam, 'CLEP', reason: id);
        expect(r.minAge, 13, reason: id);
        expect(r.access, ExternalAccess.freeWithLogin, reason: id);
      }
    },
  );

  test('nothing but the learner benefit can move a way up', () {
    for (final path in [
      'lib/models/companion/best_free_ways.dart',
      'lib/providers/best_free_ways_provider.dart',
      'lib/widgets/companion/best_free_ways_card.dart',
    ]) {
      final source = File(path).readAsStringSync().toLowerCase();
      for (final word in [
        'affiliate_',
        'sponsor',
        'promoted',
        'placement_',
        'boost',
        'commission',
        'referral',
      ]) {
        expect(
          source.contains(word),
          isFalse,
          reason: '$path must not mention $word',
        );
      }
    }
  });
}
