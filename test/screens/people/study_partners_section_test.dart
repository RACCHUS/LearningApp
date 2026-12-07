import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/governance/moderation_report.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/study_partner_models.dart';
import 'package:learning_pwa/providers/study_partners_provider.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/services/people/study_partner_service.dart';
import 'package:learning_pwa/widgets/people/study_partners_section.dart';

import '../../support/fake_people_server.dart';

const _goal = 'dddddddd-0000-4000-8000-000000000001';
const _course = 'dddddddd-0000-4000-8000-000000000002';
const _lesson = 'dddddddd-0000-4000-8000-000000000003';
const _pairing = 'eeeeeeee-0000-4000-8000-000000000001';

Map<String, dynamic> _request(String state, {Map<String, dynamic>? pairing}) =>
    {
      'root_type': 'target',
      'root_id': _goal,
      'title': 'CLEP College Algebra',
      'state': state,
      'pairing': pairing,
    };

Map<String, dynamic> _pair({
  bool started = false,
  bool iSaidYes = false,
  bool theySaidYes = false,
  int? days,
  int sentToday = 0,
  List<Map<String, dynamic>> cheers = const [],
}) => {
  'id': _pairing,
  'partner_name': 'Bo',
  'proposed_at': '2026-12-07T10:00:00Z',
  'started_at': started ? '2026-12-07T11:00:00Z' : null,
  'i_said_yes': iSaidYes,
  'they_said_yes': theySaidYes,
  'days_last_7': days,
  'cheers_sent_today': sentToday,
  'cheers': cheers,
};

Map<String, dynamic> _overview(List<Map<String, dynamic>> requests) => {
  'available': true,
  'first_name': 'Amy',
  'max_requests': 3,
  'requests': requests,
};

StudyPartnerService _service(FakePeopleServer server) =>
    StudyPartnerService.withRpc((fn, params) async {
      server.calls.add((fn: fn, params: params));
      final answer = server.answers[fn];
      return answer?.call(params);
    });

Widget _app(
  FakePeopleServer server, {
  bool enabled = true,
  List<LearningContext> contexts = const [],
}) => peopleApp([
  ...peopleOverrides(server, contexts: contexts),
  studyPartnersFeatureEnabledProvider.overrideWithValue(enabled),
  studyPartnerServiceProvider.overrideWithValue(_service(server)),
], const Scaffold(body: SingleChildScrollView(child: StudyPartnersSection())));

LearningContext _ctx(String id, ContextRootType type, String label) =>
    LearningContext(
      id: 'ctx-$id',
      userId: 'me',
      label: label,
      rootType: type,
      rootId: id,
      lastActiveAt: DateTime.utc(2026, 12, 1),
    );

