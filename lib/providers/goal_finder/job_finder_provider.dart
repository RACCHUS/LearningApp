import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';

/// FIO-1: other names, interest scores and Job Zones for O*NET 31.0 jobs
/// (`tool/onet_job_finder.py`). About 1.3 MB, so it is read only when a job
/// search first opens, and kept for the rest of the visit.
const onetJobFinderAsset = 'assets/onet/onet_31_0_job_finder.json';

/// Reads the job finder file; replaced in tests.
final jobFinderLoaderProvider = Provider<Future<String> Function()>(
  (ref) =>
      () => rootBundle.loadString(onetJobFinderAsset),
);

final jobFinderProvider = FutureProvider<JobFinderData>((ref) async {
  final text = await ref.watch(jobFinderLoaderProvider)();
  return JobFinderData.fromJson(jsonDecode(text) as Map<String, dynamic>);
});
