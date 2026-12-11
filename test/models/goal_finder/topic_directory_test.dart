import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/topic_directory.dart';

/// The topic directory (figure-it-out plan §7, FIO-10), read from the
/// shipped files in `data/directory/`.
void main() {
  final shipped = TopicDirectory.fromFiles([
    for (final path in topicDirectoryFiles)
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
  ]);

  test('the app reads every directory file, and each ships with it', () {
    final onDisk = [
      for (final f in Directory('data/directory').listSync())
        if (f.path.endsWith('.json')) f.path.replaceAll('\\', '/'),
    ]..sort();
    expect([...topicDirectoryFiles]..sort(), onDisk);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final path in topicDirectoryFiles) {
      expect(
        RegExp(
          '^ +- ${RegExp.escape(path)}\\s*\$',
          multiLine: true,
        ).hasMatch(pubspec),
        isTrue,
        reason: path,
      );
    }
  });

  test('every kind the validator allows has a plain label', () {
    final tool = File('tool/verify_topic_directory.py').readAsStringSync();
    final block = RegExp(
      r'KINDS = \{(.*?)\n\}',
      dotAll: true,
    ).firstMatch(tool)!.group(1)!;
    final kinds = RegExp(
      r'"([a-z_]+)"',
    ).allMatches(block).map((m) => m.group(1)!).toSet();
    expect(topicKindLabels.keys.toSet(), kinds);
  });

  test('every entry has its links, sources and dates', () {
    expect(shipped.entries, isNotEmpty);
    for (final e in shipped.entries) {
      expect(e.name, isNotEmpty);
      expect(e.spoken, isNotEmpty);
      expect(e.picture, isNotEmpty);
      expect(topicKindLabels, contains(e.kind), reason: e.id);
      expect(e.checkBy.isAfter(e.checkedOn), isTrue, reason: e.id);
      for (final w in e.freeWays) {
        expect(w.url.scheme, 'https', reason: e.id);
        expect(w.source.publisher, isNotEmpty);
      }
    }
  });

  group('search', () {
    TopicDirectory small() => TopicDirectory.fromFiles([
      {
        'sources': [
          {'id': 'gov', 'publisher': 'Agency', 'reuse': 'public_domain'},
        ],
      },
      {
        'groups': {
          'permit': {
            'name': 'Permit test',
            'spoken': 'Permit',
            'picture': '🚗',
          },
        },
        'entries': [
          _entry(
            'citizenship',
            'U.S. citizenship test',
            also: ['Naturalization test'],
          ),
          _entry('permit-fl', 'Florida permit test', group: 'permit'),
          _entry('permit-ga', 'Georgia permit test', group: 'permit'),
          _entry('algebra', 'Algebra 1', leadsTo: ['citizenship', 'gone']),
          _entry('hunting', 'Hunter education', ways: false),
        ],
      },
    ]);

    test('by name, by other name, forgiving a typo', () {
      final d = small();
      expect(d.search('citizenship').single.entry!.id, 'citizenship');
      final other = d.search('naturalisation').single;
      expect(other.entry!.id, 'citizenship');
      expect(other.alsoCalled, 'Naturalization test');
      expect(d.search('alegbra'), isEmpty, reason: 'two letters swapped');
      expect(d.search('algebr').single.entry!.id, 'algebra');
      expect(d.search(' '), isEmpty);
    });

    test('a group shares one row; one state alone is shown as itself', () {
      final d = small();
      final rows = d.search('permit test');
      expect(rows.single.group!.id, 'permit');
      expect(rows.single.entries.map((e) => e.id), ['permit-fl', 'permit-ga']);
      expect(d.search('florida permit').single.entry!.id, 'permit-fl');
    });

    test('what comes next skips missing ids; gaps have nothing at all', () {
      final d = small();
      expect(d.next(d.byId['algebra']!).map((e) => e.id), ['citizenship']);
      expect(d.gaps.map((e) => e.id), ['hunting']);
      expect(d.byId['hunting']!.kindLabel, 'Life test');
    });
  });

  test('the shipped directory: one row for every state\'s permit test', () {
    final rows = shipped.search('permit test');
    expect(rows.first.group?.id, 'drivers-permit');
    expect(rows.first.entries, hasLength(51));
  });

  test('the shipped directory: school exams and subjects by their names', () {
    expect(shipped.search('GED').first.entry?.id, 'ged');
    expect(shipped.search('high school equivalency').first.entry?.id, 'ged');
    expect(
      shipped.search('clep college algebra').first.entry?.goalSlug,
      'clep-college-algebra',
    );
    expect(
      shipped.search('Advanced Placement Biology').first.entry?.id,
      'ap-biology',
    );
    final psychology = shipped.entries.firstWhere((e) => e.id == 'psychology');
    expect(
      shipped.next(psychology).map((e) => e.id),
      contains('clep-introductory-psychology'),
    );
    expect(shipped.gaps.map((e) => e.id), contains('toefl'));
  });

  test('the shipped directory: skills, hobbies and sports (wave 3)', () {
    expect(shipped.search('budget').first.entry?.id, 'budgeting');
    expect(shipped.search('ping pong').first.entry?.id, 'table-tennis');
    expect(shipped.search('pickleball').first.entry?.kindLabel, 'Sport');
    expect(shipped.search('guitar').first.entry?.kindLabel, 'Art and music');
    final spanish = shipped.search('Spanish').first.entry!;
    expect(spanish.kindLabel, 'Language');
    expect(spanish.freeWays, isNotEmpty);
    expect(
      shipped.search('Microsoft Excel').first.entry?.goalSlug,
      'software-excel-fundamentals',
    );
    final finance = shipped.entries.firstWhere(
      (e) => e.id == 'personal-finance',
    );
    expect(shipped.next(finance).map((e) => e.id), contains('budgeting'));
    expect(shipped.gaps.map((e) => e.id), contains('american-sign-language'));
  });
}

Map<String, dynamic> _entry(
  String id,
  String name, {
  List<String> also = const [],
  String? group,
  List<String> leadsTo = const [],
  bool ways = true,
}) => {
  'id': id,
  'name': name,
  'also_called': also,
  'spoken': name,
  'picture': '•',
  'kind': 'life_test',
  'region': 'US',
  if (group != null) 'group': group,
  'credential': null,
  'free_ways': [
    if (ways)
      {
        'title': 'Study',
        'url': 'https://www.example.gov/$id',
        'source': 'gov',
        'signup': false,
      },
  ],
  'leads_to': leadsTo,
  'checked': {'on': '2026-12-11', 'by': 'ai', 'check_by': '2027-06-11'},
};
