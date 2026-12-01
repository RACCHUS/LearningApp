import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/services/scope_resolver.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test_helpers/fake_supabase_client.dart';

void main() {
  group('ScopeResolver and the resolve_scope RPC', () {
    final testContext = LearningContext(
      id: 'ctx-fast-01',
      userId: 'user-fast-01',
      label: 'Security+ Scope',
      rootType: ContextRootType.target,
      rootId: '77777777-7777-4000-8000-777777777777',
      targetVersionId: '88888888-8888-4000-8000-888888888888',
      scopeMode: ScopeMode.coreOnly,
      lastActiveAt: DateTime.now(),
    );

    test(
      'never uses resolve_scope: Start must open lessons, not curriculum nodes',
      () async {
        // The server RPC listed curriculum NODES as lesson activities, so the
        // Learn card's Start opened a node id as a lesson and failed (found in
        // the ingestion plan IN-8 walk-through, 2026-11-30). The resolver now
        // always uses the specified cascade, which reads the lesson bindings.
        var rpcCalls = 0;
        final client = FakeSupabaseClient()
          ..rpcHandler = (fn, {params}) {
            if (fn == 'resolve_scope') rpcCalls++;
            return {
              'context_id': 'ctx-fast-01',
              'curriculum_node_ids': ['node-a'],
              'ordered_activities': [
                {
                  'activity_id': 'node-a',
                  'kind': 'lesson',
                  'source': 'official',
                  'is_required': true,
                  'title': 'Domain A',
                },
              ],
            };
          }
          ..setTableData('curriculum_nodes', [
            {
              'id': 'node-a',
              'target_version_id': testContext.targetVersionId,
              'title': 'Domain A',
              'sort_order': 1,
            },
          ])
          ..setTableData('curriculum_node_concepts', [])
          ..setTableData('curriculum_node_lessons', [
            {
              'curriculum_node_id': 'node-a',
              'lesson_id': 'lesson-a',
              'sort_order': 0,
              'lessons': {'id': 'lesson-a', 'title': 'Lesson A'},
            },
          ])
          ..setTableData('curriculum_node_modules', [])
          ..setTableData('curriculum_node_courses', [])
          ..setTableData('user_curriculum_resources', []);

        final scope = await ScopeResolver(
          supabase: client,
        ).resolveScope(testContext);

        expect(rpcCalls, 0);
        expect(scope.orderedActivities.map((a) => a.activityId), ['lesson-a']);
        expect(scope.orderedActivities.single.curriculumNodeId, 'node-a');
      },
    );

    test(
      'falls back to the client cascade when resolve_scope RPC throws',
      () async {
        // Previously the cascade hit an unstubbed mock and crashed, and the
        // final safety net returned an empty scope, so this test could not tell
        // a working fallback from a broken one. Now the cascade has data and the
        // test asserts its result.
        final client = FakeSupabaseClient()
          ..rpcHandler = (fn, {params}) {
            throw const PostgrestException(message: 'Simulated RPC failure');
          }
          ..setTableData('curriculum_nodes', [
            {
              'id': 'node-a',
              'target_version_id': testContext.targetVersionId,
              'title': 'Domain A',
              'sort_order': 1,
            },
            {
              'id': 'node-other',
              'target_version_id': 'another-version',
              'title': 'Elsewhere',
              'sort_order': 1,
            },
          ])
          ..setTableData('curriculum_node_concepts', [
            {
              'curriculum_node_id': 'node-a',
              'concept_id': 'concept-core',
              'relevance': 'core',
            },
            {
              'curriculum_node_id': 'node-a',
              'concept_id': 'concept-related',
              'relevance': 'related',
            },
            {
              'curriculum_node_id': 'node-other',
              'concept_id': 'concept-elsewhere',
              'relevance': 'core',
            },
          ]);

        final scope = await ScopeResolver(
          supabase: client,
        ).resolveScope(testContext);

        expect(scope.contextId, 'ctx-fast-01');
        expect(scope.curriculumNodeIds, ['node-a']);
        expect(scope.coreConceptIds, ['concept-core']);
        expect(scope.relatedConceptIds, ['concept-related']);
      },
    );

    test('lessons follow the outline: domain order, then objective order', () {
      // sort_order restarts under each domain, so 1.1 and 3.1 share 1.
      final order = ScopeResolver.outlineOrder([
        {'id': 'd3', 'parent_id': null, 'sort_order': 3},
        {'id': 'd1', 'parent_id': null, 'sort_order': 1},
        {'id': 'o3-1', 'parent_id': 'd3', 'sort_order': 1},
        {'id': 'o1-2', 'parent_id': 'd1', 'sort_order': 2},
        {'id': 'o1-1', 'parent_id': 'd1', 'sort_order': 1},
        {'id': 'orphan', 'parent_id': 'missing', 'sort_order': 0},
      ]);
      final ids = order.keys.toList()
        ..sort((a, b) => order[a]!.compareTo(order[b]!));
      expect(ids, ['orphan', 'd1', 'o1-1', 'o1-2', 'd3', 'o3-1']);
    });

    test(
      'a guest who cannot read personal lessons still gets the official ones',
      () async {
        final client = _GuestClient()
          ..setTableData('curriculum_nodes', [
            {
              'id': 'node-a',
              'target_version_id': testContext.targetVersionId,
              'title': 'Domain A',
              'sort_order': 1,
            },
          ])
          ..setTableData('curriculum_node_concepts', [])
          ..setTableData('curriculum_node_lessons', [
            {
              'curriculum_node_id': 'node-a',
              'lesson_id': 'lesson-a',
              'sort_order': 0,
              'lessons': {'id': 'lesson-a', 'title': 'Lesson A'},
            },
          ])
          ..setTableData('curriculum_node_modules', [])
          ..setTableData('curriculum_node_courses', []);

        final scope = await ScopeResolver(
          supabase: client,
        ).resolveScope(testContext);

        expect(scope.orderedActivities.map((a) => a.activityId), ['lesson-a']);
      },
    );
  });
}

/// Signed-out guests are refused user_curriculum_resources (42501).
class _GuestClient extends FakeSupabaseClient {
  @override
  SupabaseQueryBuilder from(String table) {
    if (table == 'user_curriculum_resources') {
      throw const PostgrestException(
        message: 'permission denied',
        code: '42501',
      );
    }
    return super.from(table);
  }
}
