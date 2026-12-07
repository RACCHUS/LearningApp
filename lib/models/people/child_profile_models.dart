import 'package:flutter/foundation.dart';
import 'package:learning_pwa/models/people/people_models.dart';

String _str(Object? v) => v == null ? '' : v.toString();
DateTime? _date(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// One child's profile, as its parent sees it in People
/// (`get_my_child_profiles`, plan CP-1 §7).
@immutable
class ChildProfile {
  const ChildProfile({
    required this.id,
    required this.displayName,
    this.childId,
    this.ageYears = 0,
    this.started = false,
    this.codeExpiresAt,
    this.lastStudiedAt,
    this.daysLast7 = 0,
  });

  final String id;
  final String displayName;

  /// The child's account id once the profile was started on a device.
  final String? childId;
  final int ageYears;
  final bool started;
  final DateTime? codeExpiresAt;
  final DateTime? lastStudiedAt;
  final int daysLast7;

  factory ChildProfile.fromJson(Map<String, dynamic> j) => ChildProfile(
        id: _str(j['id']),
        displayName: _str(j['display_name']),
        childId: j['child_id']?.toString(),
        ageYears: _int(j['age_years']),
        started: j['started'] == true,
        codeExpiresAt: _date(j['code_expires_at']),
        lastStudiedAt: _date(j['last_studied_at']),
        daysLast7: _int(j['days_last_7']),
      );
}

@immutable
class ChildProfilesOverview {
  const ChildProfilesOverview({
    required this.enabled,
    required this.age,
    required this.noticeVersion,
    this.profiles = const [],
  });

  /// The switch is on and a legal review is recorded: new profiles allowed.
  final bool enabled;
  final AgeBand age;
  final String noticeVersion;
  final List<ChildProfile> profiles;

  factory ChildProfilesOverview.fromJson(Map<String, dynamic> j) =>
      ChildProfilesOverview(
        enabled: j['enabled'] == true,
        age: AgeBand.parse(j['age_status']),
        noticeVersion: _str(j['notice_version']),
        profiles: [
          for (final p in (j['profiles'] as List? ?? const []))
            if (p is Map) ChildProfile.fromJson(Map<String, dynamic>.from(p)),
        ],
      );
}

/// What a parent sees about one child (`get_child_profile_summary`).
@immutable
class ChildProfileSummary {
  const ChildProfileSummary({
    required this.id,
    required this.displayName,
    this.started = false,
    this.ageYears = 0,
    this.lastStudiedAt,
    this.daysLast7 = 0,
    this.lessonsFinished = 0,
    this.lessonsFinishedLast30Days = 0,
    this.missedConcepts = const [],
  });

  final String id;
  final String displayName;
  final bool started;
  final int ageYears;
  final DateTime? lastStudiedAt;
  final int daysLast7;
  final int lessonsFinished;
  final int lessonsFinishedLast30Days;
  final List<MissedConcept> missedConcepts;

  factory ChildProfileSummary.fromJson(Map<String, dynamic> j) {
    final activity = j['activity'] is Map
        ? Map<String, dynamic>.from(j['activity'] as Map)
        : const <String, dynamic>{};
    final lessons = j['lessons_finished'] is Map
        ? Map<String, dynamic>.from(j['lessons_finished'] as Map)
        : const <String, dynamic>{};
    return ChildProfileSummary(
      id: _str(j['id']),
      displayName: _str(j['display_name']),
      started: j['started'] == true,
      ageYears: _int(j['age_years']),
      lastStudiedAt: _date(activity['last_studied_at']),
      daysLast7: _int(activity['days_last_7']),
      lessonsFinished: _int(lessons['total']),
      lessonsFinishedLast30Days: _int(lessons['last_30_days']),
      missedConcepts: [
        for (final c in (j['missed_concepts'] as List? ?? const []))
          if (c is Map) MissedConcept.fromJson(Map<String, dynamic>.from(c)),
      ],
    );
  }
}

/// Whether the signed-in session is a child's profile (`get_my_child_profile`).
@immutable
class MyChildStatus {
  const MyChildStatus({required this.isChild, this.profileId, this.displayName});

  static const notChild = MyChildStatus(isChild: false);

  final bool isChild;
  final String? profileId;
  final String? displayName;

  factory MyChildStatus.fromJson(Map<String, dynamic> j) => MyChildStatus(
        isChild: j['is_child'] == true,
        profileId: j['profile_id']?.toString(),
        displayName: j['display_name']?.toString(),
      );
}

/// A new profile's one-time code, used at once on this device.
@immutable
class ChildProfileCode {
  const ChildProfileCode({required this.profileId, required this.code});

  final String profileId;
  final String code;
}
