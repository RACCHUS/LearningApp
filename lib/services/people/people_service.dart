import 'package:learning_pwa/models/people/people_group_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/people_reply_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A refusal the person can act on, from the server's short machine message.
class PeopleProblem implements Exception {
  const PeopleProblem(this.code);

  /// For example `needs_parent`, `ask_parent`, `invalid_invite`,
  /// `age_fixed_in_group`, `not_shared`, `feature_disabled`.
  final String code;

  @override
  String toString() => 'PeopleProblem($code)';
}

/// Manager mode (`people.manager_mode`). Every call goes to a server function
/// that checks the switch, the account and who may see whom; this class only
/// carries the answers.
typedef PeopleRpc = Future<Object?> Function(
    String fn, Map<String, dynamic>? params);

class PeopleService {
  PeopleService(SupabaseClient client)
      : _rpc = ((fn, params) async => await client.rpc(fn, params: params));

  /// For tests: answers each call without a server.
  PeopleService.withRpc(this._rpc);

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

  Future<PeopleOverview> loadOverview() async =>
      PeopleOverview.fromJson(_map(await _call('get_my_people')));

  /// Returns the band the server worked out: adult, teen or too young.
  Future<AgeBand> stateBirthMonth({required int year, required int month}) async {
    final res = _map(await _call('state_my_birth_month', {
      'p_year': year,
      'p_month': month,
    }));
    return AgeBand.parse(res['status']);
  }

  Future<String> createGroup({
    required String name,
    required GroupStyle style,
    required String displayName,
  }) async {
    final res = _map(await _call('create_manager_group', {
      'p_name': name,
      'p_style': style.wire,
      'p_display_name': displayName,
    }));
    return res['group_id'] as String;
  }

  /// The one-time code; only its hash is kept on the server.
  Future<String> createInvite({
    required String groupId,
    required bool offersManages,
    required bool offersLearns,
    bool fromGuardian = false,
  }) async {
    final res = _map(await _call('create_manager_invite', {
      'p_group': groupId,
      'p_offers_manages': offersManages,
      'p_offers_learns': offersLearns,
      'p_from_guardian': fromGuardian,
    }));
    return res['code'] as String;
  }

  Future<void> revokeInvite(String inviteId) =>
      _call('revoke_manager_invite', {'p_invite': inviteId});

  Future<InvitePreview> previewInvite(String code) async =>
      InvitePreview.fromJson(
          _map(await _call('preview_manager_invite', {'p_code': code})));

  /// [courses] is used only when [everything] is false and [share] is true.
  Future<String> acceptInvite({
    required String code,
    required String displayName,
    required bool share,
    bool everything = true,
    List<PeopleItem> courses = const [],
    bool confirmGuardian = false,
  }) async {
    final res = _map(await _call('accept_manager_invite', {
      'p_code': code,
      'p_display_name': displayName,
      'p_share_scope': !share ? 'none' : (everything ? 'all' : 'courses'),
      'p_courses': share && !everything
          ? courses.map((c) => c.toShareJson()).toList()
          : null,
      'p_confirm_guardian': confirmGuardian,
    }));
    return res['group_id'] as String;
  }

  /// Start, change or stop (`share: false`) sharing with one group.
  Future<void> setShare({
    required String groupId,
    required bool share,
    bool everything = true,
    List<PeopleItem> courses = const [],
  }) =>
      _call('set_my_manager_share', {
        'p_group': groupId,
        'p_scope': !share ? 'none' : (everything ? 'all' : 'courses'),
        'p_courses': share && !everything
            ? courses.map((c) => c.toShareJson()).toList()
            : null,
      });

  Future<void> leaveGroup(String groupId) =>
      _call('leave_manager_group', {'p_group': groupId});

  Future<void> removeMember(String groupId, String memberId) =>
      _call('remove_manager_group_member', {
        'p_group': groupId,
        'p_member': memberId,
      });

  Future<void> approveForTeen({
    required String groupId,
    required String minorId,
    required String memberId,
    required bool approve,
  }) =>
      _call('approve_manager_member_for_minor', {
        'p_group': groupId,
        'p_minor': minorId,
        'p_member': memberId,
        'p_approve': approve,
      });

  Future<LearnerSummary> loadSummary(String groupId, String learnerId) async =>
      LearnerSummary.fromJson(_map(await _call('get_manager_learner_summary', {
        'p_group': groupId,
        'p_learner': learnerId,
      })));

