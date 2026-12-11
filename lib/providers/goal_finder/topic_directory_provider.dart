import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/goal_finder/topic_directory.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';

/// Reads one directory file; replaced in tests.
final topicDirectoryLoaderProvider = Provider<Future<String> Function(String)>(
  (ref) => rootBundle.loadString,
);

/// FIO-10: the topic directory (`data/directory/`), read when a search or a
/// topic page first needs it and kept for the rest of the visit.
final topicDirectoryProvider = FutureProvider<TopicDirectory>((ref) async {
  final load = ref.watch(topicDirectoryLoaderProvider);
  final files = [
    for (final path in topicDirectoryFiles)
      jsonDecode(await load(path)) as Map<String, dynamic>,
  ];
  return TopicDirectory.fromFiles(files);
});

/// The goal a directory entry names as ours, from the public catalog; null
/// when the catalog doesn't have it (a goal not published yet).
final goalBySlugProvider = FutureProvider.family<LearningTarget?, String>((
  ref,
  slug,
) async {
  final all = await ref.watch(
    targetsListProvider((type: null, types: null, search: null)).future,
  );
  for (final t in all) {
    if (t.slug == slug) return t;
  }
  return null;
});
