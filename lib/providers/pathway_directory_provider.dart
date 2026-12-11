import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/pathways/pathway_directory.dart';
import '../models/pathways/pathway_texts.dart';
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

/// `content.state_directory`: the state picker and every state's own offices.
/// Default OFF; the server ignores the state while it is off.
final stateDirectoryEnabledProvider = Provider<bool>((ref) {
  return ref.watch(pathwayDirectoryEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.contentStateDirectory,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

/// The learner's state for the directory (a two-letter code), kept on this
/// device only (SharedPreferences); null until they pick one.
class PathwayStateNotifier extends AsyncNotifier<String?> {
  static const prefsKey = 'pathwayDirectoryState';

  @override
  Future<String?> build() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(prefsKey);
    return PathwayTexts.directoryStates.contains(code) ? code : null;
  }

  Future<void> pick(String? code) async {
    final prefs = await SharedPreferences.getInstance();
    if (code == null || !PathwayTexts.directoryStates.contains(code)) {
      await prefs.remove(prefsKey);
      state = const AsyncData(null);
    } else {
      await prefs.setString(prefsKey, code);
      state = AsyncData(code);
    }
  }
}

final pathwayStateProvider = AsyncNotifierProvider<PathwayStateNotifier, String?>(PathwayStateNotifier.new);

/// Reads `get_pathway_directory` (empty while the switch is off).
class PathwayDirectoryService {
  PathwayDirectoryService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  Future<List<PathwaySection>> load(String topic, {String? region}) async {
    final json = await (_client ?? Supabase.instance.client).rpc(
      'get_pathway_directory',
      params: {'p_topic': topic, if (region != null) 'p_region': region},
    );
    return PathwaySection.listFromJson(json);
  }
}

final pathwayDirectoryServiceProvider = Provider<PathwayDirectoryService>((ref) => PathwayDirectoryService());

/// The all-states FAFSA date lists; hidden once a state is picked, because
/// that state's own aid section carries its date.
bool isAllStatesDeadlineList(PathwaySection s) => s.key.startsWith('state-aid-deadlines-');

/// The published sections of one topic ('paying', 'training', 'licences').
/// Throws when the read fails, so the screen can say so.
final pathwaySectionsProvider = FutureProvider.autoDispose.family<List<PathwaySection>, String>((ref, topic) async {
  if (!ref.watch(pathwayDirectoryEnabledProvider)) return const [];
  final region = ref.watch(stateDirectoryEnabledProvider) ? await ref.watch(pathwayStateProvider.future) : null;
  final sections = await ref.watch(pathwayDirectoryServiceProvider).load(topic, region: region);
  return region == null
      ? sections
      : [
          for (final s in sections)
            if (!isAllStatesDeadlineList(s)) s,
        ];
});
