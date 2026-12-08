import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/school_models.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Schools (`people.schools`, Manager mode Phase 7). Every call goes to a
/// server function that checks the switch, the legal-review latch, the
/// school's signed agreement and the caller's role; this class only carries
/// the answers. Refusals arrive as [PeopleProblem] with the server's short
/// message.
class SchoolService {
  SchoolService(SupabaseClient client)
      : _rpc = ((fn, params) async => await client.rpc(fn, params: params));

  /// For tests: answers each call without a server.
  SchoolService.withRpc(this._rpc);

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

  static String? _day(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  static NewSchoolCode _code(Object? v) {
    final m = _map(v);
    return NewSchoolCode(
      code: m['code']?.toString() ?? '',
      expiresAt: m['expires_at'] is String
          ? DateTime.tryParse(m['expires_at'] as String)
          : null,
    );
  }

  // Everyone ------------------------------------------------------------------

  Future<MySchools> loadMine() async =>
      MySchools.fromJson(_map(await _call('get_my_schools')));

  Future<SchoolCodePreview> preview(String code) async =>
      SchoolCodePreview.fromJson(
          _map(await _call('preview_school_code', {'p_code': code})));

  /// Returns the class id for a student, or null for a teacher.
  Future<String?> join({required String code, required String displayName}) async {
    final res = _map(await _call('join_school',
        {'p_code': code, 'p_display_name': displayName}));
    return res['class_id']?.toString();
  }

  Future<void> leaveClass(String classId) async {
    await _call('leave_school_class', {'p_class': classId});
  }

  // School owner and teachers ---------------------------------------------------

  /// Returns the new school's id; it waits for the signed agreement.
  Future<String> requestSchool({
    required String name,
    required String legalName,
    required String displayName,
    required bool hasAuthority,
  }) async {
    final res = _map(await _call('request_school', {
      'p_name': name,
      'p_legal_name': legalName,
      'p_display_name': displayName,
      'p_has_authority': hasAuthority,
    }));
    return res['organisation_id']?.toString() ?? '';
  }

  Future<NewSchoolCode> createTeacherCode(String schoolId) async =>
      _code(await _call(
          'create_school_teacher_code', {'p_organisation': schoolId}));

  Future<NewSchoolCode> createClassCode(String classId) async =>
      _code(await _call('create_school_class_code', {'p_class': classId}));

  Future<void> revokeCode(String codeId) async {
    await _call('revoke_school_code', {'p_code': codeId});
  }

  Future<void> handOver(String schoolId, String memberId) async {
    await _call('hand_over_school',
        {'p_organisation': schoolId, 'p_member': memberId});
  }

  /// Returns true when this was the last staff member and the school ended.
  Future<bool> removeStaff(String schoolId, String memberId) async {
    final res = _map(await _call('remove_school_staff',
        {'p_organisation': schoolId, 'p_member': memberId}));
    return res['status'] == 'school_ended';
  }

  Future<void> endAgreement(String schoolId) async {
    await _call('end_school_agreement',
        {'p_organisation': schoolId, 'p_confirm': 'END'});
  }

  Future<String> createClass({
    required String schoolId,
    required String name,
    required List<PeopleItem> courses,
  }) async {
    final res = _map(await _call('create_school_class', {
      'p_organisation': schoolId,
      'p_name': name,
      'p_courses': [for (final c in courses) c.toShareJson()],
    }));
    return res['class_id']?.toString() ?? '';
  }

  Future<void> setClassCourses(String classId, List<PeopleItem> courses) async {
    await _call('set_school_class_courses', {
      'p_class': classId,
      'p_courses': [for (final c in courses) c.toShareJson()],
    });
  }

  Future<void> addClassTeacher(String classId, String memberId) async {
    await _call('add_school_class_teacher',
        {'p_class': classId, 'p_member': memberId});
  }

  Future<void> deleteClass(String classId) async {
    await _call('delete_school_class', {'p_class': classId});
  }

  Future<void> removeStudent(String classId, String studentId) async {
    await _call('remove_school_student',
        {'p_class': classId, 'p_student': studentId});
  }

  Future<SchoolClassView> loadClass(String classId) async =>
      SchoolClassView.fromJson(
          _map(await _call('get_school_class', {'p_class': classId})));

  Future<SchoolStudentSummary> loadStudent(
          String classId, String studentId) async =>
      SchoolStudentSummary.fromJson(_map(await _call(
          'get_school_student_summary',
          {'p_class': classId, 'p_student': studentId})));

  Future<List<ConceptQuestion>> loadConceptQuestions(
      String classId, String studentId, String conceptId) async {
    final res = await _call('get_school_student_concept_questions', {
      'p_class': classId,
      'p_student': studentId,
      'p_concept': conceptId,
    });
    return [
      for (final q in (res is List ? res : const []))
        if (q is Map) ConceptQuestion.fromJson(Map<String, dynamic>.from(q)),
    ];
  }

  /// To one student, or to every student in the class when [studentId] is
  /// null. Returns how many students got it.
  Future<int> suggest({
    required String classId,
    String? studentId,
    required PeopleItem item,
    String? note,
    DateTime? dueOn,
  }) async {
    final res = _map(await _call('suggest_to_school_class', {
      'p_class': classId,
      'p_student': studentId,
      'p_item_kind': item.kind,
      'p_item_id': item.id,
      'p_note': note,
      'p_due_on': _day(dueOn),
    }));
    return (res['sent_to'] as num?)?.toInt() ?? 0;
  }

  Future<void> addNote({
    required String classId,
    required String studentId,
    required String body,
  }) async {
    await _call('add_school_note',
        {'p_class': classId, 'p_student': studentId, 'p_body': body});
  }

  // Administrator -------------------------------------------------------------

  Future<SchoolAdminOverview> loadAdmin() async =>
      SchoolAdminOverview.fromJson(_map(await _call('get_school_requests')));

  Future<void> recordLegalReview({
    required String reviewer,
    required String summary,
    required String reference,
  }) async {
    await _call('record_schools_legal_review', {
      'p_reviewer': reviewer,
      'p_summary': summary,
      'p_reference': reference,
    });
  }

  Future<void> recordAgreement({
    required String agreementId,
    required String signatoryName,
    required String signatoryTitle,
    required String version,
    required String reference,
    DateTime? endsOn,
  }) async {
    await _call('record_school_agreement', {
      'p_agreement': agreementId,
      'p_signatory_name': signatoryName,
      'p_signatory_title': signatoryTitle,
      'p_agreement_version': version,
      'p_reference': reference,
      'p_ends_on': _day(endsOn),
    });
  }
}
