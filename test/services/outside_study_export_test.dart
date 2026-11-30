import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/content_generation/coverage_matrix.dart';
import 'package:learning_pwa/models/curriculum_node.dart';
import 'package:learning_pwa/models/learning_support/external_companion.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/target_coverage_provider.dart';
import 'package:learning_pwa/providers/target_readiness_provider.dart';
import 'package:learning_pwa/services/companion/learner_resource_store.dart';
import 'package:learning_pwa/services/companion/outside_study_export.dart';
import 'package:learning_pwa/widgets/companion/learner_resources_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final at = DateTime.utc(2026, 11, 30, 9, 5);

  test('the copy holds everything the learner added, in plain names', () {
    final studied = DateTime.utc(2026, 11, 28, 18);
    final doc = OutsideStudyExport.document(
      [
        LearnerResource(
          id: 'r1',
          targetId: 't1',
          title: 'My course',
          kind: LearnerResourceKind.videoSeries,
          url: 'https://example.org/c',
          access: ExternalAccess.paid,
          catalogId: 'some-catalog-id',
          objectives: {'1.2': null, '1.1': studied},
          sections: [
            ResourceSection(
              title: 'Unit 1',
              objectiveKeys: const {'1.2', '1.1'},
              source: SectionMapSource.outlineMatch,
              minutes: 25,
              startSeconds: 135,
              studiedAt: studied,
            ),
          ],
        ),
      ],
      at: at,
      goalTitles: const {'t1': 'CLEP College Algebra'},
    );
    expect(doc['format'], 'learningapp-outside-study/1');
    expect(doc['exported_at'], '2026-11-30T09:05:00.000Z');
    expect(doc['note'], contains('never count toward readiness'));
    final r = (doc['resources'] as List).single as Map;
    expect(r['name'], 'My course');
    expect(r['kind'], 'video_series');
    expect(r['link'], 'https://example.org/c');
    expect(r['cost'], 'paid');
    expect(r['from_catalog'], 'some-catalog-id');
    expect(r['goal'], 'CLEP College Algebra');
    expect(r['covers'], [
      {'objective': '1.1', 'studied_at': '2026-11-28T18:00:00.000Z'},
      {'objective': '1.2', 'studied_at': null},
    ]);
    expect(r['outline'], [
      {
        'position': 1,
        'part': 'Unit 1',
        'objectives': ['1.1', '1.2'],
        'proposed_by': 'outline_match',
        'minutes': 25,
        'starts_at_seconds': 135,
        'studied_at': '2026-11-28T18:00:00.000Z',
      },
    ]);
  });

  test('the copy is valid JSON even when nothing was added, and carries no account id', () {
    final text = OutsideStudyExport.json(const [], at: at);
    final back = jsonDecode(text) as Map;
    expect(back['resources'], isEmpty);
    expect(text, isNot(contains('user_id')));
    expect(OutsideStudyExport.filenameAt(at), 'learningapp-outside-study-20261130.json');
  });

  group('from the goal card', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<List<({String filename, String json})>> pump(WidgetTester tester, {bool supported = true}) async {
      final saved = <({String filename, String json})>[];
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            learnerResourcesEnabledProvider.overrideWithValue(true),
            learnerResourcesUseAccountProvider.overrideWithValue(false),
            learnerResourceStoreProvider.overrideWithValue(LocalLearnerResourceStore()),
            targetCurriculumNodesProvider.overrideWith((ref, id) async => const <CurriculumNode>[]),
            objectiveReadinessProvider.overrideWith((ref, id) async => null),
            targetCoverageProvider.overrideWith((ref, slug) async => CoverageSummary([])),
            // The copy looks up each goal's name; a goal it can't read is left as its id.
            targetDetailProvider.overrideWith((ref, id) async => null),
            outsideStudyDownloaderProvider.overrideWithValue(({required filename, required json}) {
              if (!supported) return false;
              saved.add((filename: filename, json: json));
              return true;
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LearnerResourcesCard(targetId: 't1', targetVersionId: 'v1', targetSlug: 's1'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return saved;
    }

    testWidgets('there is nothing to download until something is added', (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('learner_resources_export')), findsNothing);
    });

    testWidgets('one tap saves every resource, including those in other goals', (tester) async {
      final store = LocalLearnerResourceStore();
      final id = await store.save(targetId: 't1', title: 'Here', kind: LearnerResourceKind.book);
      await store.setObjectives(id, {'1.1'});
      await store.save(targetId: 'another-goal', title: 'Elsewhere', kind: LearnerResourceKind.course);
      final saved = await pump(tester);

      await tester.tap(find.byKey(const Key('learner_resources_export')));
      await tester.pumpAndSettle();

      expect(saved, hasLength(1));
      expect(saved.single.filename, matches(RegExp(r'^learningapp-outside-study-\d{8}\.json$')));
      final names = [for (final r in (jsonDecode(saved.single.json) as Map)['resources'] as List) (r as Map)['name']];
      expect(names, unorderedEquals(['Here', 'Elsewhere']));
      expect(find.textContaining('saving a copy (2 in all your goals)'), findsOneWidget);
    });

    testWidgets('where a file cannot be downloaded the learner is told, not left guessing', (tester) async {
      await LocalLearnerResourceStore().save(targetId: 't1', title: 'Here', kind: LearnerResourceKind.book);
      final saved = await pump(tester, supported: false);
      await tester.tap(find.byKey(const Key('learner_resources_export')));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      expect(find.text('Downloading a file only works in a web browser.'), findsOneWidget);
    });
  });
}
