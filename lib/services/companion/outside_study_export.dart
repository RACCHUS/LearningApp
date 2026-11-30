import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/services/assessment/reference_practice_json_download_stub.dart'
    if (dart.library.html) 'package:learning_pwa/services/assessment/reference_practice_json_download_web.dart'
    as download_platform;

/// A learner's own copy of everything they added about studying outside
/// LearningApp (companion plan v1.0 §7.1, §7.3: private, exportable,
/// deletable). Built on the device from rows the learner can already read;
/// nothing new is sent anywhere and nothing is kept by LearningApp.
class OutsideStudyExport {
  static const format = 'learningapp-outside-study/1';

  static String filenameAt(DateTime at) {
    final t = at.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'learningapp-outside-study-${t.year}${two(t.month)}${two(t.day)}.json';
  }

  /// The document as plain data. [goalTitles] names the goals the learner's
  /// resources belong to, where known.
  static Map<String, dynamic> document(
    List<LearnerResource> resources, {
    required DateTime at,
    Map<String, String> goalTitles = const {},
  }) => {
    'format': format,
    'exported_at': at.toUtc().toIso8601String(),
    'note':
        'Your own notes about what you study outside LearningApp. "Studied" marks are '
        'self-reported and never count toward readiness.',
    'resources': [
      for (final r in resources)
        {
          'name': r.title,
          'kind': r.kind.wire,
          'link': r.url,
          'cost': r.access?.wire,
          'from_catalog': r.catalogId,
          'goal_id': r.targetId,
          'goal': goalTitles[r.targetId],
          'covers': [
            for (final key in r.objectives.keys.toList()..sort())
              {'objective': key, 'studied_at': r.objectives[key]?.toUtc().toIso8601String()},
          ],
          'outline': [
            for (final (i, s) in r.sections.indexed)
              {
                'position': i + 1,
                'part': s.title,
                'objectives': s.objectiveKeys.toList()..sort(),
                'proposed_by': s.source.wire,
                'minutes': s.minutes,
                'starts_at_seconds': s.startSeconds,
                'studied_at': s.studiedAt?.toUtc().toIso8601String(),
              },
          ],
        },
    ],
  };

  static String json(
    List<LearnerResource> resources, {
    required DateTime at,
    Map<String, String> goalTitles = const {},
  }) => const JsonEncoder.withIndent('  ').convert(document(resources, at: at, goalTitles: goalTitles));
}

/// Hands a JSON file to the browser to save. Returns false where the
/// platform cannot download a file (anything but a browser).
typedef JsonFileDownloader = bool Function({required String filename, required String json});

final outsideStudyDownloaderProvider = Provider<JsonFileDownloader>((ref) {
  return ({required String filename, required String json}) {
    if (!download_platform.isSupported) return false;
    download_platform.requestDownload(filename: filename, json: json);
    return true;
  };
});
