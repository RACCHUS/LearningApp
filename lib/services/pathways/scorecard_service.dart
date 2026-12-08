import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/pathways/scorecard_program.dart';

/// Reads College Scorecard programs (migration 20261213310000). Both reads
/// return an empty page while `content.schools_and_programs` is off.
class ScorecardService {
  ScorecardService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  static const pageSize = 25;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  Future<ScorecardPage> forOccupation(String occupationCode,
      {String? state, int? credential, int offset = 0}) async {
    final json = await _db.rpc('get_programs_for_occupation', params: {
      'p_occupation_code': occupationCode,
      'p_state': state,
      'p_credential': credential,
      'p_limit': pageSize,
      'p_offset': offset,
    });
    return ScorecardPage.fromJson(json);
  }

  Future<ScorecardPage> search({String? query, String? state, int? credential, int offset = 0}) async {
    final json = await _db.rpc('search_programs', params: {
      'p_query': query,
      'p_state': state,
      'p_credential': credential,
      'p_limit': pageSize,
      'p_offset': offset,
    });
    return ScorecardPage.fromJson(json);
  }
}
