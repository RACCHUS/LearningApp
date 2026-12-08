import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/pathways/scorecard_program.dart';
import '../services/governance/site_feature_service.dart';
import '../services/pathways/scorecard_service.dart';
import 'child_profile_provider.dart';
import 'site_feature_provider.dart';

/// `content.schools_and_programs` (next steps plan NS-5). Default OFF and
/// fails closed. Never on a child's profile (plan §1 rule 9).
final schoolsProgramsEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.contentSchoolsAndPrograms,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      ) &&
      !ref.watch(isChildProfileProvider);
});

final scorecardServiceProvider = Provider<ScorecardService>((ref) => ScorecardService());

/// What to list: the programs for an occupation, or a search.
class ScorecardQuery {
  const ScorecardQuery({this.occupationCode, this.text, this.state, this.credential});

  final String? occupationCode;
  final String? text;
  final String? state;
  final int? credential;

  /// A search needs 2 letters or a state (the server refuses less).
  bool get ready =>
      occupationCode != null || (text?.trim().length ?? 0) >= 2 || state != null;

  @override
  bool operator ==(Object other) =>
      other is ScorecardQuery &&
      other.occupationCode == occupationCode &&
      other.text == text &&
      other.state == state &&
      other.credential == credential;

  @override
  int get hashCode => Object.hash(occupationCode, text, state, credential);
}

/// Pages of programs for one query; [more] adds the next page.
class ScorecardPagesNotifier extends AutoDisposeFamilyAsyncNotifier<ScorecardPage, ScorecardQuery> {
  bool _loadingMore = false;

  Future<ScorecardPage> _page(int offset) {
    final q = arg;
    final service = ref.read(scorecardServiceProvider);
    final text = q.text?.trim();
    return q.occupationCode != null
        ? service.forOccupation(q.occupationCode!, state: q.state, credential: q.credential, offset: offset)
        : service.search(
            query: text == null || text.isEmpty ? null : text,
            state: q.state,
            credential: q.credential,
            offset: offset);
  }

  @override
  Future<ScorecardPage> build(ScorecardQuery arg) async {
    if (!ref.watch(schoolsProgramsEnabledProvider) || !arg.ready) return ScorecardPage.empty;
    return _page(0);
  }

  bool get hasMore {
    final page = state.valueOrNull;
    return page != null && page.programs.length < page.total;
  }

  Future<void> more() async {
    final current = state.valueOrNull;
    if (current == null || _loadingMore || !hasMore) return;
    _loadingMore = true;
    try {
      final next = await _page(current.programs.length);
      state = AsyncData(current.plus(next));
    } catch (_) {
      // Keep what is shown; the button stays for another try.
    } finally {
      _loadingMore = false;
    }
  }
}

final scorecardPagesProvider = AsyncNotifierProvider.autoDispose
    .family<ScorecardPagesNotifier, ScorecardPage, ScorecardQuery>(ScorecardPagesNotifier.new);
