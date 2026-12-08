import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/services/resume/resume_checks.dart';

void main() {
  group('Social Security number shape', () {
    for (final s in [
      '123-45-6789',
      '123 45 6789',
      '123456789',
      'SSN: 123-45-6789.',
    ]) {
      test(
        'warns for "$s"',
        () => expect(ResumeChecks.looksLikeSsn(s), isTrue),
      );
    }
    for (final s in [
      '555-010-2030', // a phone number
      '5550102030',
      '12345678', // eight digits
      '1234567890', // ten digits
      '123-456-789',
      '123-45 6789', // mixed separators
      'Order 2024-05 to 2025-01',
      '',
    ]) {
      test(
        'quiet for "$s"',
        () => expect(ResumeChecks.looksLikeSsn(s), isFalse),
      );
    }
  });

  test('dates follow JSON Resume', () {
    for (final ok in ['', '2024', '2024-05', '2024-05-31']) {
      expect(ResumeChecks.validDate(ok), isTrue, reason: ok);
    }
    for (final bad in ['May 2024', '2024-13', '24-05', '2024/05', '2024-5']) {
      expect(ResumeChecks.validDate(bad), isFalse, reason: bad);
    }
  });

  test('a finished résumé has nothing to fix', () {
    const r = Resume(
      name: 'Ana',
      email: 'ana@example.invalid',
      experience: [
        ResumeExperience(
          title: 'Cashier',
          organization: 'Shop',
          startDate: '2023-01',
          endDate: '2024-02',
        ),
      ],
    );
    expect(ResumeChecks.problems(r), isEmpty);
  });

  test('lists what to fix, in order', () {
    const r = Resume(
      summary: 'Call me on 123-45-6789',
      experience: [
        ResumeExperience(
          title: 'Cashier',
          startDate: '2024-05',
          endDate: '2023-01',
        ),
        ResumeExperience(),
      ],
      education: [ResumeEducation(institution: 'Tampa High', endDate: 'June')],
      certifications: [ResumeCertification(issuer: 'State')],
    );
    expect(ResumeChecks.problems(r), [
      ResumeTexts.checkName,
      ResumeTexts.checkContact,
      ResumeTexts.checkEntry(ResumeTexts.experience, 1),
      ResumeTexts.checkDateOrder(ResumeTexts.experience, 1),
      ResumeTexts.checkDateFormat(ResumeTexts.education, 1),
      ResumeTexts.checkEntry(ResumeTexts.certifications, 1),
      ResumeTexts.checkSsn,
    ]);
  });

  test('shows dates in words', () {
    expect(ResumeChecks.showDate('2024-05'), 'May 2024');
    expect(ResumeChecks.showDate('2024'), '2024');
    expect(ResumeChecks.showRange('2022-05', ''), 'May 2022 – Present');
    expect(ResumeChecks.showRange('2019', '2021'), '2019 – 2021');
    expect(ResumeChecks.showRange('', '2021-06'), 'Jun 2021');
    expect(ResumeChecks.showRange('', ''), '');
  });
}
