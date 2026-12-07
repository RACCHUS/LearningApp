import 'package:flutter/foundation.dart';

/// Manager mode (People in Progress). Plain values parsed from the server's
/// JSON; the server decides who may see what, so nothing here is a check.

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
bool _bool(Object? v) => v == true;
String _str(Object? v) => v is String ? v : '';
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : const [];

/// The stated age band: `adult`, `teen`, `too_young` or `unknown`.
enum AgeBand {
  adult,
  teen,
  tooYoung,
  unknown;

  static AgeBand parse(Object? v) => switch (v) {
        'adult' => AgeBand.adult,
        'teen' => AgeBand.teen,
        'too_young' => AgeBand.tooYoung,
        _ => AgeBand.unknown,
      };
}

/// How a group shares: everyone supports everyone, the creator supports the
/// people they invite, or the people invited support the creator.
enum GroupStyle {
  together('together'),
  helping('helping'),
  helped('helped');

  const GroupStyle(this.wire);
  final String wire;

  static GroupStyle parse(Object? v) => GroupStyle.values
      .firstWhere((s) => s.wire == v, orElse: () => GroupStyle.together);
}

/// A goal, course or lesson, as sharing and suggestions name them.
@immutable
class PeopleItem {
  const PeopleItem({required this.kind, required this.id, this.title = ''});

  /// `target`, `course` or `lesson`.
  final String kind;
  final String id;
  final String title;

  factory PeopleItem.fromShare(Map<String, dynamic> j) => PeopleItem(
        kind: _str(j['root_type']),
        id: _str(j['root_id']),
        title: _str(j['title']),
      );

  Map<String, dynamic> toShareJson() => {'root_type': kind, 'root_id': id};

  @override
  bool operator ==(Object other) =>
      other is PeopleItem && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

@immutable
class PeopleShare {
  const PeopleShare({required this.everything, this.courses = const []});

  final bool everything;
  final List<PeopleItem> courses;

  factory PeopleShare.fromJson(Map<String, dynamic> j) => PeopleShare(
        everything: j['scope'] == 'all',
        courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
      );
}

@immutable
class PeopleMember {
  const PeopleMember({
    required this.userId,
    required this.displayName,
    this.isMe = false,
    this.isOwner = false,
    this.manages = false,
    this.learns = false,
    this.isTeen = false,
    this.isMyGuardian = false,
    this.isMyTeen = false,
    this.iSeeThem = false,
    this.theySeeMe = false,
  });

  final String userId;
  final String displayName;
  final bool isMe;
  final bool isOwner;
  final bool manages;
  final bool learns;
  final bool isTeen;
  final bool isMyGuardian;
  final bool isMyTeen;
  final bool iSeeThem;
  final bool theySeeMe;

  factory PeopleMember.fromJson(Map<String, dynamic> j) => PeopleMember(
        userId: _str(j['user_id']),
        displayName: _str(j['display_name']),
        isMe: _bool(j['is_me']),
        isOwner: _bool(j['is_owner']),
        manages: _bool(j['manages']),
        learns: _bool(j['learns']),
        isTeen: _bool(j['is_teen']),
        isMyGuardian: _bool(j['is_my_guardian']),
        isMyTeen: _bool(j['is_my_teen']),
        iSeeThem: _bool(j['i_see_them']),
        theySeeMe: _bool(j['they_see_me']),
      );
}

/// A parent's yes or no for one other member to see their teenager here.
@immutable
class TeenApproval {
  const TeenApproval({
    required this.minorId,
    required this.minorName,
    required this.memberId,
    required this.memberName,
    required this.approved,
  });

  final String minorId;
  final String minorName;
  final String memberId;
  final String memberName;
  final bool approved;

  factory TeenApproval.fromJson(Map<String, dynamic> j) => TeenApproval(
        minorId: _str(j['minor_id']),
        minorName: _str(j['minor_name']),
        memberId: _str(j['member_id']),
        memberName: _str(j['member_name']),
        approved: _bool(j['approved']),
      );
}

@immutable
class PeopleInvite {
  const PeopleInvite({
    required this.id,
    required this.offersManages,
    required this.offersLearns,
    required this.fromGuardian,
    this.expiresAt,
  });

  final String id;
  final bool offersManages;
  final bool offersLearns;
  final bool fromGuardian;
  final DateTime? expiresAt;

