import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

OnetJobWords _shipped() => OnetJobWords.fromJson(
  jsonDecode(File(onetJobWordsAsset).readAsStringSync())
      as Map<String, dynamic>,
);

void main() {
  group('the shipped O*NET job words', () {
    final words = _shipped();

    test('carry the release and the credit O*NET asks for', () {
      expect(words.release, 'O*NET 31.0');
      expect(words.credit, contains('O*NET 31.0 Database'));
      expect(words.credit, contains('CC BY 4.0'));
      expect(words.credit, contains('LearningApp has modified'));
      expect(words.jobs.length, greaterThan(800));
    });

    test('every job has a title and at most 8 skills and 5 tasks', () {
      for (final job in words.jobs) {
        expect(job.title.trim(), isNotEmpty, reason: job.code);
        expect(job.skills.length, lessThanOrEqualTo(8), reason: job.code);
        expect(job.tasks.length, lessThanOrEqualTo(5), reason: job.code);
        expect(
          job.skills.isNotEmpty || job.tasks.isNotEmpty,
          isTrue,
          reason: job.code,
        );
      }
    });

    test('search finds a job by any part of its title, singular or plural', () {
      expect(words.search('cashier').map((j) => j.title), contains('Cashiers'));
      expect(
        words.search('software dev').map((j) => j.title),
        contains('Software Developers'),
      );
      expect(words.search('Cashiers').first.title, 'Cashiers');
      expect(words.search('zzzz'), isEmpty);
      expect(words.search(' '), isEmpty);
      expect(words.search('manager').length, lessThanOrEqualTo(8));
    });

    test('a cashier gets customer-service words, not programming', () {
      final cashier = words.jobs.firstWhere((j) => j.code == '41-2011.00');
      expect(cashier.skills, isNot(contains('Programming')));
      expect(cashier.tasks.join(' '), contains('payment'));
    });
  });

  group('study lines', () {
    test(
      'only goals with practised topics, most practised first, counts capped',
      () {
        final lines = ResumeStudyLine.from([
          (key: 'a', title: 'CLEP College Algebra', practiced: 12, total: 60),
          (key: 'b', title: 'Excel basics', practiced: 0, total: 20),
          (key: 'c', title: 'No curriculum', practiced: 3, total: 0),
          (key: 'd', title: 'Google Sheets', practiced: 30, total: 25),
          (key: 'a', title: 'CLEP College Algebra', practiced: 12, total: 60),
          (key: 'e', title: '  ', practiced: 5, total: 9),
        ]);
        expect(lines.map((l) => l.key), ['d', 'a']);
        expect(lines.first.practiced, 25);
        expect(
          lines.last.text,
          'Studied CLEP College Algebra: 12 of 60 topics practiced',
        );
      },
    );

    test('never claims a pass, a certificate or mastery', () {
      final line = ResumeStudyLine.from([
        (key: 'a', title: 'CLEP College Algebra', practiced: 60, total: 60),
      ]).single;
      for (final word in [
        'pass',
        'certif',
        'master',
        'complet',
        'credential',
      ]) {
        expect(line.text.toLowerCase(), isNot(contains(word)), reason: word);
      }
    });

    test(
      'becomes an Education entry and is recognised once added, even edited',
      () {
        const line = ResumeStudyLine(
          key: 'a',
          title: 'Excel basics',
          practiced: 4,
          total: 20,
        );
        final e = line.toEducation();
        expect(e.institution, ResumeTexts.studyInstitution);
        expect(e.credential, line.text);
        expect(e.startDate, isEmpty);
        expect(line.isIn(const Resume()), isFalse);
        final r = Resume(
          education: [e.copyWith(credential: '${line.text}, weekly')],
        );
        expect(line.isIn(r), isTrue);
      },
    );
  });

  group('comparing with a job ad', () {
    const ad = '''
We are hiring a Cashier. Responsibilities: greet customers, handle cash
and card payments, restock shelves and keep the store clean. Customer
service experience preferred. Bilingual Spanish a plus. Must be able to
work weekends. Cash handling, inventory and customer service skills.''';

    test('splits the ad\'s main words by whether the résumé uses them', () {
      final c = JobAdComparison.compare(
        ad,
        'Greeted customers and handled payments at a school fundraiser. Kept the stand clean.',
      );
      expect(c.found, containsAll(['customers', 'payments', 'clean', 'greet']));
      expect(
        c.missing,
        containsAll(['cash', 'cashier', 'spanish', 'inventory']),
      );
    });

    test('skips common words and job-ad filler', () {
      final c = JobAdComparison.compare(ad, '');
      for (final filler in [
        'the',
        'and',
        'are',
        'must',
        'experience',
        'preferred',
        'skills',
        'work',
      ]) {
        expect(
          [...c.found, ...c.missing],
          isNot(contains(filler)),
          reason: filler,
        );
      }
    });

    test('the most frequent words come first and the list is capped', () {
      final c = JobAdComparison.compare(ad, '', limit: 3);
      expect(c.missing.length, 3);
      expect(c.missing.first, 'customers');
    });

    test('an empty ad gives nothing to compare', () {
      expect(JobAdComparison.compare('', 'anything').isEmpty, isTrue);
      expect(JobAdComparison.compare('the and 2025', 'x').isEmpty, isTrue);
    });
  });

  group('the switch', () {
    test('is off while the résumé builder is off', () {
      final container = ProviderContainer(
        overrides: [
          resumeBuilderEnabledProvider.overrideWithValue(false),
          siteFeatureSnapshotProvider.overrideWith(
            (ref) async => const {
              SiteFeatureKeys.learningResumeFromApp: SiteFeatureSetting(
                enabled: true,
                maturity: 'experimental',
                revision: 1,
              ),
            },
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(resumeFromAppEnabledProvider), isFalse);
    });

    test('fails closed with no switch snapshot', () {
      final container = ProviderContainer(
        overrides: [
          resumeBuilderEnabledProvider.overrideWithValue(true),
          siteFeatureSnapshotProvider.overrideWith(
            (ref) async => const <String, SiteFeatureSetting>{},
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(resumeFromAppEnabledProvider), isFalse);
    });

    test('study lines are empty while it is off', () async {
      final container = ProviderContainer(
        overrides: [resumeFromAppEnabledProvider.overrideWithValue(false)],
      );
      addTearDown(container.dispose);
      expect(await container.read(resumeStudyLinesProvider.future), isEmpty);
    });
  });
}
