import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:learning_pwa/models/learning_support/practice_hint.dart';
import 'package:learning_pwa/services/learning_support/bridge_library.dart';

/// Hints for lesson practice questions, by prompt fingerprint (Phase 6).
///
/// Bundled and offline: `content/hints/practice_hints.json` points each
/// question at blocks of the bundled Bridge library. Anything that does not
/// resolve is left out, so a question either gets a whole, reviewed hint or
/// none.
class PracticeHintLibrary {
  PracticeHintLibrary(Map<String, PracticeHint> byFingerprint)
    : _byFingerprint = Map.unmodifiable(byFingerprint);

  static final empty = PracticeHintLibrary(const {});

  static const assetPath = 'content/hints/practice_hints.json';

  final Map<String, PracticeHint> _byFingerprint;

  int get length => _byFingerprint.length;

  /// The hint for a question with this [prompt], or null.
  PracticeHint? forPrompt(String prompt) =>
      _byFingerprint[promptFingerprint(prompt)];

  /// Builds the library from the decoded map and the Bridge library.
  static PracticeHintLibrary fromJson(Object? json, BridgeLibrary bridges) {
    if (json is! Map || json['hints_version'] != 1) return empty;
    final entries = json['entries'];
    if (entries is! List) return empty;
    final out = <String, PracticeHint>{};
    for (final raw in entries) {
      final entry = PracticeHintEntry.tryParse(raw);
      final hint = entry?.resolve(bridges[entry.bridgeId]);
      if (entry == null || hint == null) continue;
      out[entry.promptSha256] = hint;
    }
    return PracticeHintLibrary(out);
  }

  static Future<PracticeHintLibrary> load(
    AssetBundle bundle,
    BridgeLibrary bridges,
  ) async {
    try {
      return fromJson(jsonDecode(await bundle.loadString(assetPath)), bridges);
    } catch (e) {
      debugPrint('Practice hints unavailable: ${e.runtimeType}');
      return empty;
    }
  }
}
