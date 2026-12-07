import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/data/seed_faqs_catalog.dart';

void main() {
  group('SeedFaqsCatalog & Manifest Verification (ECO-01, Priority 5)', () {
    test('catalog contains exactly 36 curated seed FAQs', () {
      final questions = SeedFaqsCatalog.allQuestions;
      expect(questions.length, equals(36));

      final uniqueIds = questions.map((q) => q.id).toSet();
      expect(uniqueIds.length, equals(36), reason: 'All FAQ IDs must be strictly unique');
    });

    test('catalog contains exactly 12 items per domain', () {
      final literacy = SeedFaqsCatalog.getByDomain('adult_literacy');
      final safety = SeedFaqsCatalog.getByDomain('workplace_safety');
      final licensure = SeedFaqsCatalog.getByDomain('florida_licensure');

      expect(literacy.length, equals(12));
      expect(safety.length, equals(12));
      expect(licensure.length, equals(12));
    });

    test('every question has a corresponding authoritative answer with citation', () {
      for (final q in SeedFaqsCatalog.allQuestions) {
        final answers = SeedFaqsCatalog.getAnswersForQuestion(q.id);
        expect(answers, isNotEmpty, reason: 'Question ${q.id} must have an answer');
        expect(answers.first.bodyMarkdown, contains('Source:'),
            reason: 'Answer for ${q.id} must cite an official or research authority');
      }
    });

    test('seed_faqs_manifest.json exists and parses cleanly', () {
      final file = File('data/seed_faqs/seed_faqs_manifest.json');
      expect(file.existsSync(), isTrue, reason: 'Manifest JSON must exist in data/seed_faqs/');

      final content = file.readAsStringSync();
      final json = jsonDecode(content) as Map<String, dynamic>;

      expect(json['totalCount'], equals(36));
      expect(json['domains'], containsAll(['adult_literacy', 'workplace_safety', 'florida_licensure']));
      final faqs = json['faqs'] as List<dynamic>;
      expect(faqs.length, equals(36));
    });

    test(
      'every answer carries its dates and who checked it, matching the manifest',
      () {
        final json =
            jsonDecode(
                  File(
                    'data/seed_faqs/seed_faqs_manifest.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>;
        DateTime day(Object? v) => DateTime.parse('${v}T00:00:00Z');
        for (final raw in json['faqs'] as List<dynamic>) {
          final faq = raw as Map<String, dynamic>;
          final id = faq['id'] as String;
          final expected = faq['freshness'] as Map<String, dynamic>;
          final latest =
              (expected['checks'] as List<dynamic>).last
                  as Map<String, dynamic>;
          final actual = SeedFaqsCatalog.freshness[id];
          expect(
            actual,
            isNotNull,
            reason: '$id needs freshness in the Dart catalog',
          );
          expect(
            actual!.volatilityClass,
            expected['volatility_class'],
            reason: id,
          );
          expect(actual.added, day(expected['added']), reason: id);
          expect(actual.lastChanged, day(expected['last_changed']), reason: id);
          expect(actual.checkBy, day(expected['check_by']), reason: id);
          expect(actual.checkedAt, day(latest['checked_at']), reason: id);
          expect(actual.checkerKind, latest['checker_kind'], reason: id);
          expect(actual.checkerLabel, latest['checker_label'], reason: id);
          expect(
            actual.checkedAgainst,
            ((latest['sources'] as List<dynamic>).first
                as Map<String, dynamic>)['title'],
            reason: id,
          );
          final firstSource =
              (latest['sources'] as List<dynamic>).first as Map<String, dynamic>;
          expect(actual.checkedAgainstUrl, firstSource['url'], reason: id);
          expect(
            actual.comparisonRecorded,
            !(latest['method'] as String).startsWith('Marked as verified'),
            reason: id,
          );
        }
        expect(SeedFaqsCatalog.freshness.length, 36);
      },
    );

    test(
      'questions and answers carry the date they were added, not a placeholder',
      () {
        for (final q in SeedFaqsCatalog.allQuestions) {
          final f = SeedFaqsCatalog.freshness[q.id]!;
          expect(q.createdAt, f.added);
          expect(
            SeedFaqsCatalog.getAnswersForQuestion(q.id).first.updatedAt,
            f.lastChanged,
          );
        }
      },
    );

    test('question and answer text matches the manifest word for word', () {
      final json =
          jsonDecode(
                File('data/seed_faqs/seed_faqs_manifest.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final questions = {for (final q in SeedFaqsCatalog.allQuestions) q.id: q};
      for (final raw in json['faqs'] as List<dynamic>) {
        final faq = raw as Map<String, dynamic>;
        final id = faq['id'] as String;
        expect(questions[id]!.title, faq['title'], reason: id);
        expect(questions[id]!.bodyMarkdown, faq['body_markdown'], reason: id);
        expect(
          SeedFaqsCatalog.getAnswersForQuestion(id).first.bodyMarkdown,
          '${faq['answer_markdown']}\n\nSource: ${faq['source_citation']}',
          reason: id,
        );
      }
    });
  });
}
