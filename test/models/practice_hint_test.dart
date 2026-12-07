import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_support/bridge_lesson.dart';
import 'package:learning_pwa/models/learning_support/practice_hint.dart';
import 'package:learning_pwa/services/learning_support/bridge_library.dart';
import 'package:learning_pwa/services/learning_support/practice_hint_library.dart';

/// Phase 6 hints: the bundled map resolves against real Bridges, the
/// fingerprint agrees with tool/practice_hints.py, and anything broken is
/// left out instead of shown half.
void main() {
  BridgeLibrary bridges() {
    final out = <BridgeLesson>[];
    for (final path in BridgeLibrary.assetPaths) {
      final result =
          BridgeLesson.decode(jsonDecode(File(path).readAsStringSync()));
      expect(result.isOk, isTrue, reason: path);
      out.add(result.bridge!);
    }
    return BridgeLibrary(out);
  }

  Map<String, dynamic> bundled() =>
      jsonDecode(File(PracticeHintLibrary.assetPath).readAsStringSync())
          as Map<String, dynamic>;

  group('fingerprint', () {
    // Shared with tool/tests/test_practice_hints.py.
    const vector =
        '6ccc181a4081a06fd392d5033baeec49466138e44759e2535e5b79f66aee2faa';

    test('matches the Python tool', () {
      expect(
        promptFingerprint('A shirt costs \$20.\n\n  Answer with a number.'),
        vector,
      );
    });

    test('ignores whitespace and the number line, not the words', () {
      expect(promptFingerprint('  A shirt\ncosts \$20.  '), vector);
      expect(promptFingerprint('A shirt costs \$21.'), isNot(vector));
    });
  });

  group('bundled map', () {
    test('every entry resolves to a whole hint', () {
      final doc = bundled();
      final library = PracticeHintLibrary.fromJson(doc, bridges());
      expect(library.length, (doc['entries'] as List).length);
      expect(library.length, greaterThan(0));
    });

    test('a hint is reviewed Bridge text, never an answer', () {
      final library = PracticeHintLibrary.fromJson(bundled(), bridges());
      final hint = library.forPrompt(
        r'A bicycle costs $\text{\textdollar}260$ and the sales tax rate is '
        '8.5%. How much is the sales tax, in dollars?\n\nAnswer with a number.',
      );
      expect(hint, isNotNull);
      expect(hint!.bridgeTitle, 'Finding a percent of a number');
      expect(hint.reminder, startsWith('Percent means per hundred.'));
      expect(hint.workedExample, contains('7% sales tax on \$300'));
      expect('${hint.reminder} ${hint.workedExample}', isNot(contains('22.1')));
    });

    test('a question without an entry gets no hint', () {
      final library = PracticeHintLibrary.fromJson(bundled(), bridges());
      expect(library.forPrompt('Factor x^2 + 9x + 14.'), isNull);
    });
  });

  group('broken entries are left out', () {
    Map<String, dynamic> one(Map<String, Object?> changes) {
      final doc = bundled();
      final entry = Map<String, dynamic>.from(
        (doc['entries'] as List).first as Map,
      )..addAll(changes);
      return {...doc, 'entries': [entry]};
    }

    test('unknown bridge', () {
      expect(
        PracticeHintLibrary.fromJson(one({'bridge_id': 'nope'}), bridges())
            .length,
        0,
      );
    });

    test('a reminder that is not a teach block', () {
      final doc = one({});
      final entry = (doc['entries'] as List).first as Map;
      final swapped = one({'reminder_block': entry['example_block']});
      expect(PracticeHintLibrary.fromJson(swapped, bridges()).length, 0);
    });

    test('a missing example block', () {
      expect(
        PracticeHintLibrary.fromJson(
          one({'example_block': 'pof-example-99'}),
          bridges(),
        ).length,
        0,
      );
    });

    test('a malformed fingerprint or version', () {
      expect(
        PracticeHintLibrary.fromJson(one({'prompt_sha256': 'x'}), bridges())
            .length,
        0,
      );
      expect(
        PracticeHintLibrary.fromJson(
          {...bundled(), 'hints_version': 2},
          bridges(),
        ).length,
        0,
      );
    });
  });
}
