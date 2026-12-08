import 'package:flutter/foundation.dart';
import 'package:learning_pwa/models/people/people_models.dart';

/// Manager mode Phase 7: schools (`people.schools`). Plain values parsed from
/// the server's JSON; the server decides who may see what, so nothing here is
/// a check.

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
bool _bool(Object? v) => v == true;
String _str(Object? v) => v is String ? v : '';
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : const [];
Map<String, dynamic>? _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;

/// A teacher or another member of a school's staff, by the name they chose.
@immutable
class SchoolPerson {
  const SchoolPerson({
    required this.userId,
    required this.displayName,
    this.role = '',
    this.isMe = false,
  });

  final String userId;
  final String displayName;

  /// `owner` or `manager` (a teacher), for a school's staff list.
  final String role;
  final bool isMe;

  bool get isOwner => role == 'owner';

  factory SchoolPerson.fromJson(Map<String, dynamic> j) => SchoolPerson(
        userId: _str(j['user_id']),
        displayName: _str(j['display_name']),
        role: _str(j['role']),
        isMe: _bool(j['is_me']),
      );
}

/// An open code (teacher or class), shown by when it ends; never the code.
@immutable
class SchoolCode {
  const SchoolCode({required this.id, this.expiresAt});

  final String id;
  final DateTime? expiresAt;

  factory SchoolCode.fromJson(Map<String, dynamic> j) =>
      SchoolCode(id: _str(j['id']), expiresAt: _date(j['expires_at']));
}

/// A freshly made code, shown once.
@immutable
class NewSchoolCode {
  const NewSchoolCode({required this.code, this.expiresAt});

  final String code;
  final DateTime? expiresAt;
}

/// One class, as its school's owner or a teacher sees it in People.
@immutable
class SchoolClassRef {
  const SchoolClassRef({
    required this.id,
    required this.name,
    this.iTeach = false,
    this.courses = const [],
    this.teachers = const [],
    this.studentCount = 0,
  });

  final String id;
  final String name;
  final bool iTeach;
  final List<PeopleItem> courses;
  final List<SchoolPerson> teachers;
  final int studentCount;

  factory SchoolClassRef.fromJson(Map<String, dynamic> j) => SchoolClassRef(
        id: _str(j['id']),
        name: _str(j['name']),
        iTeach: _bool(j['i_teach']),
        courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
        teachers: _list(j['teachers']).map(SchoolPerson.fromJson).toList(),
        studentCount: _int(j['student_count']),
      );
}

/// A school I own or teach at.
@immutable
class School {
  const School({
    required this.id,
    required this.name,
    required this.myRole,
    this.myDisplayName = '',
    this.status = 'waiting',
    this.usable = false,
    this.staff = const [],
    this.openTeacherCodes = const [],
    this.classes = const [],
  });

  final String id;
  final String name;

  /// `owner` or `manager` (a teacher).
  final String myRole;
  final String myDisplayName;

  /// `waiting` (no agreement yet), `active` or `ended`.
  final String status;

  /// Active agreement and the switch on: classes, codes and views work.
  final bool usable;

  /// Only the owner gets the staff list and open teacher codes.
  final List<SchoolPerson> staff;
  final List<SchoolCode> openTeacherCodes;
  final List<SchoolClassRef> classes;

  bool get iOwn => myRole == 'owner';
  bool get waiting => status == 'waiting';

  factory School.fromJson(Map<String, dynamic> j) => School(
        id: _str(j['id']),
        name: _str(j['name']),
        myRole: _str(j['my_role']),
        myDisplayName: _str(j['my_display_name']),
        status: j['status'] is String ? j['status'] as String : 'waiting',
        usable: _bool(j['usable']),
        staff: _list(j['staff']).map(SchoolPerson.fromJson).toList(),
        openTeacherCodes:
            _list(j['open_teacher_codes']).map(SchoolCode.fromJson).toList(),
        classes: _list(j['classes']).map(SchoolClassRef.fromJson).toList(),
      );
}

/// A class I am a student in.
@immutable
class StudentClass {
  const StudentClass({
    required this.id,
    required this.name,
    this.schoolName = '',
    this.myDisplayName = '',
    this.teachers = const [],
    this.courses = const [],
  });

  final String id;
  final String name;
  final String schoolName;
  final String myDisplayName;
  final List<SchoolPerson> teachers;
  final List<PeopleItem> courses;

