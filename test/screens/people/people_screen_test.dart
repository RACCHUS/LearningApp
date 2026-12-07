import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/screens/people/join_group_screen.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';
import 'package:learning_pwa/widgets/people/people_progress_card.dart';

import '../../support/fake_people_server.dart';

const _family = 'aaaaaaaa-0000-4000-8000-000000000001';
const _mum = 'bbbbbbbb-0000-4000-8000-000000000001';
const _me = 'bbbbbbbb-0000-4000-8000-000000000002';
const _ben = 'bbbbbbbb-0000-4000-8000-000000000003';
const _course = 'cccccccc-0000-4000-8000-000000000001';

Map<String, dynamic> _member(String id, String name,
        {bool me = false,
        bool owner = false,
        bool manages = true,
        bool learns = true,
        bool iSee = false,
        bool theySee = false,
        bool myGuardian = false}) =>
    {
      'user_id': id,
      'display_name': name,
      'is_me': me,
      'is_owner': owner,
      'manages': manages,
      'learns': learns,
      'is_my_guardian': myGuardian,
      'i_see_them': iSee,
      'they_see_me': theySee,
    };

/// Sam's view: in "Family" with Mum (who sees Sam) and Ben (whom Sam helps).
Map<String, dynamic> _overview({
  String age = 'adult',
  bool guardianHere = false,
  bool iOwn = false,
  Map<String, dynamic>? myShare = const {'scope': 'all', 'courses': []},
  bool iSeeBen = true,
}) =>
    {
      'age': age,
      'groups': [
        {
          'id': _family,
          'name': 'Family',
          'style': 'together',
          'my_display_name': 'Sam',
          'i_own': iOwn,
          'i_manage': true,
          'i_learn': true,
          'guardian_here': guardianHere,
          'my_share': myShare,
          'members': [
            _member(_mum, 'Mum', owner: true, theySee: true, myGuardian: guardianHere),
            _member(_me, 'Sam', me: true),
            _member(_ben, 'Ben', iSee: iSeeBen),
          ],
          'teen_approvals': [],
          'open_invites': [],
        },
      ],
      'notes': [],
    };

