import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:learning_pwa/models/learning_support/bridge_lesson.dart';

/// A hint for one lesson practice question (Phase 6, help when stuck).
///
/// Always reviewed Bridge content: a [reminder] (one of the Bridge's `teach`
/// blocks) and, optionally, a [workedExample] (one of its `examples`, with
/// other numbers). Never the question's own answer or explanation.
class PracticeHint {
  const PracticeHint({
    required this.bridgeId,
    required this.bridgeTitle,
    required this.reminder,
    this.workedExample,
  });

  final String bridgeId;
  final String bridgeTitle;
  final String reminder;
  final String? workedExample;
}

/// The importer's last line on a number question; not part of the question.
const String _numericLine = 'Answer with a number.';

/// The prompt as the hint map fingerprints it: whitespace collapsed and the
/// importer's number line removed. `tool/practice_hints.py` does the same.
String normalizeHintPrompt(String prompt) {
  var text = prompt.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
  if (text.endsWith(_numericLine)) {
    text = text.substring(0, text.length - _numericLine.length).trimRight();
  }
  return text;
}

/// SHA-256 of [normalizeHintPrompt], lower-case hex.
String promptFingerprint(String prompt) =>
    sha256.convert(utf8.encode(normalizeHintPrompt(prompt))).toString();

/// One entry of `content/hints/practice_hints.json`: references only.
class PracticeHintEntry {
  const PracticeHintEntry({
    required this.promptSha256,
    required this.bridgeId,
    required this.reminderBlock,
    this.exampleBlock,
  });

  final String promptSha256;
  final String bridgeId;
  final String reminderBlock;
  final String? exampleBlock;

  static final _sha = RegExp(r'^[a-f0-9]{64}$');

  /// Null when the entry is malformed; it is then left out.
  static PracticeHintEntry? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final sha = raw['prompt_sha256'];
    final bridge = raw['bridge_id'];
    final reminder = raw['reminder_block'];
    final example = raw['example_block'];
    if (sha is! String || !_sha.hasMatch(sha)) return null;
    if (bridge is! String || bridge.isEmpty) return null;
    if (reminder is! String || reminder.isEmpty) return null;
    if (example != null && (example is! String || example.isEmpty)) {
      return null;
    }
    return PracticeHintEntry(
      promptSha256: sha,
      bridgeId: bridge,
      reminderBlock: reminder,
      exampleBlock: example as String?,
    );
  }

  /// The hint, or null when the Bridge or a block is missing or of the wrong
  /// kind: a hint that cannot be shown whole is not shown at all.
  PracticeHint? resolve(BridgeLesson? bridge) {
    if (bridge == null || bridge.bridgeId != bridgeId) return null;
    final reminder = bridge.teach
        .where((b) => b.blockId == reminderBlock)
        .firstOrNull;
    if (reminder == null) return null;
    String? example;
    if (exampleBlock != null) {
      final block = bridge.examples
          .where((b) => b.blockId == exampleBlock)
          .firstOrNull;
      if (block == null) return null;
      example = block.text;
    }
    return PracticeHint(
      bridgeId: bridge.bridgeId,
      bridgeTitle: bridge.title,
      reminder: reminder.text,
      workedExample: example,
    );
  }
}