  factory StudentClass.fromJson(Map<String, dynamic> j) => StudentClass(
        id: _str(j['id']),
        name: _str(j['name']),
        schoolName: _str(j['school_name']),
        myDisplayName: _str(j['my_display_name']),
        teachers: _list(j['teachers']).map(SchoolPerson.fromJson).toList(),
        courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
      );
}

/// Everything People shows about schools (`get_my_schools`).
@immutable
class MySchools {
  const MySchools({
    this.enabled = false,
    this.age = AgeBand.unknown,
    this.schools = const [],
    this.classes = const [],
  });

  /// The switch is on and a legal review is recorded.
  final bool enabled;
  final AgeBand age;
  final List<School> schools;
  final List<StudentClass> classes;

  static const empty = MySchools();

  /// Every class group this person sees through schools: People's generic
  /// group lists leave these out.
  Set<String> get classIds => {
        for (final s in schools)
          for (final c in s.classes) c.id,
        for (final c in classes) c.id,
      };

  Set<String> get schoolIds => {for (final s in schools) s.id};

  factory MySchools.fromJson(Map<String, dynamic> j) => MySchools(
        enabled: _bool(j['enabled']),
        age: AgeBand.parse(j['age']),
        schools: _list(j['schools']).map(School.fromJson).toList(),
        classes: _list(j['classes']).map(StudentClass.fromJson).toList(),
      );
}

/// What a code is for, before joining (`preview_school_code`).
@immutable
class SchoolCodePreview {
  const SchoolCodePreview({
    required this.valid,
    this.kind = '',
    this.schoolName = '',
    this.className = '',
    this.teachers = const [],
    this.courses = const [],
    this.age = AgeBand.unknown,
    this.alreadyIn = false,
  });

  final bool valid;

  /// `teacher` (joins the school's staff) or `student` (joins one class).
  final String kind;
  final String schoolName;
  final String className;
  final List<SchoolPerson> teachers;
  final List<PeopleItem> courses;
  final AgeBand age;
  final bool alreadyIn;

  bool get forTeacher => kind == 'teacher';

  factory SchoolCodePreview.fromJson(Map<String, dynamic> j) =>
      SchoolCodePreview(
        valid: j['status'] == 'ok',
        kind: _str(j['kind']),
        schoolName: _str(j['school_name']),
        className: _str(j['class_name']),
        teachers: _list(j['teachers']).map(SchoolPerson.fromJson).toList(),
        courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
        age: AgeBand.parse(j['age']),
        alreadyIn: _bool(j['already_in']),
      );
}

/// A student on a teacher's class list: no scores, sorted by name.
@immutable
class ClassStudent {
  const ClassStudent({
    required this.userId,
    required this.displayName,
    this.lastStudiedAt,
    this.suggestionsDone = 0,
    this.suggestions = 0,
  });

  final String userId;
  final String displayName;
  final DateTime? lastStudiedAt;
  final int suggestionsDone;
  final int suggestions;

  factory ClassStudent.fromJson(Map<String, dynamic> j) => ClassStudent(
        userId: _str(j['user_id']),
        displayName: _str(j['display_name']),
        lastStudiedAt: _date(j['last_studied_at']),
        suggestionsDone: _int(j['suggestions_done']),
        suggestions: _int(j['suggestions']),
      );
}

/// A class, for a teacher of it or the school's owner (`get_school_class`).
@immutable
class SchoolClassView {
  const SchoolClassView({
    required this.id,
    required this.name,
    this.schoolId = '',
    this.schoolName = '',
    this.iTeach = false,
    this.courses = const [],
    this.teachers = const [],
    this.otherStaff = const [],
    this.openCodes = const [],
    this.students = const [],
  });

  final String id;
  final String name;
  final String schoolId;
  final String schoolName;
  final bool iTeach;
  final List<PeopleItem> courses;
  final List<SchoolPerson> teachers;

  /// The school's staff who don't teach this class yet.
  final List<SchoolPerson> otherStaff;
  final List<SchoolCode> openCodes;
  final List<ClassStudent> students;

  factory SchoolClassView.fromJson(Map<String, dynamic> j) => SchoolClassView(
        id: _str(j['id']),
        name: _str(j['name']),
        schoolId: _str(j['school_id']),
        schoolName: _str(j['school_name']),
        iTeach: _bool(j['i_teach']),
        courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
        teachers: _list(j['teachers']).map(SchoolPerson.fromJson).toList(),
        otherStaff: _list(j['other_staff']).map(SchoolPerson.fromJson).toList(),
        openCodes: _list(j['open_codes']).map(SchoolCode.fromJson).toList(),
        students: _list(j['students']).map(ClassStudent.fromJson).toList(),
      );
}

