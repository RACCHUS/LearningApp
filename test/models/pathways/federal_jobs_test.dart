import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pathways/federal_jobs.dart';
import 'package:learning_pwa/services/reminders/deadline_reminder_service.dart';

void main() {
  group('FederalJobsAnswer', () {
    test('keeps postings that link to usajobs.gov over https only', () {
      final answer = FederalJobsAnswer.fromJson({
        'total': 12,
        'jobs': [
          {
            'title': 'Registered Nurse',
            'organization': 'Veterans Health Administration',
            'location': 'Tampa, Florida',
            'closes_on': '2027-01-15',
            'url': 'https://www.usajobs.gov/GetJob/ViewDetails/123',
          },
          {'title': 'Phish', 'url': 'https://evil.example/job'},
          {'title': 'Plain', 'url': 'http://www.usajobs.gov/GetJob/ViewDetails/9'},
          'nonsense',
        ],
      }, 'Registered nurse');
      expect(answer.jobs.map((j) => j.title), ['Registered Nurse']);
      expect(answer.jobs.single.closesOn, DateTime(2027, 1, 15));
      expect(answer.total, 12);
      expect(answer.problem, isNull);
      expect(answer.searchUrl, 'https://www.usajobs.gov/search/results/?k=Registered%20nurse');
    });

    test('anything else is a link-only answer', () {
      final answer = FederalJobsAnswer.linkOnly('Electrician', 'not_configured');
      expect(answer.jobs, isEmpty);
      expect(answer.problem, 'not_configured');
      expect(answer.searchUrl, 'https://www.usajobs.gov/search/results/?k=Electrician');
      expect(FederalJobsAnswer.fromJson(null, 'Electrician').jobs, isEmpty);
    });

    test('words: closing date and count', () {
      expect(FederalJobsTexts.closes(DateTime(2027, 1, 15)), 'Closes Jan 15, 2027');
      expect(FederalJobsTexts.count(5, 37), 'Showing 5 of 37 open jobs.');
      expect(FederalJobsTexts.count(2, 2), '');
    });
  });

  group('DeadlineReminder', () {
    DeadlineReminder parse(Map<String, dynamic> extra) => DeadlineReminder.fromJson({
          'id': 'd1',
          'title': 'FAFSA',
          'due_on': '2027-05-15',
          'remind_days': [1, 7],
          'timezone': 'America/New_York',
          'next_fire_at': '2027-05-08T13:00:00+00:00',
          ...extra,
        });

    test('reads a row and says when it reminds you', () {
      final r = parse({});
      expect(r.dueOn, DateTime(2027, 5, 15));
      expect(r.remindDays, [1, 7]);
      expect(r.remindLabel, 'Reminds you 1 week before and 1 day before');
      expect(DeadlineReminder.dateLabel(r.dueOn), 'May 15, 2027');
      expect(r.finished, isFalse);
    });

    test('one day, and finished once nothing is left to send', () {
      final r = parse({'remind_days': [0], 'next_fire_at': null});
      expect(r.remindLabel, 'Reminds you on the day');
      expect(r.finished, isTrue);
    });
  });
}
