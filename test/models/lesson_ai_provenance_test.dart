import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/lesson_ai_provenance.dart';

LessonAiProvenance row(
  String provider,
  String model, {
  DateTime? at,
  String? version,
}) => LessonAiProvenance(
  provider: provider,
  model: model,
  generatedAt: at ?? DateTime(2026, 12, 11, 12),
  promptVersion: version,
);

void main() {
  group('model names', () {
    test('Claude and Gemini model ids read as plain names', () {
      expect(
        aiModelDisplayName('anthropic', 'claude-haiku-5-5'),
        'Claude Haiku 5.5',
      );
      expect(
        aiModelDisplayName('claude', 'claude-sonnet-5'),
        'Claude Sonnet 5',
      );
      expect(
        aiModelDisplayName('gemini', 'gemini-2.5-flash'),
        'Gemini 2.5 Flash',
      );
      expect(
        aiModelDisplayName('gemini', 'gemini-2.5-flash-lite'),
        'Gemini 2.5 Flash Lite',
      );
      expect(
        aiModelDisplayName('gemini', 'gemini-2.5-pro-preview-06-05'),
        'Gemini 2.5 Pro',
      );
      expect(aiModelDisplayName('gemini', 'gemini-flash-latest'), 'Gemini');
      expect(aiModelDisplayName('anthropic', 'claude-x'), 'Claude');
      expect(aiModelDisplayName('other', 'x'), isNull);
    });
  });

  group('the line on a saved lesson', () {
    final day = DateFormat('d MMM y').format(DateTime(2026, 12, 11, 12));

    test('one free-AI reply names the model and the date', () {
      expect(
        lessonAiProvenanceLine([row('anthropic', 'claude-haiku-5-5')]),
        'Written by AI (Claude Haiku 5.5) on $day. Not checked by a person.',
      );
    });

    test(
      'a lesson saved before provenance says its details were not recorded',
      () {
        expect(
          lessonAiProvenanceLine(const []),
          'Made with AI (details not recorded). Not checked by a person.',
        );
      },
    );

    test('unreadable details say only that AI made it', () {
      expect(
        lessonAiProvenanceLine(null),
        'Made with AI. Not checked by a person.',
      );
    });

    test('several models are all named, once each, in recorded order', () {
      expect(
        lessonAiProvenanceLine([
          row('anthropic', 'claude-haiku-5-5'),
          row('gemini', 'gemini-2.5-flash'),
          row('anthropic', 'claude-haiku-5-5'),
          row('own_key', 'gpt-4o-mini'),
        ]),
        'Written by AI (Claude Haiku 5.5, Gemini 2.5 Flash and your own key: '
        'gpt-4o-mini) on $day. Not checked by a person.',
      );
    });

    test('replies from different days give a range', () {
      final first = DateFormat('d MMM y').format(DateTime(2026, 12, 9, 12));
      expect(
        lessonAiProvenanceLine([
          row('gemini', 'gemini-2.5-flash', at: DateTime(2026, 12, 11, 12)),
          row('gemini', 'gemini-2.5-flash', at: DateTime(2026, 12, 9, 12)),
        ]),
        'Written by AI (Gemini 2.5 Flash) between $first and $day. '
        'Not checked by a person.',
      );
    });

    test('a prompt version is named when the server recorded one', () {
      expect(
        lessonAiProvenanceLine([
          row('gemini', 'gemini-2.5-flash', version: 'free-ai-v1'),
        ]),
        'Written by AI (Gemini 2.5 Flash) on $day. Prompt version free-ai-v1. '
        'Not checked by a person.',
      );
    });
  });

  group('reading rows', () {
    test('a server row parses; a damaged one is skipped', () {
      final p = LessonAiProvenance.fromJson({
        'provider': 'anthropic',
        'model': 'claude-haiku-5-5',
        'prompt_version': null,
        'generated_at': '2026-12-11T10:00:00+00:00',
      })!;
      expect(p.provider, 'anthropic');
      expect(p.model, 'claude-haiku-5-5');
      expect(p.promptVersion, isNull);
      expect(p.generatedAt, DateTime.utc(2026, 12, 11, 10));
      expect(LessonAiProvenance.fromJson({'provider': 'gemini'}), isNull);
      expect(LessonAiProvenance.fromJson('x'), isNull);
    });
  });

  group('sources sent on save', () {
    const receipt = '0b7f6f7e-1f1a-4c55-9a43-1b2c3d4e5f60';

    test('sources round-trip and damaged ones are dropped', () {
      const free = AiReplySource.freeAi(receipt);
      const own = AiReplySource.ownKey('gpt-4o-mini');
      expect(AiReplySource.fromJson(free.toJson()), free);
      expect(AiReplySource.fromJson(own.toJson()), own);
      expect(AiReplySource.fromJson({'receipt': 'not-a-uuid'}), isNull);
      expect(AiReplySource.fromJson({'own_key_model': '<script>'}), isNull);
      expect(AiReplySource.fromJson(null), isNull);
    });

    test('duplicates collapse into one receipt list and one model list', () {
      final s = LessonAiSources.from(const [
        AiReplySource.freeAi(receipt),
        AiReplySource.freeAi(receipt),
        AiReplySource.ownKey('gpt-4o-mini'),
      ]);
      expect(s.receiptIds, [receipt]);
      expect(s.ownKeyModels, ['gpt-4o-mini']);
      expect(s.isEmpty, isFalse);
      expect(LessonAiSources.none.isEmpty, isTrue);
    });
  });
}
