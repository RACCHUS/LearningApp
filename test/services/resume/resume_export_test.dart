import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/services/resume/resume_export.dart';
import 'package:learning_pwa/services/resume/resume_layout.dart';

const _resume = Resume(
  name: 'Ana Díaz',
  headline: 'Bookkeeper',
  email: 'ana@example.invalid',
  phone: '555-010-2030',
  city: 'Tampa',
  region: 'FL',
  summary: 'Careful with numbers & people <always>.',
  experience: [
    ResumeExperience(
      title: 'Cashier',
      organization: 'Corner Shop',
      startDate: '2023-06',
      highlights: ['Closed the till alone', '', 'Trained 2 new staff'],
    ),
  ],
  education: [
    ResumeEducation(
      institution: 'Tampa High',
      credential: 'High school diploma',
      endDate: '2023',
    ),
    ResumeEducation(institution: 'Night school'),
  ],
  skills: ['Excel', ' ', 'Customer service'],
  certifications: [
    ResumeCertification(
      name: 'Food Handler',
      issuer: 'State of Florida',
      date: '2024-01',
    ),
  ],
);

Resume _long(int jobs) => Resume(
  name: 'Long',
  email: 'l@example.invalid',
  experience: [
    for (var i = 0; i < jobs; i++)
      ResumeExperience(
        title: 'Job $i',
        organization: 'Employer $i',
        startDate: '2020-01',
        highlights: [
          for (var k = 0; k < 6; k++)
            'Did a long and useful thing number $k that took several words to describe well.',
        ],
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('plain text: standard headings in order, contact in the body', () {
    expect(
      ResumeLayout.of(_resume).toPlainText(),
      '''
Ana Díaz
Bookkeeper

CONTACT
ana@example.invalid | 555-010-2030 | Tampa, FL

SUMMARY
Careful with numbers & people <always>.

EXPERIENCE
Cashier, Corner Shop
Jun 2023 – Present
- Closed the till alone
- Trained 2 new staff

EDUCATION
High school diploma
Tampa High | 2023

Night school

SKILLS
Excel, Customer service

CERTIFICATIONS AND LICENCES
Food Handler
State of Florida | Jan 2024'''
          .replaceAll('\r\n', '\n'),
    );
  });

  test('file names are safe and say what they are', () {
    expect(ResumeLayout.of(_resume).fileName('pdf'), 'Ana Díaz resume.pdf');
    expect(
      ResumeLayout.of(const Resume(name: 'a/b:c*?')).fileName('docx'),
      'abc resume.docx',
    );
    expect(ResumeLayout.of(const Resume()).fileName('json'), 'resume.json');
  });

  group('Word', () {
    final zip = ZipDecoder().decodeBytes(ResumeExport.docx(_resume));
    String part(String name) =>
        utf8.decode(zip.findFile(name)!.content as List<int>);

    test('has the parts Word needs', () {
      expect(
        zip.files.map((f) => f.name),
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'word/document.xml',
          'word/_rels/document.xml.rels',
          'word/styles.xml',
          'docProps/core.xml',
        ]),
      );
    });

    test('real text, Title and Heading 1 styles, escaped', () {
      final doc = part('word/document.xml');
      expect(
        doc,
        contains(
          '<w:pStyle w:val="Title"/></w:pPr><w:r><w:t xml:space="preserve">Ana Díaz</w:t>',
        ),
      );
      for (final h in [
        'Contact',
        'Summary',
        'Experience',
        'Education',
        'Skills',
        'Certifications and licences',
      ]) {
        expect(
          doc,
          contains(
            '<w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t xml:space="preserve">$h</w:t>',
          ),
        );
      }
      expect(doc, contains('numbers &amp; people &lt;always&gt;.'));
      expect(doc, contains('• Trained 2 new staff'));
    });

    test('nothing hiring software stumbles on', () {
      final doc = part('word/document.xml');
      for (final bad in [
        '<w:tbl', // tables
        '<w:drawing', // images
        '<w:pict',
        '<w:txbxContent', // text boxes
        'headerReference', // contact details in a page header
        'footerReference',
        '<w:cols w:num',
      ]) {
        expect(doc, isNot(contains(bad)), reason: bad);
      }
      expect(zip.files.any((f) => f.name.startsWith('word/media')), isFalse);
    });

    test('drops characters XML cannot hold', () {
      final zip = ZipDecoder().decodeBytes(
        ResumeExport.docx(const Resume(name: 'A\u0001B')),
      );
      expect(
        utf8.decode(zip.findFile('word/document.xml')!.content as List<int>),
        contains('>AB<'),
      );
    });
  });

  test('backup is JSON Resume', () {
    final j = jsonDecode(utf8.decode(ResumeExport.json(_resume)));
    expect(j['basics']['name'], 'Ana Díaz');
    expect(Resume.fromJsonResume(j).resume.experience.single.highlights, [
      'Closed the till alone',
      'Trained 2 new staff',
    ]);
  });

  group('PDF', () {
    test('is a PDF with the embedded font', () async {
      final bytes = await ResumeExport().pdf(_resume);
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      final text = latin1.decode(bytes);
      expect(text, contains('Inter'));
      expect(text, isNot(contains('/Subtype /Image')));
    });

    test('counts pages for the federal two-page limit', () async {
      final export = ResumeExport();
      expect(await export.pdfPageCount(_resume), 1);
      expect(await export.pdfPageCount(_long(14)), greaterThan(2));
    });
  });
}
