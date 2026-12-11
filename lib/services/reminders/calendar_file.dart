import 'dart:convert';
import 'dart:typed_data';

import '../../models/reminders/date_tools_texts.dart';
import '../resume/resume_files.dart';

/// An iCalendar (RFC 5545) file for one all-day date, made on the device and
/// saved as a download (`learning.date_tools`). Nothing is sent anywhere.
/// Alarms are at 9 a.m. on each chosen day before the date, in the
/// calendar's own time zone (the date is a floating all-day event).
class CalendarFile {
  static String build({
    required String title,
    required DateTime date,
    required List<int> remindDays,
    int? repeatMonths,
    required String uid,
    required DateTime now,
  }) {
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
    String stamp(DateTime d) {
      final u = d.toUtc();
      String two(int v) => v.toString().padLeft(2, '0');
      return '${day(u)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
    }

    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//LearningApp//Dates to remember//EN',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'BEGIN:VEVENT',
      'UID:${escape(uid)}',
      'DTSTAMP:${stamp(now)}',
      'DTSTART;VALUE=DATE:${day(start)}',
      'DTEND;VALUE=DATE:${day(DateTime(end.year, end.month, end.day))}',
      'SUMMARY:${escape(title)}',
      'DESCRIPTION:${escape(DateToolsTexts.calendarDescription)}',
      'TRANSP:TRANSPARENT',
      if (repeatMonths != null && repeatMonths % 12 == 0 && repeatMonths > 0)
        'RRULE:FREQ=YEARLY;INTERVAL=${repeatMonths ~/ 12}',
      for (final d in ({...remindDays}.toList()..sort((a, b) => b.compareTo(a)))) ...[
        'BEGIN:VALARM',
        'ACTION:DISPLAY',
        'DESCRIPTION:${escape(title)}',
        'TRIGGER:${trigger(d)}',
        'END:VALARM',
      ],
      'END:VEVENT',
      'END:VCALENDAR',
    ];
    return '${lines.map(fold).join('\r\n')}\r\n';
  }

  /// 9 a.m. [daysBefore] days before an all-day event that starts at midnight.
  static String trigger(int daysBefore) {
    if (daysBefore <= 0) return 'PT9H';
    final days = daysBefore - 1;
    return days == 0 ? '-PT15H' : '-P${days}DT15H';
  }

  static String escape(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll(RegExp(r'\r\n|\r|\n'), r'\n');

  /// Lines longer than 75 octets continue on the next line after a space,
  /// never splitting a character.
  static String fold(String line) {
    if (utf8.encode(line).length <= 75) return line;
    final out = StringBuffer();
    var used = 0;
    var limit = 75;
    for (final rune in line.runes) {
      final ch = String.fromCharCode(rune);
      final size = utf8.encode(ch).length;
      if (used + size > limit) {
        out.write('\r\n ');
        used = 0;
        limit = 74;
      }
      out.write(ch);
      used += size;
    }
    return out.toString();
  }

  static String fileName(String title) {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final base = slug.isEmpty ? 'date' : (slug.length > 40 ? slug.substring(0, 40) : slug);
    return '$base.ics';
  }

  /// Saves the file as a download. False if the browser refused.
  static Future<bool> save(
    ResumeFiles files, {
    required String title,
    required DateTime date,
    required List<int> remindDays,
    int? repeatMonths,
  }) {
    final now = DateTime.now();
    final text = build(
      title: title,
      date: date,
      remindDays: remindDays,
      repeatMonths: repeatMonths,
      uid: '${now.microsecondsSinceEpoch}-${title.hashCode.toUnsigned(32)}@learningapp',
      now: now,
    );
    return files.download(Uint8List.fromList(utf8.encode(text)), fileName(title), 'text/calendar');
  }
}
