import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/study_partner_models.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Study partners (`people.study_partners`). Every call goes to a server
/// function that checks both switches, the account and the stated age; this
/// class only carries the answers. Refusals arrive as [PeopleProblem].
class StudyPartnerService {
  StudyPartnerService(SupabaseClient client)
    : _rpc = ((fn, params) async => await client.rpc(fn, params: params));

  /// For tests: answers each call without a server.
  StudyPartnerService.withRpc(this._rpc);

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

  Future<StudyPartnersOverview> load() async => StudyPartnersOverview.fromJson(
    _map(await _call('get_my_study_partners')),
  );

  /// Returns whether someone was suggested at once.
  Future<bool> request({
    required PeopleItem item,
    required String firstName,
  }) async {
    final res = _map(
      await _call('request_study_partner', {
        'p_root_type': item.kind,
        'p_root_id': item.id,
        'p_first_name': firstName,
      }),
    );
    return res['suggested'] == true;
  }

  Future<bool> lookAgain(PeopleItem item) async {
    final res = _map(
      await _call('find_study_partner', {
        'p_root_type': item.kind,
        'p_root_id': item.id,
      }),
    );
    return res['suggested'] == true;
  }

  Future<void> answer(String pairingId, {required bool accept}) => _call(
    'answer_study_partner',
    {'p_pairing': pairingId, 'p_accept': accept},
  );

  Future<void> leave(String pairingId) =>
      _call('leave_study_partner', {'p_pairing': pairingId});

  Future<void> stop(PeopleItem item) => _call('stop_study_partner_request', {
    'p_root_type': item.kind,
    'p_root_id': item.id,
  });

  Future<void> cheer(String pairingId, PartnerCheer cheer) => _call(
    'send_study_partner_cheer',
    {'p_pairing': pairingId, 'p_kind': cheer.wire},
  );

  Future<void> markCheersSeen(List<String> ids) async {
    if (ids.isEmpty) return;
    await _call('mark_study_partner_cheers_seen', {'p_ids': ids});
  }
}
