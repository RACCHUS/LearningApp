import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';

OnetJob _job(String code, String title) =>
    OnetJob(code: code, title: title, skills: const [], tasks: const []);

final _words = OnetJobWords(
  release: 'O*NET 31.0',
  credit: 'credit',
  jobs: [
    _job('29-1141.00', 'Registered Nurses'),
    _job('29-2061.00', 'Licensed Practical and Licensed Vocational Nurses'),
    _job('47-2111.00', 'Electricians'),
    _job('35-2014.00', 'Cooks, Restaurant'),
  ],
);

JobFinderEntry _entry(String code, List<String> names, {int zone = 3}) =>
    JobFinderEntry(
      code: code,
      zone: zone,
      interests: const [4, 2, 1, 5, 3, 4.5],
      names: names,
    );

final _finder = JobFinderData(
  release: 'O*NET 31.0',
  credit: 'credit',
  interestAreas: const [
    'Realistic',
    'Investigative',
    'Artistic',
    'Social',
    'Enterprising',
    'Conventional',
  ],
  byCode: {
    '29-1141.00': _entry('29-1141.00', ['Staff Nurse', 'RN', 'Charge Nurse']),
    '29-2061.00': _entry('29-2061.00', ['LPN', 'Charge Nurse']),
    '47-2111.00': _entry('47-2111.00', ['Wireman']),
    '35-2014.00': _entry('35-2014.00', ['Line Cook', 'Chef']),
  },
);

List<String> _codes(List<JobMatch> m) => [for (final x in m) x.job.code];

void main() {
  group('findJobs', () {
    test('finds a job by another name and says which one matched', () {
      final hits = findJobs(_words, _finder, 'RN');
      expect(_codes(hits), ['29-1141.00']);
      expect(hits.single.alsoCalled, 'RN');
    });

    test('titles come before other names', () {
      final hits = findJobs(_words, _finder, 'nurse');
      // Both titles hold "nurses"; the shorter title first. Neither is
      // shown "also called", because the title itself matched.
      expect(_codes(hits), ['29-1141.00', '29-2061.00']);
      expect(hits.every((h) => h.alsoCalled == null), isTrue);
    });

    test('allows one typo in longer words', () {
      expect(_codes(findJobs(_words, _finder, 'electrican')), ['47-2111.00']);
      expect(_codes(findJobs(_words, _finder, 'elektric')), ['47-2111.00']);
      expect(_codes(findJobs(_words, _finder, 'cheff')), ['35-2014.00']);
      // Words under five letters must be typed right.
      expect(findJobs(_words, _finder, 'shef'), isEmpty);
      expect(findJobs(_words, _finder, 'lnp'), isEmpty);
    });

    test('every typed word has to match', () {
      expect(_codes(findJobs(_words, _finder, 'line cook')), ['35-2014.00']);
      expect(findJobs(_words, _finder, 'line nurse'), isEmpty);
    });

    test('ignores case and punctuation', () {
      expect(_codes(findJobs(_words, _finder, 'cooks, RESTAURANT!')), [
        '35-2014.00',
      ]);
    });

    test('without the names file only titles are searched', () {
      expect(findJobs(_words, null, 'RN'), isEmpty);
      expect(_codes(findJobs(_words, null, 'electrician')), ['47-2111.00']);
    });

    test('empty or punctuation-only searches find nothing', () {
      expect(findJobs(_words, _finder, '  '), isEmpty);
      expect(findJobs(_words, _finder, '?!'), isEmpty);
    });
  });

  test('top two interest areas, highest first', () {
    expect(_finder.byCode['29-1141.00']!.topInterests, [3, 5]);
  });

  group('the files that ship with the app', () {
    late OnetJobWords words;
    late JobFinderData finder;

    setUpAll(() {
      words = OnetJobWords.fromJson(
        jsonDecode(
              File('assets/onet/onet_31_0_job_words.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
      finder = JobFinderData.fromJson(
        jsonDecode(
              File('assets/onet/onet_31_0_job_finder.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
    });

    test('every job in the job list has names, interests and a Job Zone', () {
      for (final job in words.jobs) {
        final entry = finder.byCode[job.code];
        expect(entry, isNotNull, reason: job.code);
        expect(entry!.interests, hasLength(6));
        expect(entry.zone, inInclusiveRange(1, 5));
      }
      expect(finder.credit, words.credit);
    });

    test('common names people type find the right job', () {
      String first(String q) => findJobs(words, finder, q).first.job.title;
      expect(first('RN'), 'Registered Nurses');
      expect(first('staff nurse'), 'Registered Nurses');
      expect(first('electrician'), 'Electricians');
      expect(
        findJobs(words, finder, 'line cook').map((m) => m.job.title),
        contains('Cooks, Restaurant'),
      );
    });
  });

  test("a goal's linked jobs: each code's own job, specialties only when "
      "it has none", () {
    final jobs = [
      _job('15-2051.00', 'Data Scientists'),
      _job('15-2051.01', 'Business Intelligence Analysts'),
      _job('15-2051.02', 'Clinical Data Managers'),
      _job('15-1252.00', 'Software Developers'),
      _job('11-9199.01', 'Regulatory Affairs Managers'),
      _job('11-9199.02', 'Compliance Managers'),
    ];
    expect(
      [
        for (final j in jobsForCodes([
          '15-2051',
          '15-1252.00',
          '11-9199',
        ], jobs))
          j.title,
      ],
      [
        'Data Scientists',
        'Software Developers',
        'Regulatory Affairs Managers',
        'Compliance Managers',
      ],
    );
    expect(jobsForCodes(['99-9999'], jobs), isEmpty);
  });
}