/// One student, for a teacher of the class, for the class's courses only.
@immutable
class SchoolStudentSummary {
  const SchoolStudentSummary({
    required this.displayName,
    this.className = '',
    this.courses = const [],
    this.lastStudiedAt,
    this.daysLast7 = 0,
    this.suggestions = const [],
    this.missedConcepts = const [],
    this.showsQuestions = false,
    this.notes = const [],
  });

  final String displayName;
  final String className;
  final List<PeopleItem> courses;
  final DateTime? lastStudiedAt;
  final int daysLast7;
  final List<PeopleAssignment> suggestions;
  final List<MissedConcept> missedConcepts;
  final bool showsQuestions;
  final List<PeopleNote> notes;

  factory SchoolStudentSummary.fromJson(Map<String, dynamic> j) {
    final activity = _map(j['activity']) ?? const <String, dynamic>{};
    return SchoolStudentSummary(
      displayName: _str(j['display_name']),
      className: _str(j['class_name']),
      courses: _list(j['courses']).map(PeopleItem.fromShare).toList(),
      lastStudiedAt: _date(activity['last_studied_at']),
      daysLast7: _int(activity['days_last_7']),
      suggestions:
          _list(j['suggestions']).map(PeopleAssignment.fromJson).toList(),
      missedConcepts:
          _list(j['missed_concepts']).map(MissedConcept.fromJson).toList(),
      showsQuestions: _bool(j['shows_questions']),
      notes: _list(j['notes']).map(PeopleNote.fromJson).toList(),
    );
  }
}

/// Admin → Schools: one school's request and agreement.
@immutable
class SchoolRequest {
  const SchoolRequest({
    required this.id,
    this.organisationId,
    this.schoolName = '',
    this.schoolLegalName = '',
    this.requestedByName = '',
    this.requestedAt,
    this.status = 'waiting',
    this.signatoryName,
    this.signatoryTitle,
    this.agreementVersion,
    this.reference,
    this.recordedAt,
    this.endsOn,
    this.endedAt,
    this.endReason,
    this.classCount = 0,
  });

  /// The agreement's id.
  final String id;
  final String? organisationId;
  final String schoolName;
  final String schoolLegalName;
  final String requestedByName;
  final DateTime? requestedAt;

  /// `waiting`, `active` or `ended`.
  final String status;
  final String? signatoryName;
  final String? signatoryTitle;
  final String? agreementVersion;
  final String? reference;
  final DateTime? recordedAt;
  final DateTime? endsOn;
  final DateTime? endedAt;
  final String? endReason;
  final int classCount;

  factory SchoolRequest.fromJson(Map<String, dynamic> j) => SchoolRequest(
        id: _str(j['id']),
        organisationId: j['organisation_id'] as String?,
        schoolName: _str(j['school_name']),
        schoolLegalName: _str(j['school_legal_name']),
        requestedByName: _str(j['requested_by_name']),
        requestedAt: _date(j['requested_at']),
        status: j['status'] is String ? j['status'] as String : 'waiting',
        signatoryName: j['signatory_name'] as String?,
        signatoryTitle: j['signatory_title'] as String?,
        agreementVersion: j['agreement_version'] as String?,
        reference: j['reference'] as String?,
        recordedAt: _date(j['recorded_at']),
        endsOn: _date(j['ends_on']),
        endedAt: _date(j['ended_at']),
        endReason: j['end_reason'] as String?,
        classCount: _int(j['class_count']),
      );
}

/// Admin → Schools: the legal review and every request.
@immutable
class SchoolAdminOverview {
  const SchoolAdminOverview({
    this.reviewer,
    this.reviewReference,
    this.reviewRecordedAt,
    this.switchOn = false,
    this.requests = const [],
  });

  final String? reviewer;
  final String? reviewReference;
  final DateTime? reviewRecordedAt;
  final bool switchOn;
  final List<SchoolRequest> requests;

  bool get reviewRecorded => reviewRecordedAt != null;

  factory SchoolAdminOverview.fromJson(Map<String, dynamic> j) {
    final review = _map(j['review']);
    return SchoolAdminOverview(
      reviewer: review?['reviewer'] as String?,
      reviewReference: review?['reference'] as String?,
      reviewRecordedAt: _date(review?['recorded_at']),
      switchOn: _bool(j['switch_on']),
      requests: _list(j['schools']).map(SchoolRequest.fromJson).toList(),
    );
  }
}