  Future<List<ConceptQuestion>> loadConceptQuestions(
    String groupId,
    String learnerId,
    String conceptId,
  ) async {
    final res = await _call('get_manager_concept_questions', {
      'p_group': groupId,
      'p_learner': learnerId,
      'p_concept': conceptId,
    });
    return res is List
        ? res
            .whereType<Map>()
            .map((m) => ConceptQuestion.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const [];
  }

  Future<void> createAssignment({
    required String groupId,
    required String learnerId,
    required PeopleItem item,
    String? note,
    DateTime? dueOn,
  }) =>
      _call('create_manager_assignment', {
        'p_group': groupId,
        'p_learner': learnerId,
        'p_item_kind': item.kind,
        'p_item_id': item.id,
        'p_note': note,
        'p_due_on': dueOn == null
            ? null
            : '${dueOn.year.toString().padLeft(4, '0')}-'
                '${dueOn.month.toString().padLeft(2, '0')}-'
                '${dueOn.day.toString().padLeft(2, '0')}',
      });

  Future<void> withdrawAssignment(String assignmentId) =>
      _call('withdraw_manager_assignment', {'p_assignment': assignmentId});

  Future<void> markAssignmentDone(String assignmentId, {required bool done}) =>
      _call('mark_my_assignment_done', {
        'p_assignment': assignmentId,
        'p_done': done,
      });

  Future<List<PeopleAssignment>> loadMyAssignments() async {
    final res = await _call('get_my_assignments');
    return res is List
        ? res
            .whereType<Map>()
            .map((m) => PeopleAssignment.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const [];
  }

  Future<void> addNote({
    required String groupId,
    required String learnerId,
    required String body,
    String? assignmentId,
  }) =>
      _call('add_manager_note', {
        'p_group': groupId,
        'p_learner': learnerId,
        'p_body': body,
        'p_assignment': assignmentId,
      });

  Future<void> markNotesSeen(List<String> ids) =>
      _call('mark_my_manager_notes_seen', {'p_ids': ids});

  // Replies, report and block (`people.note_replies`) ------------------------

  static List<Map<String, dynamic>> _rows(Object? v) => v is List
      ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
      : const [];

  Future<void> replyToNote(String noteId, String body) =>
      _call('reply_to_manager_note', {'p_note': noteId, 'p_body': body});

  /// The learner's replies and options, keyed by note id.
  Future<Map<String, MyNoteThread>> loadMyNoteThreads() async => {
        for (final t in _rows(await _call('get_my_note_replies'))
            .map(MyNoteThread.fromJson))
          t.noteId: t,
      };

  Future<List<NoteReply>> loadRepliesFor(String groupId, String learnerId) async =>
      _rows(await _call('get_manager_note_replies', {
        'p_group': groupId,
        'p_learner': learnerId,
      })).map(NoteReply.fromJson).toList();

  Future<List<UnseenReplies>> loadUnseenReplyCounts() async =>
      _rows(await _call('get_my_unseen_note_reply_counts'))
          .map(UnseenReplies.fromJson)
          .toList();

  Future<void> markRepliesSeen(List<String> ids) =>
      _call('mark_note_replies_seen', {'p_ids': ids});

  /// Files a report with the app's moderation queue. The message is removed
  /// from the reporter's screen at once.
  Future<void> reportMessage({
    required PeopleMessageKind kind,
    required String id,
    required PeopleReportReason reason,
    String? details,
    bool alsoBlock = false,
  }) =>
      _call('report_people_message', {
        'p_kind': kind.wire,
        'p_id': id,
        'p_reason': reason.wire,
        'p_details': details,
        'p_also_block': alsoBlock,
      });

  Future<void> blockFromMessage(PeopleMessageKind kind, String id) =>
      _call('block_person_from_message', {'p_kind': kind.wire, 'p_id': id});

  Future<void> blockPerson(String groupId, String personId) =>
      _call('block_person', {'p_group': groupId, 'p_person': personId});

  Future<void> unblockPerson(String personId) =>
      _call('unblock_person', {'p_person': personId});

  Future<List<BlockedPerson>> loadMyBlocks() async =>
      _rows(await _call('get_my_blocks')).map(BlockedPerson.fromJson).toList();

  /// Moderators only.
  Future<ReportedPeopleMessage> loadReportedMessage(String reportId) async =>
      ReportedPeopleMessage.fromJson(_map(await _call(
          'get_reported_people_message', {'p_report': reportId})));

  // Group tools (`people.group_tools`) ---------------------------------------

  static String? _day(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  /// One suggestion to everyone in the group whose progress I can see.
  /// Returns how many people it reached.
  Future<int> suggestToGroup({
    required String groupId,
    required PeopleItem item,
    String? note,
    DateTime? dueOn,
  }) async {
    final res = _map(await _call('suggest_to_manager_group', {
      'p_group': groupId,
      'p_item_kind': item.kind,
      'p_item_id': item.id,
      'p_note': note,
      'p_due_on': _day(dueOn),
    }));
    return (res['sent_to'] as num?)?.toInt() ?? 0;
  }

  Future<void> withdrawGroupSuggestion(String suggestionId) =>
      _call('withdraw_manager_group_suggestion', {'p_suggestion': suggestionId});

  Future<List<GroupSuggestion>> loadGroupSuggestions(String groupId) async =>
      _rows(await _call('get_manager_group_suggestions', {'p_group': groupId}))
          .map(GroupSuggestion.fromJson)
          .toList();

  /// `helps` and `coOwner`: null leaves that role as it is.
  Future<void> setMemberRoles({
    required String groupId,
    required String memberId,
    bool? helps,
    bool? coOwner,
  }) =>
      _call('set_manager_member_roles', {
        'p_group': groupId,
        'p_member': memberId,
        'p_helps': helps,
        'p_co_owner': coOwner,
      });

  /// A parent lets everyone now in the group see their teenager (or
  /// withdraws it). Returns the names it covered.
  Future<List<String>> approveGroupForTeen({
    required String groupId,
    required String minorId,
    required bool approve,
  }) async {
    final res = _map(await _call('approve_manager_group_for_minor', {
      'p_group': groupId,
      'p_minor': minorId,
      'p_approve': approve,
    }));
    final names = res['names'];
    return names is List ? names.whereType<String>().toList() : const [];
  }

  Future<void> deleteGroup(String groupId) =>
      _call('delete_manager_group', {'p_group': groupId});

  Future<Map<String, GroupDetails>> loadGroupDetails() async => {
        for (final d in _rows(await _call('get_my_group_details'))
            .map(GroupDetails.fromJson))
          d.groupId: d,
      };

  Future<InviteLimits> loadInviteLimits(String code) async => InviteLimits.fromJson(
      _map(await _call('get_manager_invite_limits', {'p_code': code})));

  // Organisations (`people.organisations`) -----------------------------------

  static List<Map<String, String>> _courses(List<PeopleItem> items) =>
      [for (final c in items) {'root_type': c.kind, 'root_id': c.id}];

  Future<String> createOrganisation({
    required String name,
    required String kind,
    required String displayName,
    required bool agreeLimits,
  }) async {
    final res = _map(await _call('create_organisation', {
      'p_name': name,
      'p_kind': kind,
      'p_display_name': displayName,
      'p_agree_limits': agreeLimits,
    }));
    return res['organisation_id'] as String;
  }

  Future<List<Organisation>> loadOrganisations() async =>
      _rows(await _call('get_my_organisations'))
          .map(Organisation.fromJson)
          .toList();

  /// The one-time code for a staff invitation.
  Future<String> createOrganisationInvite(String organisationId) async {
    final res = _map(await _call(
        'create_organisation_invite', {'p_organisation': organisationId}));
    return res['code'] as String;
  }

  Future<OrgInvitePreview> previewOrganisationInvite(String code) async =>
      OrgInvitePreview.fromJson(
          _map(await _call('preview_organisation_invite', {'p_code': code})));

  Future<String> acceptOrganisationInvite({
    required String code,
    required String displayName,
  }) async {
    final res = _map(await _call('accept_organisation_invite', {
      'p_code': code,
      'p_display_name': displayName,
    }));
    return res['organisation_id'] as String;
  }

  Future<void> revokeOrganisationInvite(String inviteId) =>
      _call('revoke_organisation_invite', {'p_invite': inviteId});

  Future<void> setOrganisationRole({
    required String organisationId,
    required String memberId,
    required bool owner,
  }) =>
      _call('set_organisation_member_role', {
        'p_organisation': organisationId,
        'p_member': memberId,
        'p_role': owner ? 'owner' : 'manager',
      });

  Future<void> handOverOrganisation(String organisationId, String memberId) =>
      _call('hand_over_organisation', {
        'p_organisation': organisationId,
        'p_member': memberId,
      });

  Future<void> removeOrganisationMember(String organisationId, String memberId) =>
      _call('remove_organisation_member', {
        'p_organisation': organisationId,
        'p_member': memberId,
      });

  Future<void> leaveOrganisation(String organisationId) =>
      _call('leave_organisation', {'p_organisation': organisationId});

  Future<void> deleteOrganisation(String organisationId, String confirmName) =>
      _call('delete_organisation', {
        'p_organisation': organisationId,
        'p_confirm_name': confirmName,
      });

  Future<String> createTeam({
    required String organisationId,
    required String name,
    required String displayName,
    required List<PeopleItem> courses,
  }) async {
    final res = _map(await _call('create_organisation_group', {
      'p_organisation': organisationId,
      'p_name': name,
      'p_display_name': displayName,
      'p_courses': _courses(courses),
    }));
    return res['group_id'] as String;
  }

  Future<void> setTeamCourses(String groupId, List<PeopleItem> courses) =>
      _call('set_organisation_group_courses', {
        'p_group': groupId,
        'p_courses': _courses(courses),
      });

  Future<void> addStaffToTeam(String groupId, String memberId) =>
      _call('add_organisation_member_to_group', {
        'p_group': groupId,
        'p_member': memberId,
      });
}
