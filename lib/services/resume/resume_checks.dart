import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';

/// Short checks before a résumé is sent (plan NS-3 §5.1): contact details
/// present, no half-filled entries, dates consistent, nothing shaped like a
/// Social Security number. Spelling is left to the browser's spellcheck.
abstract final class ResumeChecks {
  /// Nine digits shaped like a US Social Security number: 123-45-6789,
  /// 123 45 6789 or 123456789, not part of a longer number. A ten-digit
  /// phone number does not match.
  static final _ssn = RegExp(r'(?<![\d-])\d{3}([- ]?)\d{2}\1\d{4}(?![\d-])');

  static bool looksLikeSsn(String text) => _ssn.hasMatch(text);

  /// YYYY, YYYY-MM or YYYY-MM-DD, as JSON Resume expects.
  static final _date = RegExp(
    r'^[12]\d{3}(-(0[1-9]|1[0-2])(-(0[1-9]|[12]\d|3[01]))?)?$',
  );

  static bool validDate(String value) =>
      value.trim().isEmpty || _date.hasMatch(value.trim());

  /// Every text the learner typed, for the number check.
  static Iterable<String> _allText(Resume r) sync* {
    yield* [
      r.name,
      r.headline,
      r.email,
      r.phone,
      r.city,
      r.region,
      r.link,
      r.summary,
    ];
    for (final e in r.experience) {
      yield* [e.title, e.organization, e.location, ...e.highlights];
    }
    for (final e in r.education) {
      yield* [e.institution, e.credential, e.area];
    }
    yield* r.skills;
    for (final c in r.certifications) {
      yield* [c.name, c.issuer];
    }
  }

  /// What to fix, in the order it appears. Empty when nothing needs fixing.
  static List<String> problems(Resume r) {
    final out = <String>[];
    if (r.name.trim().isEmpty) out.add(ResumeTexts.checkName);
    if (r.email.trim().isEmpty && r.phone.trim().isEmpty) {
      out.add(ResumeTexts.checkContact);
    }

    void dates(String section, int n, String start, String end) {
      if (!validDate(start) || !validDate(end)) {
        out.add(ResumeTexts.checkDateFormat(section, n));
      } else if (start.trim().isNotEmpty &&
          end.trim().isNotEmpty &&
          start.trim().compareTo(end.trim()) > 0) {
        out.add(ResumeTexts.checkDateOrder(section, n));
      }
    }

    for (var i = 0; i < r.experience.length; i++) {
      final e = r.experience[i];
      if (e.isEmpty) continue;
      if (e.title.trim().isEmpty || e.organization.trim().isEmpty) {
        out.add(ResumeTexts.checkEntry(ResumeTexts.experience, i + 1));
      }
      dates(ResumeTexts.experience, i + 1, e.startDate, e.endDate);
    }
    for (var i = 0; i < r.education.length; i++) {
      final e = r.education[i];
      if (e.isEmpty) continue;
      if (e.institution.trim().isEmpty) {
        out.add(ResumeTexts.checkEntry(ResumeTexts.education, i + 1));
      }
      dates(ResumeTexts.education, i + 1, e.startDate, e.endDate);
    }
    for (var i = 0; i < r.certifications.length; i++) {
      final c = r.certifications[i];
      if (c.isEmpty) continue;
      if (c.name.trim().isEmpty) {
        out.add(ResumeTexts.checkEntry(ResumeTexts.certifications, i + 1));
      }
      if (!validDate(c.date)) {
        out.add(ResumeTexts.checkDateFormat(ResumeTexts.certifications, i + 1));
      }
    }
    if (_allText(r).any(looksLikeSsn)) out.add(ResumeTexts.checkSsn);
    return out;
  }

  /// "2024-05" → "May 2024"; anything else is shown as typed.
  static String showDate(String value) {
    final v = value.trim();
    final m = RegExp(r'^(\d{4})-(\d{2})').firstMatch(v);
    if (m == null) return v;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = int.parse(m.group(2)!);
    if (month < 1 || month > 12) return v;
    return '${months[month - 1]} ${m.group(1)}';
  }

  /// "May 2022 – Present", "2019 – 2021", or "" when neither is set.
  static String showRange(String start, String end, {bool current = true}) {
    final s = showDate(start);
    final e = showDate(end);
    if (s.isEmpty && e.isEmpty) return '';
    if (s.isEmpty) return e;
    return '$s – ${e.isEmpty ? (current ? ResumeTexts.present : '') : e}'
        .trim()
        .replaceAll(RegExp(r' –$'), '');
  }
}
