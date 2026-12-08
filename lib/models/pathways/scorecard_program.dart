/// College Scorecard rows as the server reads return them
/// (`get_programs_for_occupation`, `search_programs`; migration
/// 20261213310000). Unknown or suppressed values are null, never zero.
class ScorecardRelease {
  const ScorecardRelease({required this.id, required this.label, required this.releasedOn});

  final int id;
  final String label;
  final String releasedOn;

  static ScorecardRelease? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! num) return null;
    return ScorecardRelease(
      id: id.toInt(),
      label: '${json['label'] ?? ''}',
      releasedOn: '${json['released_on'] ?? ''}',
    );
  }
}

class ScorecardField {
  const ScorecardField(this.cip4, this.title);

  final String cip4;
  final String title;
}

class ScorecardProgram {
  const ScorecardProgram({
    required this.unitid,
    required this.school,
    required this.state,
    required this.cip4,
    required this.field,
    required this.credentialLevel,
    this.city,
    this.website,
    this.control,
    this.costPerYear,
    this.netPrice,
    this.completionRate,
    this.onlineOnly,
    this.medianDebt,
    this.earnings1yr,
    this.earnings5yr,
  });

  final int unitid;
  final String school;
  final String? city;
  final String state;
  final String? website;
  final int? control;
  final String cip4;
  final String field;
  final int credentialLevel;
  final int? costPerYear;
  final int? netPrice;
  final double? completionRate;
  final bool? onlineOnly;
  final int? medianDebt;
  final int? earnings1yr;
  final int? earnings5yr;

  static int? _int(Object? v) => v is num ? v.toInt() : null;

  static String? _https(Object? v) {
    final s = v is String ? v.trim() : '';
    final uri = Uri.tryParse(s);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? s : null;
  }

  static ScorecardProgram? fromJson(Object? json) {
    if (json is! Map) return null;
    final unitid = _int(json['unitid']);
    final level = _int(json['credential_level']);
    final school = json['school'];
    if (unitid == null || level == null || school is! String) return null;
    final rate = json['completion_rate'];
    final online = json['online_only'];
    return ScorecardProgram(
      unitid: unitid,
      school: school,
      city: json['city'] is String ? json['city'] as String : null,
      state: '${json['state'] ?? ''}',
      website: _https(json['website']),
      control: _int(json['control']),
      cip4: '${json['cip4'] ?? ''}',
      field: '${json['field'] ?? ''}',
      credentialLevel: level,
      costPerYear: _int(json['cost_per_year']),
      netPrice: _int(json['net_price']),
      completionRate: rate is num ? rate.toDouble() : null,
      onlineOnly: online is bool ? online : null,
      medianDebt: _int(json['median_debt']),
      earnings1yr: _int(json['earnings_1yr']),
      earnings5yr: _int(json['earnings_5yr']),
    );
  }
}

/// One page of programs.
class ScorecardPage {
  const ScorecardPage({
    required this.release,
    required this.total,
    required this.programs,
    required this.fields,
    required this.earningsHidden,
  });

  static const empty =
      ScorecardPage(release: null, total: 0, programs: [], fields: [], earningsHidden: false);

  final ScorecardRelease? release;
  final int total;
  final List<ScorecardProgram> programs;
  final List<ScorecardField> fields;

  /// The server left pay out because the learner's stated age is under 18.
  final bool earningsHidden;

  factory ScorecardPage.fromJson(Object? json) {
    if (json is! Map) return empty;
    final total = json['total'];
    return ScorecardPage(
      release: ScorecardRelease.fromJson(json['release']),
      total: total is num ? total.toInt() : 0,
      programs: [
        for (final p in (json['programs'] as List? ?? const []))
          if (ScorecardProgram.fromJson(p) case final program?) program,
      ],
      fields: [
        for (final f in (json['fields'] as List? ?? const []))
          if (f is Map && f['cip4'] is String && f['title'] is String)
            ScorecardField(f['cip4'] as String, f['title'] as String),
      ],
      earningsHidden: json['earnings_hidden'] == true,
    );
  }

  /// This page followed by [next] (the next page of the same query).
  ScorecardPage plus(ScorecardPage next) => ScorecardPage(
        release: next.release ?? release,
        total: next.total == 0 ? total : next.total,
        programs: [...programs, ...next.programs],
        fields: fields,
        earningsHidden: earningsHidden || next.earningsHidden,
      );
}