  factory PeopleInvite.fromJson(Map<String, dynamic> j) => PeopleInvite(
        id: _str(j['id']),
        offersManages: _bool(j['offers_manages']),
        offersLearns: _bool(j['offers_learns']),
        fromGuardian: _bool(j['from_guardian']),
        expiresAt: _date(j['expires_at']),
      );
}

@immutable
class PeopleGroup {
  const PeopleGroup({
    required this.id,
    required this.name,
    required this.style,
    required this.myDisplayName,
    this.iOwn = false,
    this.iManage = false,
    this.iLearn = false,
    this.guardianHere = false,
    this.myShare,
    this.members = const [],
    this.teenApprovals = const [],
    this.openInvites = const [],
  });

  final String id;
  final String name;
  final GroupStyle style;
  final String myDisplayName;
  final bool iOwn;
  final bool iManage;
  final bool iLearn;

  /// True for a teenager whose parent is in this group: their sharing here
  /// is fixed, and leaving needs the parent.
  final bool guardianHere;
  final PeopleShare? myShare;
  final List<PeopleMember> members;
  final List<TeenApproval> teenApprovals;
  final List<PeopleInvite> openInvites;

  List<PeopleMember> get others => members.where((m) => !m.isMe).toList();

  /// The people who can see the caller's progress in this group.
  List<PeopleMember> get seeingMe => others.where((m) => m.theySeeMe).toList();

  factory PeopleGroup.fromJson(Map<String, dynamic> j) => PeopleGroup(
        id: _str(j['id']),
        name: _str(j['name']),
        style: GroupStyle.parse(j['style']),
        myDisplayName: _str(j['my_display_name']),
        iOwn: _bool(j['i_own']),
        iManage: _bool(j['i_manage']),
        iLearn: _bool(j['i_learn']),
        guardianHere: _bool(j['guardian_here']),
        myShare: j['my_share'] is Map
            ? PeopleShare.fromJson(Map<String, dynamic>.from(j['my_share'] as Map))
            : null,
        members: _list(j['members']).map(PeopleMember.fromJson).toList(),
        teenApprovals:
            _list(j['teen_approvals']).map(TeenApproval.fromJson).toList(),
        openInvites:
            _list(j['open_invites']).map(PeopleInvite.fromJson).toList(),
      );
}

@immutable
class PeopleNote {
  const PeopleNote({
    required this.id,
    required this.fromName,
    required this.body,
    this.groupId = '',
    this.assignmentId,
    this.createdAt,
    this.seen = false,
    this.mine = false,
  });

  final String id;
  final String groupId;
  final String fromName;
  final String? assignmentId;
  final String body;
  final DateTime? createdAt;
  final bool seen;

  /// On a manager's summary: whether the caller wrote it.
  final bool mine;

  factory PeopleNote.fromJson(Map<String, dynamic> j) => PeopleNote(
        id: _str(j['id']),
        groupId: _str(j['group_id']),
        fromName: _str(j['from_name']),
        assignmentId: j['assignment_id'] as String?,
        body: _str(j['body']),
        createdAt: _date(j['created_at']),
        seen: j['seen_at'] != null || _bool(j['seen']),
        mine: _bool(j['mine']),
      );
}

/// Everything People shows the signed-in person.
@immutable
class PeopleOverview {
  const PeopleOverview({
    required this.age,
    this.groups = const [],
    this.notes = const [],
  });

  final AgeBand age;
  final List<PeopleGroup> groups;
  final List<PeopleNote> notes;

  factory PeopleOverview.fromJson(Map<String, dynamic> j) => PeopleOverview(
        age: AgeBand.parse(j['age']),
        groups: _list(j['groups']).map(PeopleGroup.fromJson).toList(),
        notes: _list(j['notes']).map(PeopleNote.fromJson).toList(),
      );

  /// Every (group, person) whose progress the caller can see.
  List<({PeopleGroup group, PeopleMember member})> get peopleIHelp => [
        for (final g in groups)
          for (final m in g.others)
            if (m.iSeeThem) (group: g, member: m),
      ];
}

/// What an invitation link offers, before saying yes.
@immutable
class InvitePreview {
  const InvitePreview({
    required this.status,
    this.groupName = '',
    this.style = GroupStyle.together,
    this.inviterName = '',
    this.offersManages = false,
    this.offersLearns = false,
    this.fromGuardian = false,
    this.age = AgeBand.unknown,
    this.needs,
    this.groupId,
  });

  /// `ok`, `invalid`, `own_invite` or `already_member`.
  final String status;
  final String groupName;
  final GroupStyle style;
  final String inviterName;
  final bool offersManages;
  final bool offersLearns;
  final bool fromGuardian;
  final AgeBand age;

  /// `age` (say your age first), `parent` (a teenager needs a parent here).
  final String? needs;
  final String? groupId;

