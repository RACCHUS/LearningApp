import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/scope.dart';
import 'package:learning_pwa/services/course_service.dart';
import 'package:learning_pwa/services/learning_target_service.dart';
import 'package:learning_pwa/services/lesson_service.dart';
import 'package:learning_pwa/services/scope_resolver.dart';

import '../test_helpers/fake_supabase_client.dart';

const _version = '88888888-8888-4000-8000-888888888888';
const _course = '77777777-7777-4000-8000-777777777777';

Map<String, dynamic> _node(
  String id,
  String? parent,
  int sort, [
  int day = 1,
]) => {
  'id': id,
  'target_version_id': _version,
  'parent_id': parent,
  'node_type': parent == null ? 'domain' : 'objective',
  'title': id,
  'sort_order': sort,
  'created_at': '2026-01-0${day}T00:00:00Z',
  'updated_at': '2026-01-0${day}T00:00:00Z',
};

final _outline = [
  _node('1.1', '1', 1),
  _node('2', null, 2),
  _node('1', null, 1),
  _node('2.1', '2', 1),
  _node('1.2', '1', 2),
];
const _inOrder = ['1', '1.1', '1.2', '2', '2.1'];

LearningContext _context(ContextRootType type) => LearningContext(
  id: 'ctx',
  userId: 'user',
  label: 'Context',
  rootType: type,
  rootId: _course,
  targetVersionId: type == ContextRootType.target ? _version : null,
  lastActiveAt: DateTime(2026),
);

class _NoLessonService extends Fake implements LessonService {}

void main() {
  test('every .order( call in lib/ says which way it sorts', () {
    // postgrest-dart sorts DESCENDING when `ascending` is left out, unlike SQL
    // and the JavaScript client. Leaving it out listed course outlines from
    // last to first (found live, 2026-12-03).
    final unclear = <String>[];
    var calls = 0;
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      for (final call in RegExp(r'\.order\(').allMatches(source)) {
        calls++;
        var depth = 1;
        var end = call.end;
        while (depth > 0 && end < source.length) {
          if (source[end] == '(') depth++;
          if (source[end] == ')') depth--;
          end++;
        }
        if (!source.substring(call.end, end).contains('ascending:')) {
          final line = '\n'.allMatches(source.substring(0, call.start)).length;
          unclear.add('${file.path}:${line + 1}');
        }
      }
    }
    expect(calls, greaterThan(50));
    expect(unclear, isEmpty);
  });

  test('a goal outline reads from its first topic to its last', () async {
    final service = LearningTargetService(
      supabase: FakeSupabaseClient()
        ..setTableData('curriculum_nodes', _outline),
    );
    final nodes = await service.getCurriculumNodes(_version);
    expect(nodes.map((n) => n.id), _inOrder);
  });

  test('topics that share a position are listed as they were added', () async {
    final service = LearningTargetService(
      supabase: FakeSupabaseClient()
        ..setTableData('curriculum_nodes', [
          _node('third', null, 0, 3),
          _node('first', null, 0),
          _node('second', null, 0, 2),
        ]),
    );
    final nodes = await service.getCurriculumNodes(_version);
    expect(nodes.map((n) => n.id), ['first', 'second', 'third']);
  });

  test('a new topic goes after the ones already there', () async {
    final client = FakeSupabaseClient()
      ..setTableData('curriculum_nodes', [
        _node('first', null, 0),
        _node('last', null, 4),
      ]);
    await LearningTargetService(
      supabase: client,
    ).addCurriculumNode(targetVersionId: _version, title: 'New');
    expect(client.insertedRecords.single['sort_order'], 5);
  });

  test('the first topic of an empty outline gets position 0', () async {
    final client = FakeSupabaseClient();
    await LearningTargetService(
      supabase: client,
    ).addCurriculumNode(targetVersionId: _version, title: 'New');
    expect(client.insertedRecords.single['sort_order'], 0);
  });

  test('the outline kept for offline use is in the same order', () async {
    final nodes = await ScopeResolver(
      supabase: FakeSupabaseClient()
        ..setTableData('curriculum_nodes', _outline),
    ).resolveCurriculumNodes(_context(ContextRootType.target));
    expect(nodes.map((n) => n.id), _inOrder);
  });

  test('an outline a device stored in the old order is put right', () {
    final stored = ContextCurriculumSnapshot.fromJson({
      'context_id': 'ctx',
      'target_version_id': _version,
      'nodes': _outline.reversed.toList(),
    });
    expect(stored.nodes.map((n) => n.id), _inOrder);
  });

  final courseLessons = [
    for (final i in [1, 0, 2])
      {
        'id': 'link-$i',
        'course_id': _course,
        'module_id': _course,
        'lesson_id': 'lesson-$i',
        'order_index': i,
        'added_at': '2026-01-01T00:00:00Z',
        'lessons': {'id': 'lesson-$i', 'title': 'Lesson $i'},
      },
  ];

  test('course lessons are listed first to last', () async {
    // Removing a lesson renumbers the rest from this list, so a reversed list
    // was also saved reversed.
    final client = FakeSupabaseClient()
      ..setTableData('course_lessons', courseLessons);
    final lessons = await CourseService(
      supabase: client,
      lessonService: _NoLessonService(),
    ).getCourseLessons(_course);
    expect(lessons.map((l) => l.lessonId), [
      'lesson-0',
      'lesson-1',
      'lesson-2',
    ]);
  });

  for (final type in [ContextRootType.course, ContextRootType.module]) {
    test('a ${type.name} is studied first lesson to last', () async {
      final scope = await ScopeResolver(
        supabase: FakeSupabaseClient()
          ..setTableData('course_lessons', courseLessons),
      ).resolveScope(_context(type));
      expect(scope.orderedActivities.map((a) => a.activityId), [
        'lesson-0',
        'lesson-1',
        'lesson-2',
      ]);
    });
  }
}
