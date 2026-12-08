import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/models/pathways/scorecard_program.dart';

void main() {
  final json = {
    'release': {'id': 7, 'label': 'most recent cohorts, released 2 Nov 2026', 'released_on': '2026-11-02'},
    'total': 3,
    'earnings_hidden': false,
    'fields': [
      {'cip4': '5138', 'title': 'Registered Nursing'},
      {'cip4': 5138, 'title': 'not a string code'},
    ],
    'programs': [
      {
        'unitid': 1,
        'school': 'Bay College',
        'city': 'Tampa',
        'state': 'FL',
        'website': 'https://bay.example/',
        'control': 1,
        'cip4': '5138',
        'field': 'Registered Nursing',
        'credential_level': 3,
        'cost_per_year': 20000,
        'net_price': 9000,
        'completion_rate': 0.6512,
        'online_only': false,
        'median_debt': 25000,
        'earnings_1yr': null,
        'earnings_5yr': 71000,
      },
      {
        'unitid': 2,
        'school': 'Old Site',
        'state': 'GA',
        'website': 'http://old.example',
        'cip4': '4806',
        'field': 'Welding',
        'credential_level': 1,
      },
      {'school': 'No id'},
    ],
  };

  test('reads a page and keeps unknown values null', () {
    final page = ScorecardPage.fromJson(json);
    expect(page.release!.id, 7);
    expect(page.total, 3);
    expect(page.fields.map((f) => f.cip4), ['5138']);
    expect(page.programs, hasLength(2));
    final bay = page.programs.first;
    expect(bay.earnings1yr, isNull);
    expect(bay.earnings5yr, 71000);
    expect(bay.completionRate, 0.6512);
    final old = page.programs.last;
    expect(old.website, isNull, reason: 'only https links open');
    expect(old.costPerYear, isNull);
    expect(old.onlineOnly, isNull);
  });

  test('a missing or odd answer is an empty page', () {
    expect(ScorecardPage.fromJson(null).programs, isEmpty);
    expect(ScorecardPage.fromJson('nope').total, 0);
    expect(ScorecardPage.fromJson({'release': null}).release, isNull);
  });

  test('pages join in order and keep the total', () {
    final first = ScorecardPage.fromJson(json);
    final past = ScorecardPage.fromJson({'release': json['release'], 'total': 0, 'programs': []});
    final both = first.plus(ScorecardPage.fromJson(json));
    expect(both.programs, hasLength(4));
    expect(first.plus(past).total, 3, reason: 'a page past the end does not reset the count');
  });

  test('money, rates and counts read plainly', () {
    expect(PathwayTexts.money(27732), r'$27,732');
    expect(PathwayTexts.money(-200), r'-$200');
    expect(PathwayTexts.money(null), 'not published');
    expect(PathwayTexts.percent(0.6512), '65%');
    expect(PathwayTexts.percent(null), 'not published');
    expect(PathwayTexts.count(25, 3913), 'Showing 25 of 3,913 programs');
  });
}
