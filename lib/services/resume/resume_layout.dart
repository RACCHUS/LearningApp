import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/services/resume/resume_checks.dart';

/// The one résumé template (plan NS-3 §5.1), shared by every format so the
/// PDF, the Word file and the plain text say the same thing in the same
/// order: a single column, standard headings, real text, contact details in
/// the body. No tables, images, text boxes, headers or footers.
class ResumeLayout {
  ResumeLayout._(this.name, this.headline, this.sections);

  factory ResumeLayout.of(Resume r) {
    final contact = [
      r.email.trim(),
      r.phone.trim(),
      r.place,
      r.link.trim(),
    ].where((s) => s.isNotEmpty).join(' | ');

    String join(List<String> parts, String sep) =>
        parts.map((s) => s.trim()).where((s) => s.isNotEmpty).join(sep);

    final sections = <ResumeLayoutSection>[
      if (contact.isNotEmpty)
        ResumeLayoutSection(ResumeTexts.contact, [
          ResumeLayoutBlock(text: contact),
        ]),
      if (r.summary.trim().isNotEmpty)
        ResumeLayoutSection(ResumeTexts.summary, [
          ResumeLayoutBlock(text: r.summary.trim()),
        ]),
      if (r.experience.any((e) => !e.isEmpty))
        ResumeLayoutSection(ResumeTexts.experience, [
          for (final e in r.experience)
            if (!e.isEmpty)
              ResumeLayoutBlock(
                title: join([e.title, e.organization], ', '),
                detail: join([
                  e.location,
                  ResumeChecks.showRange(e.startDate, e.endDate),
                ], ' | '),
                bullets: [
                  for (final h in e.highlights)
                    if (h.trim().isNotEmpty) h.trim(),
                ],
              ),
        ]),
      if (r.education.any((e) => !e.isEmpty))
        ResumeLayoutSection(ResumeTexts.education, [
          for (final e in r.education)
            if (!e.isEmpty)
              if (join([e.credential, e.area], ', ') case final what
                  when what.isNotEmpty)
                ResumeLayoutBlock(
                  title: what,
                  detail: join([
                    e.institution,
                    ResumeChecks.showRange(e.startDate, e.endDate),
                  ], ' | '),
                )
              else
                ResumeLayoutBlock(
                  title: e.institution.trim(),
                  detail: ResumeChecks.showRange(e.startDate, e.endDate),
                ),
        ]),
      if (r.skills.any((s) => s.trim().isNotEmpty))
        ResumeLayoutSection(ResumeTexts.skills, [
          ResumeLayoutBlock(text: join(r.skills, ', ')),
        ]),
      if (r.certifications.any((c) => !c.isEmpty))
        ResumeLayoutSection(ResumeTexts.certifications, [
          for (final c in r.certifications)
            if (!c.isEmpty)
              ResumeLayoutBlock(
                title: c.name.trim(),
                detail: join([c.issuer, ResumeChecks.showDate(c.date)], ' | '),
              ),
        ]),
    ];
    return ResumeLayout._(r.name.trim(), r.headline.trim(), sections);
  }

  final String name;
  final String headline;
  final List<ResumeLayoutSection> sections;

  /// For application forms that want pasted text.
  String toPlainText() {
    final out = StringBuffer();
    if (name.isNotEmpty) out.writeln(name);
    if (headline.isNotEmpty) out.writeln(headline);
    for (final s in sections) {
      if (out.isNotEmpty) out.writeln();
      out.writeln(s.heading.toUpperCase());
      for (final (i, b) in s.blocks.indexed) {
        if (i > 0 && (b.title.isNotEmpty || b.bullets.isNotEmpty)) {
          out.writeln();
        }
        if (b.title.isNotEmpty) out.writeln(b.title);
        if (b.detail.isNotEmpty) out.writeln(b.detail);
        if (b.text.isNotEmpty) out.writeln(b.text);
        for (final line in b.bullets) {
          out.writeln('- $line');
        }
      }
    }
    return out.toString().trimRight();
  }

  /// A safe file name: "Ana Diaz resume.pdf", or "resume.pdf" without a name.
  String fileName(String extension) {
    final base = name
        .replaceAll(RegExp(r'[^A-Za-z0-9À-ɏ .\-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final short = base.length > 60 ? base.substring(0, 60).trim() : base;
    return '${short.isEmpty ? '' : '$short '}resume.$extension';
  }
}

class ResumeLayoutSection {
  const ResumeLayoutSection(this.heading, this.blocks);

  final String heading;
  final List<ResumeLayoutBlock> blocks;
}

/// One entry: a bold title line, a detail line (place and dates), a
/// paragraph, and bullet points. Any part may be empty.
class ResumeLayoutBlock {
  const ResumeLayoutBlock({
    this.title = '',
    this.detail = '',
    this.text = '',
    this.bullets = const [],
  });

  final String title;
  final String detail;
  final String text;
  final List<String> bullets;
}
