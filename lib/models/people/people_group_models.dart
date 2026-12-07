import 'package:flutter/foundation.dart';
import 'package:learning_pwa/models/people/people_models.dart';

/// Manager mode Phase 3: group tools and organisations. Plain values parsed
/// from the server's JSON; the server decides who may see what.

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
bool _bool(Object? v) => v == true;
String _str(Object? v) => v is String ? v : '';
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : const [];
Map<String, dynamic>? _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;

/// `workplace`, `volunteer`, `other` (and `school`, later).
String organisationKindLabel(String kind) => switch (kind) {
  'workplace' => 'workplace',
  'volunteer' => 'volunteer group',
  'school' => 'school',
  _ => 'organisation',
};

@immutable
class OrganisationRef {
  const OrganisationRef({
    required this.id,
    required this.name,
    required this.kind,
  });

  final String id;
  final String name;
  final String kind;

  factory OrganisationRef.fromJson(Map<String, dynamic> j) => OrganisationRef(
    id: _str(j['id']),
    name: _str(j['name']),
    kind: _str(j['kind']),
  );
}

/// What Phase 3 adds to one of my groups.
@immutable
class GroupDetails {
  const GroupDetails({
    required this.groupId,
    this.studyGroup = false,
    this.organisation,
    this.courses = const [],
    this.iOrgOwner = false,
    this.iOrgStaff = false,
    this.canDelete = false,
  });

  final String groupId;

  /// A "Learn together" group: everyone there shares and helps.
  final bool studyGroup;

  /// Set for a team inside an organisation: workplace limits apply.
  final OrganisationRef? organisation;

  /// The courses a team covers (empty outside an organisation).
  final List<PeopleItem> courses;
  final bool iOrgOwner;
  final bool iOrgStaff;
  final bool canDelete;

  bool get isTeam => organisation != null;

  factory GroupDetails.fromJson(Map<String, dynamic> j) {
    final org = _map(j['organisation']);
    return GroupDetails(
      groupId: _str(j['group_id']),
      studyGroup: _bool(j['study_group']),
      organisation: org == null ? null : OrganisationRef.fromJson(org),
      courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
      iOrgOwner: _bool(j['i_org_owner']),
      iOrgStaff: _bool(j['i_org_staff']),
      canDelete: _bool(j['can_delete']),
    );
  }
}

/// Where one person stands on a suggestion made to everyone.
@immutable
class GroupSuggestionPerson {
  const GroupSuggestionPerson({
    required this.userId,
    required this.displayName,
    required this.status,
  });

  final String userId;
  final String displayName;

  /// `done`, `started`, `not_started` or `not_shared`.
  final String status;

  factory GroupSuggestionPerson.fromJson(Map<String, dynamic> j) =>
      GroupSuggestionPerson(
        userId: _str(j['user_id']),
        displayName: _str(j['display_name']),
        status: _str(j['status']),
      );
}

@immutable
class GroupSuggestion {
  const GroupSuggestion({
    required this.id,
    required this.item,
    required this.fromName,
    this.note,
    this.dueOn,
    this.createdAt,
    this.mine = false,
    this.people = const [],
  });

  final String id;
  final PeopleItem item;
  final String fromName;
  final String? note;
  final DateTime? dueOn;
  final DateTime? createdAt;
  final bool mine;
  final List<GroupSuggestionPerson> people;

  factory GroupSuggestion.fromJson(Map<String, dynamic> j) => GroupSuggestion(
    id: _str(j['id']),
    item: PeopleItem(
      kind: _str(j['item_kind']),
      id: _str(j['item_id']),
      title: _str(j['title']),
    ),
    fromName: _str(j['from_name']),
    note: j['note'] as String?,
    dueOn: _date(j['due_on']),
    createdAt: _date(j['created_at']),
    mine: _bool(j['mine']),
    people: _list(j['people']).map(GroupSuggestionPerson.fromJson).toList(),
  );
}

/// For the join screen: whether the group behind an invitation is a team in
/// an organisation, and which courses it covers.
@immutable
class InviteLimits {
  const InviteLimits({
    this.limited = false,
    this.studyGroup = false,
    this.organisationName = '',
    this.organisationKind = '',
    this.courses = const [],
  });

  final bool limited;
  final bool studyGroup;
  final String organisationName;
  final String organisationKind;
  final List<PeopleItem> courses;

