import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/people/person_summary_screen.dart';

import '../../support/fake_people_server.dart';

const _family = 'aaaaaaaa-0000-4000-8000-000000000001';
const _ben = 'bbbbbbbb-0000-4000-8000-000000000003';
const _fractions = 'dddddddd-0000-4000-8000-000000000001';
const _course = 'cccccccc-0000-4000-8000-000000000001';

Map<String, dynamic> _summary({
  String scope = 'all',
  List<Map<String, dynamic>> missed = const [],
}) =>
    {
      'display_name': 'Ben',
      'scope': scope,
      'courses': [
        if (scope == 'courses')
          {'root_type': 'course', 'root_id': _course, 'title': 'College Algebra'},
      ],
      'activity': {
        'last_studied_at': DateTime.now().toUtc().toIso8601String(),
        'days_last_7': 3,
      },
      'assignments': [
        {
          'id': 'a1',
          'group_id': _family,
          'from_name': 'Sam',
          'item_kind': 'course',
          'item_id': _course,
          'title': 'College Algebra',
          'note': 'For your test on Friday',
          'status': 'started',
          'mine': true,
        },
      ],
      'missed_concepts': missed,
      'notes': [],
    };

void main() {
  Future<FakePeopleServer> open(
    WidgetTester tester,
    Map<String, Object? Function(Map<String, dynamic>?)> answers,
  ) async {
    final server = FakePeopleServer(answers);
    await tester.pumpWidget(peopleApp(
      peopleOverrides(server),
      const PersonSummaryScreen(groupId: _family, learnerId: _ben),
    ));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('shows activity, suggestions and what keeps being missed first',
      (tester) async {
    final server = await open(tester, {
      'get_manager_learner_summary': (_) => _summary(missed: [
            {'concept_id': _fractions, 'name': 'Adding fractions', 'missed_last_30_days': 4},
          ]),
    });
    expect(find.text('Manager mode: Ben'), findsOneWidget);
    expect(find.text('Last studied: Today'), findsOneWidget);
    expect(find.text('Studied on 3 days in the last 7'), findsOneWidget);
    expect(find.text('College Algebra'), findsOneWidget);
    expect(find.textContaining('Started · from you'), findsOneWidget);
    expect(find.text('Adding fractions'), findsOneWidget);
    expect(find.text('Missed 4 times in the last 30 days'), findsOneWidget);
    expect(server.paramsOf('get_manager_learner_summary'),
        [{'p_group': _family, 'p_learner': _ben}]);
    // Questions load only when a topic is opened.
    expect(server.paramsOf('get_manager_concept_questions'), isEmpty);
  });

  testWidgets('opening a topic shows its questions, never answers', (tester) async {
    final server = await open(tester, {
      'get_manager_learner_summary': (_) => _summary(missed: [
            {'concept_id': _fractions, 'name': 'Adding fractions', 'missed_last_30_days': 1},
          ]),
      'get_manager_concept_questions': (_) => [
            {'kind': 'question', 'prompt': 'What is 1/2 + 1/3?'},
          ],
    });
    expect(find.text('Missed once in the last 30 days'), findsOneWidget);
    await tester.tap(find.text('Adding fractions'));
    await tester.pumpAndSettle();
    expect(find.text('• What is 1/2 + 1/3?'), findsOneWidget);
    expect(server.paramsOf('get_manager_concept_questions'), [
      {'p_group': _family, 'p_learner': _ben, 'p_concept': _fractions},
    ]);
  });

  testWidgets('names what is shared when it is not everything', (tester) async {
    await open(tester, {
      'get_manager_learner_summary': (_) => _summary(scope: 'courses'),
    });
    expect(find.text('Ben shares: College Algebra.'), findsOneWidget);
    expect(find.text('Nothing stands out right now.'), findsOneWidget);
  });

  testWidgets('says so when the person no longer shares', (tester) async {
    await open(tester, {
      'get_manager_learner_summary': FakePeopleServer.refuse('not_shared'),
    });
    expect(find.byKey(const ValueKey('person-summary-refused')), findsOneWidget);
    expect(find.text("This person isn't sharing their progress with you here."),
        findsOneWidget);
  });

  testWidgets('asks nothing of the server while the switch is off', (tester) async {
    final server = FakePeopleServer();
    await tester.pumpWidget(peopleApp(
      peopleOverrides(server, enabled: false),
      const PersonSummaryScreen(groupId: _family, learnerId: _ben),
    ));
    await tester.pumpAndSettle();
    expect(find.text("People isn't available right now."), findsOneWidget);
    expect(server.calls, isEmpty);
  });

  testWidgets('a guest sees the sign-in note and the server is not asked',
      (tester) async {
    final server = FakePeopleServer();
    await tester.pumpWidget(peopleApp(
      peopleOverrides(server, hasAccount: false),
      const PersonSummaryScreen(groupId: _family, learnerId: _ben),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('people-sign-in')), findsOneWidget);
    expect(server.calls, isEmpty);
  });

  testWidgets('suggesting sends the item, the why and the date', (tester) async {
    final server = await open(tester, {
      'get_manager_learner_summary': (_) => _summary(scope: 'courses'),
      'create_manager_assignment': (_) => {'assignment_id': 'a2'},
    });
    await tester.tap(find.byKey(const ValueKey('person-suggest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('people-suggest-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('College Algebra').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('people-suggest-note')), 'For your test');
    await tester.tap(find.text('Suggest'));
    await tester.pumpAndSettle();
    expect(server.paramsOf('create_manager_assignment'), [
      {
        'p_group': _family,
        'p_learner': _ben,
        'p_item_kind': 'course',
        'p_item_id': _course,
        'p_note': 'For your test',
        'p_due_on': null,
      },
    ]);
    // The summary reloads to show it.
    expect(server.paramsOf('get_manager_learner_summary'), hasLength(2));
  });

  testWidgets('a suggestion the server refuses says why', (tester) async {
    await open(tester, {
      'get_manager_learner_summary': (_) => _summary(scope: 'courses'),
      'create_manager_assignment': FakePeopleServer.refuse('item_not_available'),
    });
    await tester.tap(find.byKey(const ValueKey('person-suggest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('people-suggest-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('College Algebra').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suggest'));
    await tester.pumpAndSettle();
    expect(find.textContaining("That can't be suggested"), findsOneWidget);
  });

  testWidgets('a note is sent, and an empty one is not', (tester) async {
    final server = await open(tester, {
      'get_manager_learner_summary': (_) => _summary(),
      'add_manager_note': (_) => {'note_id': 'n1'},
    });
    await tester.tap(find.byKey(const ValueKey('person-note')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Write a few words first.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('people-note-body')), 'Well done this week');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(server.paramsOf('add_manager_note'), [
      {'p_group': _family, 'p_learner': _ben, 'p_body': 'Well done this week', 'p_assignment': null},
    ]);
  });

  testWidgets('my own suggestion can be withdrawn', (tester) async {
    final server = await open(tester, {
      'get_manager_learner_summary': (_) => _summary(),
    });
    await tester.tap(find.byKey(const ValueKey('person-withdraw-a1')));
    await tester.pumpAndSettle();
    expect(server.paramsOf('withdraw_manager_assignment'), [
      {'p_assignment': 'a1'},
    ]);
  });
}
