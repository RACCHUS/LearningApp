import 'package:learning_pwa/models/people/child_profile_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Children's profiles (`people.child_profiles`, plan CP-1). Every call goes to
/// a server function that checks the switch, the legal-review latch and that
/// the caller is the profile's parent; this class only carries the answers.
/// Refusals arrive as [PeopleProblem] with the server's short message.
class ChildProfileService {
  ChildProfileService(SupabaseClient client)
      : _rpc = ((fn, params) async => await client.rpc(fn, params: params));

  /// For tests: answers each call without a server.
  ChildProfileService.withRpc(this._rpc);

  final PeopleRpc _rpc;

  Future<Object?> _call(String fn, [Map<String, dynamic>? params]) async {
    try {
      return await _rpc(fn, params);
    } on PostgrestException catch (e) {
      throw PeopleProblem(e.message);
    }
  }

  static Map<String, dynamic> _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

  Future<ChildProfilesOverview> loadMine() async =>
      ChildProfilesOverview.fromJson(_map(await _call('get_my_child_profiles')));

  Future<ChildProfileCode> create({
    required String displayName,
    required int birthYear,
    required int birthMonth,
    required bool consent,
    required String noticeVersion,
  }) async {
    final res = _map(await _call('create_child_profile', {
      'p_display_name': displayName,
      'p_birth_year': birthYear,
      'p_birth_month': birthMonth,
      'p_consent': consent,
      'p_notice_version': noticeVersion,
    }));
    return ChildProfileCode(
        profileId: res['profile_id'] as String, code: res['code'] as String);
  }

  Future<ChildProfileCode> renewCode(String profileId) async {
    final res = _map(
        await _call('renew_child_profile_code', {'p_profile': profileId}));
    return ChildProfileCode(
        profileId: res['profile_id'] as String, code: res['code'] as String);
  }

  /// Called by the fresh guest sign-in on the family device.
  Future<String> claim(String code) async {
    final res = _map(await _call('claim_child_profile', {'p_code': code}));
    return res['display_name']?.toString() ?? '';
  }

  Future<MyChildStatus> myStatus() async =>
      MyChildStatus.fromJson(_map(await _call('get_my_child_profile')));

  Future<ChildProfileSummary> loadSummary(String profileId) async =>
      ChildProfileSummary.fromJson(_map(await _call(
          'get_child_profile_summary', {'p_profile': profileId})));

  Future<List<ConceptQuestion>> loadConceptQuestions(
      String profileId, String conceptId) async {
    final res = await _call('get_child_profile_concept_questions', {
      'p_profile': profileId,
      'p_concept': conceptId,
    });
    return [
      for (final q in (res is List ? res : const []))
        if (q is Map) ConceptQuestion.fromJson(Map<String, dynamic>.from(q)),
    ];
  }

  Future<void> rename(String profileId, String displayName) async {
    await _call('rename_child_profile',
        {'p_profile': profileId, 'p_display_name': displayName});
  }

  /// Returns the child's account id, when the profile had been started.
  Future<String?> delete(String profileId) async {
    final res = _map(await _call('delete_child_profile',
        {'p_profile': profileId, 'p_confirmation': 'DELETE'}));
    return res['child_id']?.toString();
  }
}
