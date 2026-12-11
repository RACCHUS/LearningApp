import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/reminders/calendar_file.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 8, 30, 5);

  test('an all-day event with an alarm at 9 a.m. on each chosen day', () {
    final ics = CalendarFile.build(
        title: 'Federal FAFSA deadline', date: DateTime(2028, 6, 30), remindDays: [1, 7, 0], uid: 'u1', now: now);
    expect(ics, startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
    expect(ics, contains('DTSTART;VALUE=DATE:20280630\r\n'));
    expect(ics, contains('DTEND;VALUE=DATE:20280701\r\n'));
    expect(ics, contains('DTSTAMP:20261210T083005Z\r\n'));
    expect(ics, contains('SUMMARY:Federal FAFSA deadline\r\n'));
    expect(ics, isNot(contains('RRULE')));
    expect(RegExp('BEGIN:VALARM').allMatches(ics).length, 3);
    final triggers = RegExp(r'TRIGGER:(\S+)').allMatches(ics).map((m) => m.group(1)).toList();
    expect(triggers, ['-P6DT15H', '-PT15H', 'PT9H']);
    expect(ics.replaceAll('\r\n', ''), isNot(contains('\n')), reason: 'every line ends in CRLF');
  });

  test('a repeat becomes a yearly rule', () {
    final ics = CalendarFile.build(
        title: 'Renew: CNA', date: DateTime(2028, 3, 1), remindDays: [90], repeatMonths: 24, uid: 'u', now: now);
    expect(ics, contains('RRULE:FREQ=YEARLY;INTERVAL=2\r\n'));
    expect(ics, contains('TRIGGER:-P89DT15H\r\n'));
  });

  test('text is escaped and long lines are folded without splitting a character', () {
    expect(CalendarFile.escape('a,b;c\\d\ne'), r'a\,b\;c\\d\ne');
    final title = 'Renouvellement du permis d’infirmière, ${'é' * 60}';
    final ics = CalendarFile.build(title: title, date: DateTime(2028, 1, 1), remindDays: [7], uid: 'u', now: now);
    for (final line in ics.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
    }
    final unfolded = ics.replaceAll('\r\n ', '');
    expect(unfolded, contains('SUMMARY:${CalendarFile.escape(title)}\r\n'));
  });

  test('file names are short and safe', () {
    expect(CalendarFile.fileName('Renew: CNA licence!'), 'renew-cna-licence.ics');
    expect(CalendarFile.fileName('???'), 'date.ics');
  });
}
