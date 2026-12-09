/// Something a learner says they learned, here or elsewhere ("What I've
/// learned", `learning.learned_items`, next steps plan NS-10). It is what
/// they told us, never checked and never readiness evidence.
class LearnedItem {
  const LearnedItem({
    required this.id,
    required this.title,
    this.kind = LearnedKind.other,
    this.place = '',
    this.finishedOn,
    this.status = LearnedStatus.finished,
  });

  static const int maxTitleLength = 120;
  static const int maxPlaceLength = 120;

  /// At most this many per learner (the server's limit too).
  static const int maxItems = 50;

  final String id;
  final String title;
  final LearnedKind kind;

  /// Where they learned it ("Valencia College"), or empty.
  final String place;

  /// The month they finished (day 1), or null.
  final DateTime? finishedOn;
  final LearnedStatus status;

  /// "May 2026", or empty.
  String get monthLabel {
    final d = finishedOn;
    if (d == null) return '';
    return '${_months[d.month - 1]} ${d.year}';
  }

  /// One line under the title: kind, where, when and whether it is finished.
  String get summary => [
    kind.label,
    if (place.trim().isNotEmpty) place.trim(),
    if (monthLabel.isNotEmpty) monthLabel,
    if (status != LearnedStatus.finished) status.label,
  ].join(' · ');

  LearnedItem copyWith({String? id}) => LearnedItem(
    id: id ?? this.id,
    title: title,
    kind: kind,
    place: place,
    finishedOn: finishedOn,
    status: status,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.wire,
    if (place.trim().isNotEmpty) 'place': place.trim(),
    if (finishedOn != null) 'finished_on': _day(finishedOn!),
    'status': status.wire,
  };

  /// From a stored or server row; null when it is not readable.
  static LearnedItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    if (id == null || title is! String || title.trim().isEmpty) return null;
    final finished = json['finished_on'];
    final date = finished is String ? DateTime.tryParse(finished) : null;
    return LearnedItem(
      id: '$id',
      title: title.trim(),
      kind: LearnedKind.fromWire('${json['kind']}'),
      place: json['place'] is String ? (json['place'] as String).trim() : '',
      finishedOn: date == null ? null : DateTime(date.year, date.month),
      status: LearnedStatus.fromWire('${json['status']}'),
    );
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-01';

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec', //
  ];

  @override
  bool operator ==(Object other) =>
      other is LearnedItem &&
      other.id == id &&
      other.title == title &&
      other.kind == kind &&
      other.place == place &&
      other.finishedOn == finishedOn &&
      other.status == status;

  @override
  int get hashCode => Object.hash(id, title, kind, place, finishedOn, status);
}

enum LearnedKind {
  certificate('certificate', 'Certificate'),
  licence('licence', 'Licence'),
  degree('degree', 'Degree or diploma'),
  course('course', 'Course'),
  exam('exam', 'Exam I passed'),
  skill('skill', 'Skill'),
  hobby('hobby', 'Hobby or sport'),
  other('other', 'Something else');

  const LearnedKind(this.wire, this.label);

  final String wire;
  final String label;

  static LearnedKind fromWire(String value) => values.firstWhere(
    (k) => k.wire == value,
    orElse: () => LearnedKind.other,
  );

  /// Where it goes on a résumé: Education or Certifications and licences.
  bool get isEducation =>
      this == LearnedKind.degree || this == LearnedKind.course;
}

enum LearnedStatus {
  finished('finished', 'Finished'),
  almost('almost', 'Nearly finished'),
  learning('learning', 'Still learning');

  const LearnedStatus(this.wire, this.label);

  final String wire;
  final String label;

  static LearnedStatus fromWire(String value) => values.firstWhere(
    (s) => s.wire == value,
    orElse: () => LearnedStatus.finished,
  );
}