void main() {
  group('PeopleScreen', () {
    testWidgets('shows nothing of People while the switch is off', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, enabled: false), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-off')), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('asks a guest to sign in and asks the server nothing', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, hasAccount: false), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-sign-in')), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('asks the birth month first and sends only month and year',
        (tester) async {
      var age = 'unknown';
      final server = FakePeopleServer({
        'get_my_people': (_) => {'age': age, 'groups': [], 'notes': []},
        'state_my_birth_month': (p) {
          age = 'adult';
          return {'status': 'adult'};
        },
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-age-question')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('people-age-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('March').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('people-age-year')), '1990');
      await tester.tap(find.byKey(const ValueKey('people-age-save')));
      await tester.pumpAndSettle();

      expect(server.paramsOf('state_my_birth_month'),
          [{'p_year': 1990, 'p_month': 3}]);
      expect(find.byKey(const ValueKey('people-age-question')), findsNothing);
      expect(find.byKey(const ValueKey('people-start-group')), findsOneWidget);
    });

    testWidgets('says under-13s cannot use People', (tester) async {
      final server = FakePeopleServer({
        'get_my_people': (_) => {'age': 'unknown', 'groups': [], 'notes': []},
        'state_my_birth_month': (_) => {'status': 'too_young'},
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-age-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('June').last);
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('people-age-year')), '${DateTime.now().year - 5}');
      await tester.tap(find.byKey(const ValueKey('people-age-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('13 and over, so People'), findsOneWidget);
    });

    testWidgets('names who sees my progress and whom I help', (tester) async {
      final server = FakePeopleServer({'get_my_people': (_) => _overview()});
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Shared with Mum'), findsOneWidget);
      expect(find.text('What they see: Everything'), findsOneWidget);
      expect(find.text('Manager mode: people you help'), findsOneWidget);
      expect(find.byKey(const ValueKey('people-helping-$_family-$_ben')), findsOneWidget);
      // The learner side never calls Mum a manager.
      expect(find.textContaining('Manager mode: Mum'), findsNothing);
    });

    testWidgets('stop sharing sends scope none', (tester) async {
      final server = FakePeopleServer({'get_my_people': (_) => _overview()});
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-stop-sharing-$_family')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('set_my_manager_share'),
          [{'p_group': _family, 'p_scope': 'none', 'p_courses': null}]);
    });

    testWidgets('sharing chosen courses sends their ids', (tester) async {
      final server = FakePeopleServer({'get_my_people': (_) => _overview(myShare: null)});
      await tester.pumpWidget(peopleApp(
        peopleOverrides(server, contexts: [
          LearningContext(
            id: 'ctx-1',
            userId: _me,
            label: 'College Algebra',
            rootType: ContextRootType.course,
            rootId: _course,
            lastActiveAt: DateTime.utc(2026, 12, 1),
          ),
        ]),
        const PeopleScreen(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Not shared'), findsWidgets);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Share'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-share-chosen')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('College Algebra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('set_my_manager_share'), [
        {
          'p_group': _family,
          'p_scope': 'courses',
          'p_courses': [
            {'root_type': 'course', 'root_id': _course},
          ],
        },
      ]);
    });

    testWidgets('a teen with their parent here cannot leave or change sharing',
        (tester) async {
      final server = FakePeopleServer(
          {'get_my_people': (_) => _overview(age: 'teen', guardianHere: true)});
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Ask your parent or guardian if you want to change this.'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('people-leave-$_family')), findsNothing);
      expect(find.byKey(const ValueKey('people-stop-sharing-$_family')), findsNothing);
      expect(find.byKey(const ValueKey('people-start-group')), findsNothing);
      expect(find.byKey(const ValueKey('people-invite-$_family')), findsNothing);
    });

    testWidgets('leaving asks first, then tells the server', (tester) async {
      final server = FakePeopleServer({'get_my_people': (_) => _overview()});
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('people-leave-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-leave-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('leave_manager_group'), isEmpty);

      await tester.tap(find.byKey(const ValueKey('people-leave-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('leave_manager_group'), [{'p_group': _family}]);
    });

    testWidgets('a refusal reads as plain words', (tester) async {
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'leave_manager_group': FakePeopleServer.refuse('ask_parent'),
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('people-leave-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-leave-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
      await tester.pumpAndSettle();
      expect(find.text('Ask your parent or guardian if you want to change this.'),
          findsOneWidget);
    });

    testWidgets('starting a group sends its name, style and my name', (tester) async {
      final server = FakePeopleServer({
        'get_my_people': (_) => {'age': 'adult', 'groups': [], 'notes': []},
        'create_manager_group': (_) => {'group_id': _family},
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-start-group')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('people-group-name')), 'Family');
      await tester.enterText(find.byKey(const ValueKey('people-my-name')), 'Mum');
      await tester.tap(find.text('Help someone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_manager_group'), [
        {'p_name': 'Family', 'p_style': 'helping', 'p_display_name': 'Mum'},
      ]);
    });

    testWidgets('an invitation link carries only the code', (tester) async {
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(iOwn: true),
        'create_manager_invite': (_) => {'code': 'one-time-code'},
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('people-invite-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-invite-$_family')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-invite-as-parent')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make a link'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_manager_invite'), [
        {
          'p_group': _family,
          'p_offers_manages': true,
          'p_offers_learns': true,
          'p_from_guardian': true,
        },
      ]);
      final link = tester
          .widget<SelectableText>(find.byKey(const ValueKey('people-invite-link')))
          .data!;
      final route = Uri.parse(Uri.parse(link).fragment);
      expect(route.path, '/progress/people/join');
      expect(route.queryParameters, {'code': 'one-time-code'});
      expect(Uri.parse(link).query, isEmpty);
    });
  });

  test('the invitation link opens the join route from the fragment', () {
    final link = peopleInviteLink(
        'a-b_c', Uri.parse('https://example.test/?x=1#/progress'));
    expect(link, 'https://example.test/#/progress/people/join?code=a-b_c');
  });

  group('JoinGroupScreen', () {
    Map<String, dynamic> preview({
      String status = 'ok',
      String age = 'adult',
      String? needs,
      bool fromGuardian = false,
    }) =>
        {
          'status': status,
          'group_name': 'Family',
          'style': 'helping',
          'inviter_name': 'Mum',
          'offers_manages': false,
          'offers_learns': true,
          'from_guardian': fromGuardian,
          'age': age,
          'needs': needs,
          'group_id': _family,
        };

    testWidgets('a used link says so', (tester) async {
      final server = FakePeopleServer(
          {'preview_manager_invite': (_) => preview(status: 'invalid')});
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-join-invalid')), findsOneWidget);
    });

    testWidgets('a guest is asked to sign in, and nothing is asked of the server',
        (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, hasAccount: false),
          const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-sign-in')), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('an adult joins sharing nothing until they choose', (tester) async {
      final server = FakePeopleServer({
        'preview_manager_invite': (_) => preview(),
        'accept_manager_invite': (_) => {'status': 'joined', 'group_id': _family},
      });
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.text('Mum invites you to Family.'), findsOneWidget);
      // "Not yet" is chosen at first.
      await tester.ensureVisible(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('accept_manager_invite'), [
        {
          'p_code': 'abc',
          'p_display_name': 'Sam',
          'p_share_scope': 'none',
          'p_courses': null,
          'p_confirm_guardian': false,
        },
      ]);
    });

    testWidgets("a teen joining a parent's group confirms the parent and shares everything",
        (tester) async {
      final server = FakePeopleServer({
        'preview_manager_invite': (_) =>
            // As the server sends it: a parent's invitation needs nothing more.
            preview(age: 'teen', fromGuardian: true),
        'accept_manager_invite': (_) => {'status': 'joined', 'group_id': _family},
      });
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.textContaining('because your parent is in it'), findsOneWidget);
      expect(find.text('To leave the group later, ask your parent or guardian.'),
          findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('accept_manager_invite'), isEmpty);
      expect(find.text('Confirm that Mum is your parent or guardian.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('people-join-is-parent')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('accept_manager_invite').single,
          containsPair('p_share_scope', 'all'));
      expect(server.paramsOf('accept_manager_invite').single,
          containsPair('p_confirm_guardian', true));
    });

    testWidgets('a teen with no parent in the group is told to ask them', (tester) async {
      final server = FakePeopleServer({
        'preview_manager_invite': (_) => preview(age: 'teen', needs: 'parent'),
      });
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-join-needs-parent')), findsOneWidget);
      expect(find.byKey(const ValueKey('people-join-button')), findsNothing);
    });

    testWidgets('after saying their age the form appears, fetched once more',
        (tester) async {
      var age = 'unknown';
      final server = FakePeopleServer({
        'preview_manager_invite': (_) =>
            age == 'unknown' ? preview(age: 'unknown', needs: 'age') : preview(),
        'state_my_birth_month': (_) {
          age = 'adult';
          return {'status': 'adult'};
        },
      });
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-age-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('March').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('people-age-year')), '1990');
      await tester.tap(find.byKey(const ValueKey('people-age-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-join-form')), findsOneWidget);
      expect(server.paramsOf('preview_manager_invite'), hasLength(2));
    });

    testWidgets('someone who has not said their age is asked first', (tester) async {
      final server = FakePeopleServer({
        'preview_manager_invite': (_) => preview(age: 'unknown', needs: 'age'),
      });
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const JoinGroupScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-age-question')), findsOneWidget);
    });
  });

  group('PeopleProgressCard', () {
    testWidgets('is hidden while the switch is off', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(peopleOverrides(server, enabled: false),
          const Scaffold(body: PeopleProgressCard())));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('progress-people-card')), findsNothing);
    });

    testWidgets('names who sees me and whom I help', (tester) async {
      final server = FakePeopleServer({'get_my_people': (_) => _overview()});
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const Scaffold(body: PeopleProgressCard())));
      await tester.pumpAndSettle();
      expect(find.text('Shared with Mum · You help Ben'), findsOneWidget);
    });

    testWidgets('invites a guest to sign in', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(peopleOverrides(server, hasAccount: false),
          const Scaffold(body: PeopleProgressCard())));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to share your learning with people you know.'),
          findsOneWidget);
      expect(server.calls, isEmpty);
    });
  });

  group('Suggestions and notes for me', () {
    Map<String, dynamic> withNote(Map<String, dynamic> o) => {
          ...o,
          'notes': [
            {
              'id': 'n1',
              'group_id': _family,
              'from_name': 'Mum',
              'body': 'Well done on fractions',
              'created_at': '2026-12-05T10:00:00Z',
              'seen_at': null,
            },
          ],
        };

    testWidgets('names who suggested what, marks done, and marks notes seen',
        (tester) async {
      final server = FakePeopleServer({
        'get_my_people': (_) => withNote(_overview(iSeeBen: false)),
        'get_my_assignments': (_) => [
              {
                'id': 'a1',
                'group_id': _family,
                'from_name': 'Mum',
                'item_kind': 'course',
                'item_id': _course,
                'title': 'College Algebra',
                'note': 'For your test',
                'status': 'not_started',
              },
            ],
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Suggestions for you'), findsOneWidget);
      expect(find.text('From Mum · For your test'), findsOneWidget);
      expect(find.text('Well done on fractions'), findsOneWidget);
      expect(server.paramsOf('mark_my_manager_notes_seen'), [
        {'p_ids': ['n1']},
      ]);
      // Learner wording never says "manager".
      expect(find.textContaining('anager'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('people-suggestion-done-a1')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('mark_my_assignment_done'), [
        {'p_assignment': 'a1', 'p_done': true},
      ]);
    });
  });

  testWidgets('People reloads on every visit, even while the Progress card keeps the overview',
      (tester) async {
    var age = 'adult';
    final server = FakePeopleServer({
      'get_my_people': (_) => _overview(age: age),
    });
    final overrides = peopleOverrides(server);
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    Widget app(Widget body) => UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: Scaffold(body: body)),
        );
    await tester.pumpWidget(app(const PeopleProgressCard()));
    await tester.pumpAndSettle();
    expect(server.paramsOf('get_my_people'), hasLength(1));

    age = 'teen';
    await tester.pumpWidget(app(const Column(children: [
      PeopleProgressCard(),
      Expanded(child: PeopleScreen()),
    ])));
    await tester.pumpAndSettle();
    expect(server.paramsOf('get_my_people').length, greaterThanOrEqualTo(2));
    expect(find.byKey(const ValueKey('people-start-group')), findsNothing);
  });
}
