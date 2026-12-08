import 'package:flutter/foundation.dart';

/// A learner's résumé (plan NS-3, §5). Kept in this browser only.
///
/// The fields are the ones an applicant tracking system reads reliably:
/// contact details in the body, a summary, experience, education, skills and
/// certifications or licences. There is deliberately no photo, date of birth,
/// marital status, street address or Social Security number field.
///
/// Converts to and from JSON Resume (https://jsonresume.org/schema, schema
/// release v1.2.1, MIT), which is also the format kept on the device.
@immutable
class Resume {
  const Resume({
    this.name = '',
    this.headline = '',
    this.email = '',
    this.phone = '',
    this.city = '',
    this.region = '',
    this.link = '',
    this.summary = '',
    this.experience = const [],
    this.education = const [],
    this.skills = const [],
    this.certifications = const [],
    this.federalJob = false,
  });

  final String name;

  /// One line under the name, e.g. "Bookkeeper" (JSON Resume `label`).
  final String headline;
  final String email;
  final String phone;
  final String city;

  /// State or province.
  final String region;

  /// One web address, e.g. a LinkedIn profile or portfolio.
  final String link;
  final String summary;
  final List<ResumeExperience> experience;
  final List<ResumeEducation> education;
  final List<String> skills;
  final List<ResumeCertification> certifications;

  /// Applying for a US federal job: résumés are limited to two pages.
  final bool federalJob;

  /// The JSON Resume schema release this app writes.
  static const schemaVersion = 'v1.2.1';

  bool get isEmpty =>
      [
        name,
        headline,
        email,
        phone,
        city,
        region,
        link,
        summary,
      ].every((s) => s.trim().isEmpty) &&
      experience.every((e) => e.isEmpty) &&
      education.every((e) => e.isEmpty) &&
      skills.every((s) => s.trim().isEmpty) &&
      certifications.every((c) => c.isEmpty);

  String get place =>
      [city.trim(), region.trim()].where((s) => s.isNotEmpty).join(', ');

  Resume copyWith({
    String? name,
    String? headline,
    String? email,
    String? phone,
    String? city,
    String? region,
    String? link,
    String? summary,
    List<ResumeExperience>? experience,
    List<ResumeEducation>? education,
    List<String>? skills,
    List<ResumeCertification>? certifications,
    bool? federalJob,
  }) => Resume(
    name: name ?? this.name,
    headline: headline ?? this.headline,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    city: city ?? this.city,
    region: region ?? this.region,
    link: link ?? this.link,
    summary: summary ?? this.summary,
    experience: experience ?? this.experience,
    education: education ?? this.education,
    skills: skills ?? this.skills,
    certifications: certifications ?? this.certifications,
    federalJob: federalJob ?? this.federalJob,
  );

  /// JSON Resume. Empty values are left out, so an export holds only what
  /// the learner wrote.
  Map<String, dynamic> toJsonResume({DateTime? now}) {
    final location = _compact({'city': city, 'region': region});
    return {
      r'$schema':
          'https://raw.githubusercontent.com/jsonresume/resume-schema/$schemaVersion/schema.json',
      'basics': _compact({
        'name': name,
        'label': headline,
        'email': email,
        'phone': phone,
        'url': link,
        'summary': summary,
        if (location.isNotEmpty) 'location': location,
      }),
      if (experience.any((e) => !e.isEmpty))
        'work': [
          for (final e in experience)
            if (!e.isEmpty) e.toJson(),
        ],
      if (education.any((e) => !e.isEmpty))
        'education': [
          for (final e in education)
            if (!e.isEmpty) e.toJson(),
        ],
      if (skills.any((s) => s.trim().isNotEmpty))
        'skills': [
          for (final s in skills)
            if (s.trim().isNotEmpty) {'name': s.trim()},
        ],
      if (certifications.any((c) => !c.isEmpty))
        'certificates': [
          for (final c in certifications)
            if (!c.isEmpty) c.toJson(),
        ],
      'meta': {
        'version': schemaVersion,
        'lastModified': (now ?? DateTime.now())
            .toUtc()
            .toIso8601String()
            .split('.')
            .first,
      },
    };
  }

