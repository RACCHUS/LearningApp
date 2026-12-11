import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';

void main() {
  group('needs', () {
    test('a job is one need from its O*NET or SOC code', () {
      final onet = GoalNeed.job('29-1141.00', 'Registered Nurses', path: 'p');
      final soc = GoalNeed.job('29-1141', 'Registered Nurses', path: 'p');
      expect(onet.normalizedKey, '29-1141');
      expect(onet.id, soc.id);
      expect(
        GoalNeed.job('29-1141.01', 'Acute Care Nurses', path: 'p').id,
        'job:29-1141.01',
      );
    });

    test('tiles are one need in any order; search words in lower case', () {
      expect(
        GoalNeed.answer(['cooking', 'baking'], 'x', path: 'p').id,
        GoalNeed.answer(['baking', 'cooking'], 'x', path: 'p').id,
      );
      expect(
        GoalNeed.search('  Dog   Grooming ', path: 'p').id,
        'search:dog grooming',
      );
    });

    test('words are trimmed and cut to 120 characters; links are not sent', () {
      final long = GoalNeed.search('a' * 200, path: 'p');
      expect(long.words.length, goalRequestMaxWords);
      expect(GoalNeed.search('see https://x.org', path: 'p').sendable, isFalse);
      expect(GoalNeed.search('www.example.org', path: 'p').sendable, isFalse);
      expect(GoalNeed.search('   ', path: 'p').sendable, isFalse);
      expect(GoalNeed.search('knitting', path: 'p').sendable, isTrue);
    });

    test('the path joins where it came from and stops at 200 characters', () {
      expect(
        goalRequestPath(['job page', 'Registered Nurses', null, '  ']),
        'job page → Registered Nurses',
      );
      expect(goalRequestPath(['x' * 300]).length, goalRequestMaxPath);
    });
  });

  group('the plan card need', () {
    test('a goal comes first, then a job, then tiles, then search words', () {
      expect(
        planCardNeed(
          goalId: 'g1',
          goalTitle: 'NCLEX-RN',
          jobCode: '29-1141.00',
          jobTitle: 'Registered Nurses',
        )!.kind,
        GoalNeedKind.goal,
      );
      final job = planCardNeed(
        jobCode: '29-1141.00',
        jobTitle: 'Registered Nurses',
        tileIds: ['caring'],
        tilesLabel: 'Caring',
        purpose: 'To get a licence',
      )!;
      expect(job.kind, GoalNeedKind.job);
      expect(
        job.path,
        'Help me figure it out → job → Registered Nurses → To get a licence',
      );
      expect(
        planCardNeed(tileIds: ['caring'], tilesLabel: 'Caring')!.kind,
        GoalNeedKind.answer,
      );
      expect(
        planCardNeed(searchWords: 'beekeeping')!.path,
        'Help me figure it out → search → beekeeping',
      );
    });

    test('nothing to ask for without words, or with a pasted link', () {
      expect(planCardNeed(), isNull);
      expect(planCardNeed(searchWords: 'http://x.org'), isNull);
    });
  });

  group('report-back', () {
    MyGoalRequest req(String outcome, {List made = const []}) =>
        MyGoalRequest.fromJson({
          'request_id': 'r1',
          'words': 'Registered Nurses',
          'path': 'job page → Registered Nurses',
          'asked_at': '2026-12-10T10:00:00Z',
          'outcome': outcome,
          'outcome_at': '2026-12-11T10:00:00Z',
          'made': made,
        });

    test('fixed outcomes, and what was made', () {
      expect(req('open').status, GoalRequestStatus.open);
      expect(req('declined').status.line, "We can't add it for now.");
      final made = req(
        'made',
        made: [
          {'kind': 'goal', 'ref': 'g9', 'title': 'Nursing basics'},
          {'kind': 'unknown', 'ref': 'x'},
        ],
      );
      expect(made.made.single.route, '/target/g9');
      expect(made.tellKey, 'r1:made');
    });

    test('the one-time message', () {
      expect(goalRequestReportBackMessage(const []), isNull);
      expect(
        goalRequestReportBackMessage([req('made')]),
        'You asked us to add "Registered Nurses". It\'s here now.',
      );
      expect(
        goalRequestReportBackMessage([req('made'), req('made')]),
        '2 things you asked for are here now.',
      );
    });
  });

  test('the research observation passes the research file rules', () {
    final n = GoalNeedReview.fromJson({
      'id': 'n1',
      'need_kind': 'job',
      'need_key': '29-1141',
      'label': "Nurses' aides",
      'last_path': 'job page',
      'status': 'open',
      'request_count': 7,
      'accounts': 3,
      'visitor_requests': 4,
      'last_30_days': 5,
      'first_asked_at': '2026-12-01T10:00:00Z',
      'last_asked_at': '2026-12-09T10:00:00Z',
      'paths': ['job page → Nurses'],
      'links': [],
    });
    expect(n.askers, 7);
    final yaml = goalNeedResearchObservation(
      n,
      today: DateTime(2026, 12, 10),
      sourceLocator: 'https://learningapp.org/admin/goal-requests',
    );
    expect(yaml, contains('- evidence_class: internal_demand'));
    expect(
      yaml,
      contains(
        "  metric: '\"Ask us to add this\" requests for Nurses'' aides'",
      ),
    );
    expect(yaml, contains('  value: 7'));
    expect(yaml, contains('  period: 2026-12-01 to 2026-12-10'));
    expect(yaml, contains("  checked_on: '2026-12-10'"));
    expect(yaml, contains('  source_locator: https://'));
    expect(yaml, contains('From 3 accounts and 4 visitor requests'));
  });
}
