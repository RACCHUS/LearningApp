import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_target.dart';

import '../../tool/lint_manifest.dart';

/// A plain course has its own target type. Before migration
/// 20261207010000 every ingested course was stored, and labelled in the
/// Library, as a certification.
void main() {
  LearningTarget target(TargetType type, {String? providerName, String? emoji}) =>
      LearningTarget(
        id: 't',
        title: 'T',
        slug: 't',
        targetType: type,
        providerName: providerName,
        emoji: emoji,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

  group('TargetType.course', () {
    test('reads and writes the database value', () {
      expect(TargetType.fromString('course'), TargetType.course);
      expect(TargetType.course.toDbString(), 'course');
    });

    test('is labelled Course, never Certification', () {
      expect(TargetType.course.displayName, 'Course');
      expect(target(TargetType.course).disambiguationTag, 'Course');
      expect(
        target(TargetType.course, providerName: 'OpenStax').disambiguationTag,
        'Course (OpenStax)',
      );
      expect(
        LearningTarget.fromJson({
          'id': 'x',
          'target_type': 'course',
          'title': 'Microsoft Word Fundamentals',
          'slug': 'software-word-fundamentals',
        }).disambiguationTag,
        isNot(contains('Certification')),
      );
    });

    test('has its own icon', () {
      expect(TargetType.course.emoji, '📚');
      expect(target(TargetType.course).displayEmoji, '📚');
      expect(target(TargetType.course, emoji: '📝').displayEmoji, '📝');
      expect(target(TargetType.course, emoji: ' ').displayEmoji, '📚');
    });
  });

  test('every target type round-trips and has a label and an icon', () {
    for (final type in TargetType.values) {
      expect(TargetType.fromString(type.toDbString()), type, reason: type.name);
      expect(type.displayName, isNotEmpty, reason: type.name);
      expect(type.emoji, isNotEmpty, reason: type.name);
    }
    expect(
      TargetType.values.map((t) => t.displayName).toSet().length,
      TargetType.values.length,
      reason: 'two types must never share a label',
    );
  });

  group('the lists of target types agree', () {
    final appTypes = TargetType.values.map((t) => t.toDbString()).toSet();

    test('manifest linter', () {
      expect(manifestTargetTypes.toSet(), appTypes);
    });

    test('manifest schema requires target_type and lists the same types', () {
      final schema = jsonDecode(
        File('content/schema/curriculum_manifest.schema.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final targetSchema =
          (schema['properties'] as Map)['target'] as Map<String, dynamic>;
      expect(targetSchema['required'], contains('target_type'));
      final declared =
          ((targetSchema['properties'] as Map)['target_type'] as Map)['enum'] as List;
      expect(declared.cast<String>().toSet(), appTypes);
    });

    test('newest database check constraint', () {
      final constraint = RegExp(
        r"add constraint learning_targets_target_type_check\s+check\s*\(([^;]+);",
        caseSensitive: false,
      );
      final migrations = Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      String? newest;
      for (final file in migrations) {
        final match = constraint.firstMatch(file.readAsStringSync());
        if (match != null) newest = match.group(1);
      }
      expect(newest, isNotNull);
      final allowed = RegExp(r"'([a-z_]+)'")
          .allMatches(newest!)
          .map((m) => m.group(1)!)
          .toSet();
      expect(allowed, appTypes);
    });

    test('public catalog endpoint categories', () {
      final source =
          File('supabase/functions/mcp-public/tools.ts').readAsStringSync();
      final block = RegExp(r'export const CATEGORIES = \[([^\]]+)\]')
          .firstMatch(source)!
          .group(1)!;
      final categories =
          RegExp(r"'([a-z_]+)'").allMatches(block).map((m) => m.group(1)!).toSet();
      expect(categories, appTypes);
    });
  });
}