  /// Reads JSON Resume. Fields this builder does not offer (photo, street
  /// address, profiles, volunteer work and so on) are listed in
  /// [ResumeImport.skipped] rather than silently dropped. Volunteer work is
  /// kept as experience, since it counts as experience.
  static ResumeImport fromJsonResume(Object? json, {bool federalJob = false}) {
    if (json is! Map) {
      throw const FormatException('Not a JSON Resume file');
    }
    final skipped = <String>{};
    final basics = _map(json['basics']);
    final location = _map(basics['location']);
    if (_str(basics['image']).isNotEmpty) skipped.add('photo');
    if (_str(location['address']).isNotEmpty ||
        _str(location['postalCode']).isNotEmpty) {
      skipped.add('street address');
    }
    if (_list(basics['profiles']).isNotEmpty) skipped.add('profiles');
    for (final key in const [
      'awards',
      'publications',
      'languages',
      'interests',
      'references',
      'projects',
    ]) {
      if (_list(json[key]).isNotEmpty) skipped.add(key);
    }
    final known = {
      r'$schema',
      'basics',
      'work',
      'volunteer',
      'education',
      'skills',
      'certificates',
      'meta',
      'awards',
      'publications',
      'languages',
      'interests',
      'references',
      'projects',
    };
    if (!json.keys.any((k) => known.contains(k))) {
      throw const FormatException('Not a JSON Resume file');
    }

    final skills = <String>[];
    for (final s in _list(json['skills'])) {
      final m = _map(s);
      final name = _str(m['name']);
      if (name.isNotEmpty) skills.add(name);
      for (final k in _list(m['keywords'])) {
        final word = _str(k);
        if (word.isNotEmpty && !skills.contains(word)) skills.add(word);
      }
    }

    return ResumeImport(
      Resume(
        name: _str(basics['name']),
        headline: _str(basics['label']),
        email: _str(basics['email']),
        phone: _str(basics['phone']),
        city: _str(location['city']),
        region: _str(location['region']),
        link: _str(basics['url']),
        summary: _str(basics['summary']),
        experience: [
          for (final w in _list(json['work']))
            ResumeExperience.fromJson(_map(w)),
          for (final v in _list(json['volunteer']))
            ResumeExperience.fromJson(_map(v), volunteer: true),
        ],
        education: [
          for (final e in _list(json['education']))
            ResumeEducation.fromJson(_map(e)),
        ],
        skills: skills,
        certifications: [
          for (final c in _list(json['certificates']))
            ResumeCertification.fromJson(_map(c)),
        ],
        federalJob: federalJob,
      ),
      skipped: skipped.toList(),
    );
  }

  /// What is kept on the device: the résumé plus this app's own choices,
  /// which are not part of JSON Resume.
  Map<String, dynamic> toStored() => {
    'v': 1,
    'federal_job': federalJob,
    'resume': toJsonResume(),
  };

  static Resume fromStored(Map<String, dynamic> stored) => fromJsonResume(
    stored['resume'],
    federalJob: stored['federal_job'] == true,
  ).resume;

  @override
  bool operator ==(Object other) =>
      other is Resume &&
      other.name == name &&
      other.headline == headline &&
      other.email == email &&
      other.phone == phone &&
      other.city == city &&
      other.region == region &&
      other.link == link &&
      other.summary == summary &&
      listEquals(other.experience, experience) &&
      listEquals(other.education, education) &&
      listEquals(other.skills, skills) &&
      listEquals(other.certifications, certifications) &&
      other.federalJob == federalJob;

  @override
  int get hashCode => Object.hash(
    name,
    headline,
    email,
    phone,
    city,
    region,
    link,
    summary,
    Object.hashAll(experience),
    Object.hashAll(education),
    Object.hashAll(skills),
    Object.hashAll(certifications),
    federalJob,
  );
}

/// The result of reading a JSON Resume file.
class ResumeImport {
  const ResumeImport(this.resume, {this.skipped = const []});

  final Resume resume;

  /// Parts of the file this builder does not keep.
  final List<String> skipped;
}

@immutable
class ResumeExperience {
  const ResumeExperience({
    this.title = '',
    this.organization = '',
    this.location = '',
    this.startDate = '',
    this.endDate = '',
    this.highlights = const [],
  });

  final String title;
  final String organization;
  final String location;

  /// YYYY, YYYY-MM or YYYY-MM-DD (JSON Resume dates).
  final String startDate;

  /// Empty while it is the learner's current role.
  final String endDate;

  /// What they did, and what came of it: one line each.
  final List<String> highlights;

  bool get isEmpty =>
      [
        title,
        organization,
        location,
        startDate,
        endDate,
      ].every((s) => s.trim().isEmpty) &&
      highlights.every((h) => h.trim().isEmpty);

  ResumeExperience copyWith({
    String? title,
    String? organization,
    String? location,
    String? startDate,
    String? endDate,
    List<String>? highlights,
  }) => ResumeExperience(
    title: title ?? this.title,
    organization: organization ?? this.organization,
    location: location ?? this.location,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    highlights: highlights ?? this.highlights,
  );

