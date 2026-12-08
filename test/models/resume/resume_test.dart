import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/resume/resume.dart';

const _full = Resume(
  name: 'Ana Díaz',
  headline: 'Bookkeeper',
  email: 'ana@example.invalid',
  phone: '555-010-2030',
  city: 'Tampa',
  region: 'FL',
  link: 'https://example.invalid/ana',
  summary: 'Careful with numbers.',
  experience: [
    ResumeExperience(
      title: 'Cashier',
      organization: 'Corner Shop',
      location: 'Tampa, FL',
      startDate: '2023-06',
      highlights: ['Closed the till alone', 'Trained 2 new staff'],
    ),
  ],
  education: [
    ResumeEducation(
      institution: 'Tampa High',
      credential: 'High school diploma',
      endDate: '2023',
    ),
  ],
  skills: ['Excel', 'Customer service'],
  certifications: [
    ResumeCertification(
      name: 'Food Handler',
      issuer: 'State of Florida',
      date: '2024-01',
    ),
  ],
  federalJob: true,
);

void main() {
  group('JSON Resume', () {
    test('round-trips every field the builder offers', () {
      final json = jsonDecode(jsonEncode(_full.toJsonResume()));
      final back = Resume.fromJsonResume(json, federalJob: true);
      expect(back.resume, _full);
      expect(back.skipped, isEmpty);
    });

    test('writes the standard schema names and the release', () {
      final j = _full.toJsonResume(now: DateTime.utc(2026, 12, 8, 9));
      expect(j[r'$schema'], contains('resume-schema/v1.2.1/schema.json'));
      expect(j['basics']['label'], 'Bookkeeper');
      expect(j['basics']['location'], {'city': 'Tampa', 'region': 'FL'});
      expect(j['work'][0]['name'], 'Corner Shop');
      expect(j['work'][0]['position'], 'Cashier');
      expect(j['education'][0]['studyType'], 'High school diploma');
      expect(j['skills'], [
        {'name': 'Excel'},
        {'name': 'Customer service'},
      ]);
      expect(j['certificates'][0]['issuer'], 'State of Florida');
      expect(j['meta'], {
        'version': 'v1.2.1',
        'lastModified': '2026-12-08T09:00:00',
      });
    });

    test('leaves empty values and entries out', () {
      const r = Resume(name: 'A', experience: [ResumeExperience()]);
      final j = r.toJsonResume();
      expect(j['basics'], {'name': 'A'});
      expect(j.containsKey('work'), isFalse);
      expect(j.containsKey('education'), isFalse);
    });

    test('never exports a federal flag or anything not typed', () {
      final text = jsonEncode(_full.toJsonResume());
      expect(text, isNot(contains('federal')));
      expect(text, isNot(contains('image')));
    });

    test('reports parts it does not keep, and keeps volunteer work', () {
      final read = Resume.fromJsonResume({
        'basics': {
          'name': 'B',
          'image': 'https://example.invalid/me.jpg',
          'location': {'address': '1 Main St', 'city': 'Ocala'},
          'profiles': [
            {'network': 'X'},
          ],
        },
        'volunteer': [
          {
            'organization': 'Food bank',
            'position': 'Helper',
            'summary': 'Sorted cans',
          },
        ],
        'skills': [
          {
            'name': 'Cooking',
            'keywords': ['Baking', 'Cooking'],
          },
        ],
        'awards': [
          {'title': 'Best'},
        ],
      });
      expect(
        read.skipped,
        containsAll(['photo', 'street address', 'profiles', 'awards']),
      );
      expect(read.resume.city, 'Ocala');
      expect(read.resume.experience.single.organization, 'Food bank');
      expect(read.resume.experience.single.highlights, ['Sorted cans']);
      expect(read.resume.skills, ['Cooking', 'Baking']);
    });

    test('refuses something that is not a JSON Resume', () {
      expect(() => Resume.fromJsonResume([1, 2]), throwsFormatException);
      expect(
        () => Resume.fromJsonResume({'hello': 'world'}),
        throwsFormatException,
      );
    });
  });

  test('stored form keeps the federal option', () {
    final stored = jsonDecode(jsonEncode(_full.toStored()));
    expect(Resume.fromStored(stored), _full);
    expect(
      Resume.fromStored(
        jsonDecode(jsonEncode(_full.copyWith(federalJob: false).toStored())),
      ).federalJob,
      isFalse,
    );
  });

  test('isEmpty ignores blank entries and spaces', () {
    expect(const Resume().isEmpty, isTrue);
    expect(
      const Resume(
        name: '  ',
        experience: [ResumeExperience()],
        skills: [''],
      ).isEmpty,
      isTrue,
    );
    expect(const Resume(skills: ['Excel']).isEmpty, isFalse);
  });
}
