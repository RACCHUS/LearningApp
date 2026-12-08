import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/providers/target_readiness_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

/// `learning.resume_from_app` (NS-4). Default OFF and fails closed. It only
/// adds to the résumé builder, so it is never shown where the builder isn't
/// (children's profiles included). Like the builder it has no server gate:
/// the job words ship with the app, the job ad is compared in memory, and
/// the study lines come from reads the app already makes.
final resumeFromAppEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(resumeBuilderEnabledProvider)) return false;
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningResumeFromApp,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

const onetJobWordsAsset = 'assets/onet/onet_31_0_job_words.json';

/// Reads the job words file; replaced in tests.
final onetJobWordsLoaderProvider = Provider<Future<String> Function()>(
  (ref) =>
      () => rootBundle.loadString(onetJobWordsAsset),
);

/// The O*NET 31.0 job words, read once from the app's own files.
final onetJobWordsProvider = FutureProvider<OnetJobWords>((ref) async {
  final text = await ref.watch(onetJobWordsLoaderProvider)();
  return OnetJobWords.fromJson(jsonDecode(text) as Map<String, dynamic>);
});

/// One line per goal the learner has practised topics for, current or
/// archived, with the counts the goal page's readiness uses.
final resumeStudyLinesProvider = FutureProvider<List<ResumeStudyLine>>((
  ref,
) async {
  if (!ref.watch(resumeFromAppEnabledProvider)) return const [];
  final state = ref.watch(learningContextsProvider);
  final goals = [
    for (final c in [...state.contexts, ...state.archivedContexts])
      if (c.rootType == ContextRootType.target && c.targetVersionId != null) c,
  ];
  final pending = [
    for (final c in goals)
      (c, ref.watch(targetReadinessProvider(c.targetVersionId!).future)),
  ];
  final rows = <({String key, String title, int practiced, int total})>[];
  for (final (c, future) in pending) {
    try {
      final r = await future;
      rows.add((
        key: c.targetVersionId!,
        title: c.label,
        practiced: r.assessedConceptsCount,
        total: r.totalCoreConcepts,
      ));
    } catch (_) {
      // A goal whose readiness can't be read gets no line.
    }
  }
  return ResumeStudyLine.from(rows);
});
