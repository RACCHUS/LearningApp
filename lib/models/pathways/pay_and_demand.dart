import 'package:intl/intl.dart';

/// Typical pay and projected job openings from the U.S. Bureau of Labor
/// Statistics (GJ-4, docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md
/// Part 4), as `get_pay_and_demand` returns them (migration 20261213600000).

/// One published BLS release: the yearly wage release or the projections.
class PayRelease {
  const PayRelease({
    required this.id,
    required this.label,
    required this.releasedOn,
    required this.checkBy,
    required this.sourceUrl,
  });

  final int id;

  /// "May 2025" (wages) or "2025-35" (projections).
  final String label;
  final DateTime releasedOn;
  final DateTime checkBy;
  final String sourceUrl;

  static PayRelease? fromJson(Object? json) {
    if (json is! Map) return null;
    final released = DateTime.tryParse('${json['released_on']}');
    final checkBy = DateTime.tryParse('${json['check_by']}');
    final id = json['release_id'];
    if (released == null || checkBy == null || id is! num) return null;
    return PayRelease(
      id: id.toInt(),
      label: '${json['label']}',
      releasedOn: released,
      checkBy: checkBy,
      sourceUrl: '${json['source_url']}',
    );
  }
}

/// What the app may show about one job. Every field is null when BLS
/// publishes no figure, the switch is off, or (pay only) the learner's stated
/// age is under 18.
class PayFacts {
  const PayFacts({
    required this.code,
    this.annualMedian,
    this.payGroupCode,
    this.openingsThousands,
    this.wages,
    this.projections,
    this.payHidden = false,
  });

  /// The SOC code (15-1252), also for an O*NET code (15-1252.00).
  final String code;

  /// National median annual wage in whole dollars.
  final int? annualMedian;

  /// Set when BLS reports the job only inside a group of related jobs.
  final String? payGroupCode;

  /// Projected openings a year, in thousands as BLS publishes them.
  final double? openingsThousands;
  final PayRelease? wages;
  final PayRelease? projections;

  /// The server left pay out: the learner's stated age is under 18.
  final bool payHidden;

  bool get hasPay => !payHidden && annualMedian != null && wages != null;
  bool get hasOpenings => openingsThousands != null && projections != null;
  bool get isEmpty => !hasPay && !hasOpenings;

  static String socOf(String code) => code.split('.').first;
}

/// One answer of `get_pay_and_demand`.
class PayPage {
  const PayPage({
    this.wages,
    this.projections,
    this.payHidden = false,
    this.items = const {},
  });

  final PayRelease? wages;
  final PayRelease? projections;
  final bool payHidden;
  final Map<String, Map> items;

  static const empty = PayPage();

  factory PayPage.fromJson(Object? json) {
    if (json is! Map) return empty;
    final items = <String, Map>{};
    for (final item in (json['items'] as List? ?? const [])) {
      if (item is Map && item['code'] is String) {
        items[item['code'] as String] = item;
      }
    }
    return PayPage(
      wages: PayRelease.fromJson(json['wages']),
      projections: PayRelease.fromJson(json['projections']),
      payHidden: json['pay_hidden'] == true,
      items: items,
    );
  }

  /// The facts for [code]; a job with no figure still carries the releases,
  /// so a page can say BLS publishes none.
  PayFacts factsFor(String code) {
    final soc = PayFacts.socOf(code);
    final item = items[soc];
    final median = item?['annual_median'];
    final openings = item?['openings_thousands'];
    final group = item?['pay_group_code'];
    return PayFacts(
      code: soc,
      annualMedian: payHidden || median is! num ? null : median.toInt(),
      payGroupCode: payHidden || group is! String ? null : group,
      openingsThousands: openings is num ? openings.toDouble() : null,
      wages: payHidden ? null : wages,
      projections: projections,
      payHidden: payHidden,
    );
  }
}

/// Every word the pay and openings figures use. New learner-facing words:
/// they need the owner's yes (plan Part 4, GJ-4 words list) before the
/// switch goes on.
class PayTexts {
  PayTexts._();

  static const heading = 'Pay and job openings';

  /// The fixed sentence (plan Part 4). Shown with every figure.
  static const notAPromise =
      'What employers list and what the job usually pays. Not a promise of a job or a wage.';

  static const payLabel = 'Typical pay';
  static const openingsLabel = 'Job openings';

  static String payValue(int dollars) => '${money(dollars)} a year';

  /// What the pay figure is: national median, US, the named year.
  static String payWhat(PayRelease r) =>
      'National median wage, United States, ${r.label}.';

  static String payGroup(String groupCode) =>
      'BLS reports this job together with similar jobs (group $groupCode). The figure is for the group.';

  static String paySource(PayRelease r) =>
      'Source: U.S. Bureau of Labor Statistics, Occupational Employment and Wage Statistics. '
      'As of ${r.label}, published ${day(r.releasedOn)}.';

  static const payNone = 'BLS publishes no national pay figure for this job.';

  static String openingsValue(double thousands) {
    if (thousands <= 0) return 'Fewer than 50 a year';
    return 'About ${whole((thousands * 1000).round())} a year';
  }

  static String openingsWhat(PayRelease r) =>
      'Projected average openings a year, United States, ${_years(r.label)}.';

  static String openingsSource(PayRelease r) =>
      'Source: U.S. Bureau of Labor Statistics, Employment Projections ${_years(r.label)}. '
      'Published ${day(r.releasedOn)}.';

  /// One line on a job card: what, where, the year and the source.
  static String payLine(int dollars, PayRelease r) =>
      'Typical pay: ${money(dollars)} a year (US median, ${r.label}, BLS)';

  static String openingsLine(double thousands, PayRelease r) =>
      'Job openings: ${openingsValue(thousands).toLowerCase()} (US projection, ${_years(r.label)}, BLS)';

  static String money(int dollars) => '\$${whole(dollars)}';

  static String whole(int n) => NumberFormat.decimalPattern('en_US').format(n);

  /// Calendar dates, shown as stored.
  static String day(DateTime d) => DateFormat('d MMM y').format(d);

  static String _years(String label) => label.replaceAll('-', '–');
}
