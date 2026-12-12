import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:learning_pwa/providers/lesson_ai_provenance_provider.dart';
import 'package:learning_pwa/services/lesson/lesson_ai_provenance_service.dart';
import 'package:learning_pwa/widgets/lesson/ai_provenance_note.dart';

class _FakeApi implements LessonAiProvenanceApi {
  _FakeApi(this.rows, {this.fail = false});
  final List<LessonAiProvenance> rows;
  final bool fail;
  int reads = 0;

  @override
  Future<List<LessonAiProvenance>> forLesson(String lessonId) async {
    reads++;
    if (fail) throw Exception('read failed');
    return rows;
  }

  @override
  Future<int> record(String lessonId, LessonAiSources sources) async => 0;
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    _FakeApi api, {
    List<String> tags = const ['ai-generated', 'unreviewed'],
    bool isOwner = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [lessonAiProvenanceApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: Scaffold(
            body: AiProvenanceNote(
              lessonId: 'l1',
              tags: tags,
              isOwner: isOwner,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final at = DateTime.utc(2026, 12, 11, 12);
  final day = DateFormat('d MMM y').format(at.toLocal());

  testWidgets('the owner sees which AI wrote the lesson and when', (
    tester,
  ) async {
    final api = _FakeApi([
      LessonAiProvenance(
        provider: 'anthropic',
        model: 'claude-haiku-5-5',
        generatedAt: at,
      ),
    ]);
    await pump(tester, api);
    expect(
      find.text(
        'Written by AI (Claude Haiku 5.5) on $day. Not checked by a person.',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Written by AI (Claude Haiku 5.5) on $day. Not checked by a person.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'a lesson saved before provenance says the details were not recorded',
    (tester) async {
      await pump(tester, _FakeApi(const []));
      expect(
        find.text(
          'Made with AI (details not recorded). Not checked by a person.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'someone else reading a public AI lesson is told only that AI made it',
    (tester) async {
      final api = _FakeApi(const []);
      await pump(tester, api, isOwner: false);
      expect(
        find.text('Made with AI. Not checked by a person.'),
        findsOneWidget,
      );
      expect(api.reads, 0, reason: 'only the owner can read the details');
    },
  );

  testWidgets('a failed read never claims the details are missing', (
    tester,
  ) async {
    await pump(tester, _FakeApi(const [], fail: true));
    expect(find.text('Made with AI. Not checked by a person.'), findsOneWidget);
  });

  testWidgets('lessons not made with AI show nothing', (tester) async {
    final api = _FakeApi(const []);
    await pump(tester, api, tags: const ['notes']);
    expect(find.byKey(const Key('lesson_ai_provenance_note')), findsNothing);
    expect(api.reads, 0);
  });
}