  Map<String, dynamic> toJson() => _compact({
    'name': organization,
    'position': title,
    'location': location,
    'startDate': startDate,
    'endDate': endDate,
    if (highlights.any((h) => h.trim().isNotEmpty))
      'highlights': [
        for (final h in highlights)
          if (h.trim().isNotEmpty) h.trim(),
      ],
  });

  factory ResumeExperience.fromJson(
    Map<String, dynamic> j, {
    bool volunteer = false,
  }) {
    final summary = _str(j['summary']);
    return ResumeExperience(
      title: _str(j['position']),
      organization: _str(volunteer ? j['organization'] : j['name']),
      location: _str(j['location']),
      startDate: _str(j['startDate']),
      endDate: _str(j['endDate']),
      highlights: [
        if (summary.isNotEmpty) summary,
        for (final h in _list(j['highlights']))
          if (_str(h).isNotEmpty) _str(h),
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ResumeExperience &&
      other.title == title &&
      other.organization == organization &&
      other.location == location &&
      other.startDate == startDate &&
      other.endDate == endDate &&
      listEquals(other.highlights, highlights);

  @override
  int get hashCode => Object.hash(
    title,
    organization,
    location,
    startDate,
    endDate,
    Object.hashAll(highlights),
  );
}

@immutable
class ResumeEducation {
  const ResumeEducation({
    this.institution = '',
    this.credential = '',
    this.area = '',
    this.startDate = '',
    this.endDate = '',
  });

  final String institution;

  /// e.g. "High school diploma", "Associate degree" (JSON Resume `studyType`).
  final String credential;

  /// Field of study.
  final String area;
  final String startDate;
  final String endDate;

  bool get isEmpty => [
    institution,
    credential,
    area,
    startDate,
    endDate,
  ].every((s) => s.trim().isEmpty);

  ResumeEducation copyWith({
    String? institution,
    String? credential,
    String? area,
    String? startDate,
    String? endDate,
  }) => ResumeEducation(
    institution: institution ?? this.institution,
    credential: credential ?? this.credential,
    area: area ?? this.area,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
  );

  Map<String, dynamic> toJson() => _compact({
    'institution': institution,
    'studyType': credential,
    'area': area,
    'startDate': startDate,
    'endDate': endDate,
  });

  factory ResumeEducation.fromJson(Map<String, dynamic> j) => ResumeEducation(
    institution: _str(j['institution']),
    credential: _str(j['studyType']),
    area: _str(j['area']),
    startDate: _str(j['startDate']),
    endDate: _str(j['endDate']),
  );

  @override
  bool operator ==(Object other) =>
      other is ResumeEducation &&
      other.institution == institution &&
      other.credential == credential &&
      other.area == area &&
      other.startDate == startDate &&
      other.endDate == endDate;

  @override
  int get hashCode =>
      Object.hash(institution, credential, area, startDate, endDate);
}

/// A certification or licence, typed by the learner. The app never fills
/// one in: a course is not a credential.
@immutable
class ResumeCertification {
  const ResumeCertification({this.name = '', this.issuer = '', this.date = ''});

  final String name;
  final String issuer;
  final String date;

  bool get isEmpty => [name, issuer, date].every((s) => s.trim().isEmpty);

  ResumeCertification copyWith({String? name, String? issuer, String? date}) =>
      ResumeCertification(
        name: name ?? this.name,
        issuer: issuer ?? this.issuer,
        date: date ?? this.date,
      );

  Map<String, dynamic> toJson() =>
      _compact({'name': name, 'issuer': issuer, 'date': date});

  factory ResumeCertification.fromJson(Map<String, dynamic> j) =>
      ResumeCertification(
        name: _str(j['name']),
        issuer: _str(j['issuer']),
        date: _str(j['date']),
      );

  @override
  bool operator ==(Object other) =>
      other is ResumeCertification &&
      other.name == name &&
      other.issuer == issuer &&
      other.date == date;

  @override
  int get hashCode => Object.hash(name, issuer, date);
}

Map<String, dynamic> _compact(Map<String, Object?> m) => {
  for (final e in m.entries)
    if (e.value is String
        ? (e.value as String).trim().isNotEmpty
        : e.value != null)
      e.key: e.value is String ? (e.value as String).trim() : e.value,
};

Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.map((k, v) => MapEntry('$k', v)) : const {};

List<Object?> _list(Object? v) => v is List ? v : const [];

String _str(Object? v) => v is String
    ? v.trim()
    : v is num
    ? '$v'
    : '';