  factory InviteLimits.fromJson(Map<String, dynamic> j) => InviteLimits(
    limited: _bool(j['limited']),
    studyGroup: _bool(j['study_group']),
    organisationName: _str(j['organisation_name']),
    organisationKind: _str(j['organisation_kind']),
    courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
  );
}

@immutable
class OrgStaff {
  const OrgStaff({
    required this.userId,
    required this.displayName,
    required this.isOwner,
    this.isMe = false,
  });

  final String userId;
  final String displayName;
  final bool isOwner;
  final bool isMe;

  factory OrgStaff.fromJson(Map<String, dynamic> j) => OrgStaff(
    userId: _str(j['user_id']),
    displayName: _str(j['display_name']),
    isOwner: j['role'] == 'owner',
    isMe: _bool(j['is_me']),
  );
}

@immutable
class OrgTeamHelper {
  const OrgTeamHelper({required this.userId, required this.displayName});

  final String userId;
  final String displayName;

  factory OrgTeamHelper.fromJson(Map<String, dynamic> j) => OrgTeamHelper(
    userId: _str(j['user_id']),
    displayName: _str(j['display_name']),
  );
}

/// A team inside an organisation: never anyone's progress, only its shape.
@immutable
class OrgTeam {
  const OrgTeam({
    required this.id,
    required this.name,
    this.courses = const [],
    this.helpers = const [],
    this.learnerCount = 0,
    this.iAmIn = false,
    this.iOwn = false,
  });

  final String id;
  final String name;
  final List<PeopleItem> courses;
  final List<OrgTeamHelper> helpers;
  final int learnerCount;
  final bool iAmIn;
  final bool iOwn;

  factory OrgTeam.fromJson(Map<String, dynamic> j) => OrgTeam(
    id: _str(j['id']),
    name: _str(j['name']),
    courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
    helpers: _list(j['helpers']).map(OrgTeamHelper.fromJson).toList(),
    learnerCount: (j['learner_count'] as num?)?.toInt() ?? 0,
    iAmIn: _bool(j['i_am_in']),
    iOwn: _bool(j['i_own']),
  );
}

@immutable
class OrgInvite {
  const OrgInvite({required this.id, this.expiresAt});

  final String id;
  final DateTime? expiresAt;

  factory OrgInvite.fromJson(Map<String, dynamic> j) =>
      OrgInvite(id: _str(j['id']), expiresAt: _date(j['expires_at']));
}

@immutable
class Organisation {
  const Organisation({
    required this.id,
    required this.name,
    required this.kind,
    required this.iOwn,
    this.myDisplayName = '',
    this.staff = const [],
    this.teams = const [],
    this.openInvites = const [],
  });

  final String id;
  final String name;
  final String kind;
  final bool iOwn;
  final String myDisplayName;
  final List<OrgStaff> staff;
  final List<OrgTeam> teams;
  final List<OrgInvite> openInvites;

  factory Organisation.fromJson(Map<String, dynamic> j) => Organisation(
    id: _str(j['id']),
    name: _str(j['name']),
    kind: _str(j['kind']),
    iOwn: j['my_role'] == 'owner',
    myDisplayName: _str(j['my_display_name']),
    staff: _list(j['staff']).map(OrgStaff.fromJson).toList(),
    teams: _list(j['groups']).map(OrgTeam.fromJson).toList(),
    openInvites: _list(j['open_invites']).map(OrgInvite.fromJson).toList(),
  );
}

/// What a staff invitation offers, before saying yes.
@immutable
class OrgInvitePreview {
  const OrgInvitePreview({
    required this.status,
    this.organisationName = '',
    this.organisationKind = '',
    this.inviterName = '',
    this.age = AgeBand.unknown,
    this.needs,
    this.organisationId,
  });

  /// `ok`, `invalid`, `own_invite` or `already_member`.
  final String status;
  final String organisationName;
  final String organisationKind;
  final String inviterName;
  final AgeBand age;

  /// `age` (say your age first) or `adult` (staff are adults).
  final String? needs;
  final String? organisationId;

  factory OrgInvitePreview.fromJson(Map<String, dynamic> j) => OrgInvitePreview(
    status: _str(j['status']),
    organisationName: _str(j['organisation_name']),
    organisationKind: _str(j['organisation_kind']),
    inviterName: _str(j['inviter_name']),
    age: AgeBand.parse(j['age']),
    needs: j['needs'] as String?,
    organisationId: j['organisation_id'] as String?,
  );
}
