import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/pathways/pathway_directory.dart';
import '../services/governance/site_feature_service.dart';
import 'child_profile_provider.dart';
import 'site_feature_provider.dart';

/// `content.pathway_directory` (next steps plan NS-6, NS-7). Default OFF and
/// fails closed. Never on a child's profile (plan §1 rule 9).
final pathwayDirectoryEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.contentPathwayDirectory,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      ) &&
      !ref.watch(isChildProfileProvider);
});

/// Reads `get_pathway_directory` (empty while the switch is off).
class PathwayDirectoryService {
  PathwayDirectoryService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  Future<List<PathwaySection>> load(String topic) async {
    final json = await (_client ?? Supabase.instance.client)
        .rpc('get_pathway_directory', params: {'p_topic': topic});
    return PathwaySection.listFromJson(json);
  }
}

final pathwayDirectoryServiceProvider = Provider<PathwayDirectoryService>((ref) => PathwayDirectoryService());

/// The published sections of one topic ('paying', 'training', 'licences').
/// Throws when the read fails, so the screen can say so.
final pathwaySectionsProvider = FutureProvider.autoDispose.family<List<PathwaySection>, String>((ref, topic) async {
  if (!ref.watch(pathwayDirectoryEnabledProvider)) return const [];
  return ref.watch(pathwayDirectoryServiceProvider).load(topic);
});
