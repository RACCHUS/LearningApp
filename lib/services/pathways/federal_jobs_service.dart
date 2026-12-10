import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/pathways/federal_jobs.dart';

/// Calls the `usajobs-search` Edge Function. Never throws: anything but a
/// listing becomes a link-only answer, so the page always offers USAJOBS.
class FederalJobsService {
  FederalJobsService({SupabaseClient? client}) : _injected = client;

  final SupabaseClient? _injected;
  SupabaseClient get _client => _injected ?? Supabase.instance.client;

  Future<FederalJobsAnswer> search(String keyword) async {
    try {
      final response = await _client.functions.invoke('usajobs-search', body: {'keyword': keyword});
      return FederalJobsAnswer.fromJson(response.data, keyword);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map && details['code'] is String ? details['code'] as String : 'status_${e.status}';
      return FederalJobsAnswer.linkOnly(keyword, code);
    } catch (_) {
      return FederalJobsAnswer.linkOnly(keyword, 'unreachable');
    }
  }
}
