import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/providers/lesson_version_provider.dart';
import 'package:learning_pwa/services/lesson/content_loading_service.dart';

import '../../test_helpers/fake_supabase_client.dart';

const _lesson = 'lesson-1';

Map<String, dynamic> _block(String id, {String lesson = _lesson}) => {
  'id': id,
  'lesson_id': lesson,
  'sort_order': 1,
  'block_type': 'markdown',
  'content': {'text': id},
  'metadata': <String, dynamic>{},
  'created_at': '2026-12-04T00:00:00Z',
  'updated_at': '2026-12-04T00:00:00Z',
};

void main() {
  group('what the server answers', () {
    test('no comparison, or the published version: the published blocks', () {
      expect(otherLessonVersion(null, _lesson), isNull);
      expect(
        otherLessonVersion({'version': 'published', 'blocks': null}, _lesson),
        isNull,
      );
    });

    test('the other version comes with its blocks, in order', () {
      final blocks = otherLessonVersion({
        'version': 'other',
        'blocks': [_block('b2'), _block('b1')],
      }, _lesson);
      expect(blocks!.map((b) => b.id), ['b2', 'b1']);
    });

    test('anything else is refused', () {
      for (final answer in [
        {'version': 'third', 'blocks': <Object>[]},
        {'version': 'other', 'blocks': <Object>[]},
        {'version': 'other', 'blocks': null},
        {
          'version': 'other',
          'blocks': [_block('b1', lesson: 'lesson-2')],
        },
      ]) {
        expect(() => otherLessonVersion(answer, _lesson), throwsA(anything));
      }
    });
  });

  group('the lesson', () {
    late FakeSupabaseClient client;

    setUp(() {
      client = FakeSupabaseClient()
        ..setTableData('lessons', [
          {
            'id': _lesson,
            'title': 'Percent',
            'created_at': '2026-11-01T00:00:00Z',
            'updated_at': '2026-11-01T00:00:00Z',
            'user_id': 'owner-1',
          },
        ])
        ..setTableData('lesson_blocks', [_block('published')]);
    });

    Future<List<String>> shown(
      Future<List<LessonBlock>?> Function(String)? other,
    ) async => [
      for (final b in (await ContentLoadingService(
        supabase: client,
        otherVersion: other,
      ).loadUnifiedLesson(_lesson)).blocks)
        b.id,
    ];

    test('opens as published without a comparison', () async {
      expect(await shown(null), ['published']);
      expect(await shown((_) async => null), ['published']);
    });

    test('opens with the other version when the person is to see it', () async {
      expect(
        await shown((_) async => [LessonBlock.fromJson(_block('other'))]),
        ['other'],
      );
    });

    test('whose published text did not load is not replaced', () async {
      client.setTableData('lesson_blocks', []);
      expect(
        await shown((_) async => [LessonBlock.fromJson(_block('other'))]),
        isEmpty,
      );
    });
  });

  test('while the switches are not connected, nothing is asked', () async {
    var asked = 0;
    final container = ProviderContainer(
      overrides: [
        lessonVersionRpcProvider.overrideWithValue((_) async => asked++),
      ],
    );
    addTearDown(container.dispose);
    expect(await container.read(otherLessonVersionProvider)(_lesson), isNull);
    expect(asked, 0);
    expect(SiteFeatureKeys.learningLessonComparisons, 'learning.lesson_comparisons');
  });
}