  factory InvitePreview.fromJson(Map<String, dynamic> j) => InvitePreview(
        status: _str(j['status']),
        groupName: _str(j['group_name']),
        style: GroupStyle.parse(j['style']),
        inviterName: _str(j['inviter_name']),
        offersManages: _bool(j['offers_manages']),
        offersLearns: _bool(j['offers_learns']),
        fromGuardian: _bool(j['from_guardian']),
        age: AgeBand.parse(j['age']),
        needs: j['needs'] as String?,
        groupId: j['group_id'] as String?,
      );
}

/// A suggestion: a goal, course or lesson someone suggested, with a note.
@immutable
class PeopleAssignment {
  const PeopleAssignment({
    required this.id,
    required this.item,
    required this.fromName,
    this.groupId = '',
    this.groupName = '',
    this.note,
    this.dueOn,
    this.createdAt,
    this.doneAt,
    this.status = 'not_started',
    this.mine = false,
    this.leads = false,
  });

  final String id;
  final String groupId;
  final String groupName;
  final String fromName;
  final PeopleItem item;
  final String? note;
  final DateTime? dueOn;
  final DateTime? createdAt;
  final DateTime? doneAt;

  /// `done`, `started`, `not_started`, or `not_shared` (a manager's view of
  /// an item outside what the learner shares).
  final String status;
  final bool mine;

  /// A parent's suggestion to their under-18 child: it leads Learn.
  final bool leads;

  bool get isDone => status == 'done';

  factory PeopleAssignment.fromJson(Map<String, dynamic> j) => PeopleAssignment(
        id: _str(j['id']),
        groupId: _str(j['group_id']),
        groupName: _str(j['group_name']),
        fromName: _str(j['from_name']),
        item: PeopleItem(
          kind: _str(j['item_kind']),
          id: _str(j['item_id']),
          title: _str(j['title']),
        ),
        note: j['note'] as String?,
        dueOn: _date(j['due_on']),
        createdAt: _date(j['created_at']),
        doneAt: _date(j['done_at']),
        status: j['status'] is String ? j['status'] as String : 'not_started',
        mine: _bool(j['mine']),
        leads: _bool(j['leads']),
      );
}

@immutable
class MissedConcept {
  const MissedConcept({
    required this.conceptId,
    required this.name,
    this.lastSeenAt,
    this.missedLast30Days = 0,
  });

  final String conceptId;
  final String name;
  final DateTime? lastSeenAt;
  final int missedLast30Days;

  factory MissedConcept.fromJson(Map<String, dynamic> j) => MissedConcept(
        conceptId: _str(j['concept_id']),
        name: _str(j['name']),
        lastSeenAt: _date(j['last_seen_at']),
        missedLast30Days: (j['missed_last_30_days'] as num?)?.toInt() ?? 0,
      );
}

@immutable
class ConceptQuestion {
  const ConceptQuestion({required this.kind, required this.prompt});

  /// `question`, `flashcard` or `term`.
  final String kind;
  final String prompt;

  factory ConceptQuestion.fromJson(Map<String, dynamic> j) =>
      ConceptQuestion(kind: _str(j['kind']), prompt: _str(j['prompt']));
}

/// A manager's first screen for one person (owner decision 10).
@immutable
class LearnerSummary {
  const LearnerSummary({
    required this.displayName,
    required this.everything,
    this.courses = const [],
    this.lastStudiedAt,
    this.daysLast7 = 0,
    this.assignments = const [],
    this.missedConcepts = const [],
    this.notes = const [],
  });

  final String displayName;
  final bool everything;
  final List<PeopleItem> courses;
  final DateTime? lastStudiedAt;
  final int daysLast7;
  final List<PeopleAssignment> assignments;
  final List<MissedConcept> missedConcepts;
  final List<PeopleNote> notes;

  factory LearnerSummary.fromJson(Map<String, dynamic> j) {
    final activity = j['activity'] is Map
        ? Map<String, dynamic>.from(j['activity'] as Map)
        : const <String, dynamic>{};
    return LearnerSummary(
      displayName: _str(j['display_name']),
      everything: j['scope'] == 'all',
      courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
      lastStudiedAt: _date(activity['last_studied_at']),
      daysLast7: (activity['days_last_7'] as num?)?.toInt() ?? 0,
      assignments:
          _list(j['assignments']).map(PeopleAssignment.fromJson).toList(),
      missedConcepts:
          _list(j['missed_concepts']).map(MissedConcept.fromJson).toList(),
      notes: _list(j['notes']).map(PeopleNote.fromJson).toList(),
    );
  }
}
