import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pathways/pathway_directory.dart';
import 'package:learning_pwa/models/readiness/readiness_checklist.dart';
import 'package:learning_pwa/models/reminders/content_date.dart';
import 'package:learning_pwa/widgets/put_to_use/learned_items_card.dart';

void main() {
  test('keeps up to three well-formed dates and drops the rest', () {
    final dates = ContentDate.listFrom([
      {'title': 'Federal FAFSA deadline', 'date': '2028-06-30'},
      {'title': 'x', 'date': '2028-06-30'},
      {'title': 'Bad day', 'date': '30 June 2028'},
      {'title': 'Not a map'},
      'nope',
      {'title': 'Second', 'date': '2027-05-15'},
      {'title': 'Third', 'date': '2027-08-31'},
      {'title': 'Fourth', 'date': '2027-09-01'},
    ]);
    expect([for (final d in dates) d.title], ['Federal FAFSA deadline', 'Second', 'Third']);
    expect(dates.first.date, DateTime(2028, 6, 30));
    expect(ContentDate.listFrom(null), isEmpty);
  });

  test('a date is ahead through its own day', () {
    final d = ContentDate(title: 'Deadline', date: DateTime(2027, 5, 15));
    expect(d.isAhead(DateTime(2027, 5, 15, 23, 59)), isTrue);
    expect(d.isAhead(DateTime(2027, 5, 16)), isFalse);
  });

  test('directory entries and checklist items read their dates', () {
    final entry = PathwayEntry.fromJson({
      'id': 'florida-fafsa-deadline', 'title': 'Florida', 'text': 'Text',
      'dates': [{'title': 'Florida FAFSA deadline', 'date': '2027-05-15'}],
    })!;
    expect(entry.dates.single.date, DateTime(2027, 5, 15));
    final item = ReadinessChecklistItem.fromJson({
      'id': 'deadlines', 'text': 'Write down the deadlines',
      'dates': [{'title': 'Federal FAFSA deadline', 'date': '2028-06-30'}],
    });
    expect(item.dates.single.title, 'Federal FAFSA deadline');
    expect(ReadinessChecklistItem.fromJson({'id': 'a', 'text': 'No dates'}).dates, isEmpty);
  });

  test('a renewal guess is two years on, moved ahead of today', () {
    final now = DateTime(2026, 12, 10);
    expect(renewalGuess(null, now), isNull);
    expect(renewalGuess(DateTime(2026, 3, 1), now), DateTime(2028, 3, 1));
    expect(renewalGuess(DateTime(2020, 3, 1), now), DateTime(2028, 3, 1));
    expect(renewalGuess(DateTime(2024, 12, 10), now), DateTime(2026, 12, 10));
  });
}