void main() {
  group('StudyPartnersSection', () {
    testWidgets('asks the server nothing while the switch is off', (
      tester,
    ) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(_app(server, enabled: false));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('study-partners')), findsNothing);
      expect(server.calls, isEmpty);
    });

    testWidgets(
      'shows nothing when the server says the person cannot take part',
      (tester) async {
        final server = FakePeopleServer({
          'get_my_study_partners': (_) => {'available': false},
        });
        await tester.pumpWidget(_app(server));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('study-partners')), findsNothing);
        expect(find.text('Study partners'), findsNothing);
      },
    );

    testWidgets('looking: explains, and Look again asks the server', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => _overview([_request('looking')]),
        'find_study_partner': (_) => {'suggested': false},
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      expect(find.text('Study partners'), findsOneWidget);
      expect(
        find.textContaining('No messages and no contact details'),
        findsOneWidget,
      );
      expect(find.textContaining('Looking for a partner'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('study-partner-look-$_goal')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('find_study_partner'), [
        {'p_root_type': 'target', 'p_root_id': _goal},
      ]);
    });

    testWidgets('a suggestion: first name only, then Say yes or No thanks', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) =>
            _overview([_request('suggested', pairing: _pair())]),
        'answer_study_partner': (_) => {'state': 'suggested'},
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      expect(find.text('Suggested partner: Bo'), findsOneWidget);
      expect(find.textContaining('Bo · studied'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('study-partner-yes-$_goal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('study-partner-no-$_goal')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('answer_study_partner'), [
        {'p_pairing': _pairing, 'p_accept': true},
        {'p_pairing': _pairing, 'p_accept': false},
      ]);
    });

    testWidgets('after saying yes, waits for the other person', (tester) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) =>
            _overview([_request('suggested', pairing: _pair(iSaidYes: true))]),
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for Bo to say yes.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('study-partner-yes-$_goal')),
        findsNothing,
      );
    });

    testWidgets('a partner: their week and cheers; cheers are marked seen', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => _overview([
          _request(
            'partnered',
            pairing: _pair(
              started: true,
              iSaidYes: true,
              theySaidYes: true,
              days: 3,
              cheers: [
                {
                  'id': 'c1',
                  'kind': 'well_done',
                  'created_at': '2026-12-07T12:00:00Z',
                  'seen': false,
                },
                {
                  'id': 'c2',
                  'kind': 'unknown_kind',
                  'created_at': '2026-12-07T12:00:00Z',
                  'seen': false,
                },
              ],
            ),
          ),
        ]),
        'send_study_partner_cheer': (_) => null,
        'mark_study_partner_cheers_seen': (_) => null,
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      expect(find.text('Bo · studied 3 of the last 7 days'), findsOneWidget);
      expect(find.text('Bo sent: Well done'), findsOneWidget);
      expect(server.paramsOf('mark_study_partner_cheers_seen'), [
        {
          'p_ids': ['c1'],
        },
      ]);

      await tester.tap(
        find.byKey(const ValueKey('study-partner-cheer-$_goal')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep going').last);
      await tester.pumpAndSettle();
      expect(server.paramsOf('send_study_partner_cheer'), [
        {'p_pairing': _pairing, 'p_kind': 'keep_going'},
      ]);
    });

    testWidgets('leaving asks first and says what happens', (tester) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => _overview([
          _request('partnered', pairing: _pair(started: true, days: 0)),
        ]),
        'leave_study_partner': (_) => null,
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('study-partner-leave-$_goal')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Leave this partnership?'), findsOneWidget);
      expect(
        find.textContaining("won't be suggested to each other again"),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('leave_study_partner'), [
        {'p_pairing': _pairing},
      ]);
    });

    testWidgets('a refusal is shown in plain words', (tester) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => _overview([
          _request('partnered', pairing: _pair(started: true, days: 1)),
        ]),
        'send_study_partner_cheer': FakePeopleServer.refuse('too_many_cheers'),
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('study-partner-cheer-$_goal')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Well done').last);
      await tester.pumpAndSettle();
      expect(
        find.text("You've sent 3 cheers today. Try again tomorrow."),
        findsOneWidget,
      );
    });

    testWidgets('report a partner: adult reasons, optional block, ends at once', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => _overview([
          _request('partnered', pairing: _pair(started: true, days: 2)),
        ]),
        'report_study_partner': (_) => {'reported': true, 'blocked': true},
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('study-partner-report-$_goal')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Report Bo'), findsOneWidget);
      expect(
        find.textContaining('You stop being partners at once'),
        findsOneWidget,
      );
      expect(find.text('Makes me feel unsafe'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('people-report-send')));
      await tester.pumpAndSettle();
      expect(find.text('Choose what is wrong.'), findsOneWidget);
      expect(server.paramsOf('report_study_partner'), isEmpty);
      await tester.tap(
        find.byKey(const ValueKey('people-report-reason-harassment')),
      );
      await tester.tap(find.byKey(const ValueKey('people-report-also-block')));
      await tester.pumpAndSettle();
      expect(find.text('Also block Bo'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-report-send')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('report_study_partner'), [
        {
          'p_pairing': _pairing,
          'p_reason': 'harassment',
          'p_details': null,
          'p_also_block': true,
        },
      ]);
      expect(find.text('Reported and blocked Bo.'), findsOneWidget);
    });

    testWidgets('a report refused is shown in plain words', (tester) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) =>
            _overview([_request('suggested', pairing: _pair())]),
        'report_study_partner': FakePeopleServer.refuse('not_found'),
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('study-partner-report-$_goal')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-report-reason-spam')));
      await tester.tap(find.byKey(const ValueKey('people-report-send')));
      await tester.pumpAndSettle();
      expect(
        find.text('This has ended. Refresh to see the latest.'),
        findsOneWidget,
      );
    });

    testWidgets('block a suggested partner: asks first', (tester) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) =>
            _overview([_request('suggested', pairing: _pair())]),
        'block_study_partner': (_) => {'blocked': true},
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('study-partner-block-$_goal')));
      await tester.pumpAndSettle();
      expect(find.text('Block Bo?'), findsOneWidget);
      expect(find.textContaining('on any course'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('block_study_partner'), isEmpty);
      await tester.tap(find.byKey(const ValueKey('study-partner-block-$_goal')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('study-partner-block-confirm')),
      );
      await tester.pumpAndSettle();
      expect(server.paramsOf('block_study_partner'), [
        {'p_pairing': _pairing},
      ]);
      expect(find.text('Blocked Bo.'), findsOneWidget);
    });

    testWidgets('nobody to report or block while only looking', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => _overview([_request('looking')]),
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('study-partner-report-$_goal')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('study-partner-block-$_goal')),
        findsNothing,
      );
    });

    test('the moderation queue knows a study partner report', () {
      expect(
        ModerationTargetType.fromDb('study_partner'),
        ModerationTargetType.studyPartner,
      );
      expect(ModerationTargetType.studyPartner.isPeopleMessage, isFalse);
    });

    testWidgets(
      'finding a partner: goals and courses only, a checked first name',
      (tester) async {
        final server = FakePeopleServer({
          'get_my_study_partners': (_) => _overview([]),
          'request_study_partner': (_) => {'suggested': true},
        });
        await tester.pumpWidget(
          _app(
            server,
            contexts: [
              _ctx(_course, ContextRootType.course, 'Excel basics'),
              _ctx(_lesson, ContextRootType.lesson, 'One lesson'),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('study-partners-find')));
        await tester.pumpAndSettle();
        expect(find.text('Excel basics'), findsOneWidget);
        expect(find.text('One lesson'), findsNothing);
        expect(find.textContaining('Nothing else.'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('study-partner-course-$_course')),
        );
        await tester.enterText(
          find.byKey(const ValueKey('study-partner-first-name')),
          'Amy 555',
        );
        await tester.pumpAndSettle();
        final start = find.byKey(const ValueKey('study-partner-start'));
        expect(tester.widget<FilledButton>(start).onPressed, isNull);

        await tester.enterText(
          find.byKey(const ValueKey('study-partner-first-name')),
          'Amy',
        );
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(server.paramsOf('request_study_partner'), [
          {
            'p_root_type': 'course',
            'p_root_id': _course,
            'p_first_name': 'Amy',
          },
        ]);
      },
    );

    testWidgets('no Find button once three courses are asked for', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_study_partners': (_) => {
          'available': true,
          'max_requests': 3,
          'requests': [
            for (final id in [_goal, _course, _lesson])
              {
                'root_type': 'target',
                'root_id': id,
                'title': id,
                'state': 'looking',
              },
          ],
        },
      });
      await tester.pumpWidget(_app(server));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('study-partners-find')), findsNothing);
    });
  });

  group('PeopleScreen', () {
    for (final age in ['teen', 'unknown']) {
      testWidgets(
        'a $age never sees study partners and the server is not asked',
        (tester) async {
          final server = FakePeopleServer({
            'get_my_people': (_) => {'age': age, 'groups': [], 'notes': []},
            'get_my_study_partners': (_) => _overview([_request('looking')]),
          });
          await tester.pumpWidget(
            peopleApp([
              ...peopleOverrides(server),
              studyPartnersFeatureEnabledProvider.overrideWithValue(true),
              studyPartnerServiceProvider.overrideWithValue(_service(server)),
            ], const PeopleScreen()),
          );
          await tester.pumpAndSettle();
          expect(find.text('Study partners'), findsNothing);
          expect(server.paramsOf('get_my_study_partners'), isEmpty);
        },
      );
    }

    testWidgets('an adult sees the section at the end of People', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'get_my_people': (_) => {'age': 'adult', 'groups': [], 'notes': []},
        'get_my_study_partners': (_) => _overview([_request('looking')]),
      });
      await tester.pumpWidget(
        peopleApp([
          ...peopleOverrides(server),
          studyPartnersFeatureEnabledProvider.overrideWithValue(true),
          studyPartnerServiceProvider.overrideWithValue(_service(server)),
        ], const PeopleScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Study partners'), findsOneWidget);
      expect(find.text('CLEP College Algebra'), findsOneWidget);
    });
  });

  group('isValidPartnerFirstName (same rule as the server)', () {
    test('accepts ordinary first names in any script', () {
      for (final n in [
        'Amy',
        'José',
        'Zoë',
        'Анна',
        "O'Neil",
        'Mary-Ann',
        'Mary Ann',
        '美咲',
        'Nguyễn',
      ]) {
        expect(isValidPartnerFirstName(n), isTrue, reason: n);
      }
    });

    test('refuses anything that could carry contact details', () {
      for (final n in [
        'Amy2',
        'a@b',
        'amy.smith',
        'Mary  Ann',
        'Mary Ann Lee',
        ' Amy',
        'Amy-',
        '',
        'Ａmy',
        'Amy𝟏',
        'Amy①',
        'Amy٣',
        'call/me',
        'Amy_',
        'Amy#',
        'Abcdefghijklmnopqrstu',
        'Amy😀',
        'Amy:',
        'Amy²',
      ]) {
        expect(isValidPartnerFirstName(n), isFalse, reason: n);
      }
    });
  });

  test('a refusal from the server keeps its code', () async {
    final service = StudyPartnerService.withRpc(
      (fn, params) async => throw const PeopleProblem('too_many_requests'),
    );
    await expectLater(
      service.lookAgain(const PeopleItem(kind: 'target', id: _goal)),
      throwsA(
        isA<PeopleProblem>().having((p) => p.code, 'code', 'too_many_requests'),
      ),
    );
  });

  test("the overview never carries the partner's account id", () {
    final o = StudyPartnersOverview.fromJson(
      _overview([
        _request('partnered', pairing: _pair(started: true, days: 2)),
      ]),
    );
    final p = o.requests.single.pairing!;
    expect(p.partnerName, 'Bo');
    expect(p.daysLast7, 2);
    expect(p.started, isTrue);
    expect(o.requests.single.item.kind, 'target');
  });
}
