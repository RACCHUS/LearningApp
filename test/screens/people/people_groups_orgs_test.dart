import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/screens/people/join_group_screen.dart';
import 'package:learning_pwa/screens/people/organisation_screen.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/screens/people/person_summary_screen.dart';
import 'package:learning_pwa/widgets/people/organisations_card.dart';

import '../../support/fake_people_server.dart';

// Manager mode Phase 3 (MM-G1): group tools and organisations in the app.
// The server enforces every rule; these check what the screens send and
// that nothing shows while the switches are off.

const _family = 'aaaaaaaa-0000-4000-8000-000000000001';
const _team = 'aaaaaaaa-0000-4000-8000-000000000002';
const _org = 'eeeeeeee-0000-4000-8000-000000000001';
const _mum = 'bbbbbbbb-0000-4000-8000-000000000001';
const _me = 'bbbbbbbb-0000-4000-8000-000000000002';
const _ben = 'bbbbbbbb-0000-4000-8000-000000000003';
const _ann = 'bbbbbbbb-0000-4000-8000-000000000004';
const _excel = 'cccccccc-0000-4000-8000-000000000001';
const _word = 'cccccccc-0000-4000-8000-000000000002';

Map<String, dynamic> _member(
  String id,
  String name, {
  bool me = false,
  bool owner = false,
  bool manages = true,
  bool learns = true,
  bool teen = false,
  bool myTeen = false,
  bool iSee = false,
}) => {
  'user_id': id,
  'display_name': name,
  'is_me': me,
  'is_owner': owner,
  'manages': manages,
  'learns': learns,
  'is_teen': teen,
  'is_my_teen': myTeen,
  'is_my_guardian': false,
  'i_see_them': iSee,
  'they_see_me': false,
};

Map<String, dynamic> _course(String id, String title) => {
  'root_type': 'course',
  'root_id': id,
  'title': title,
};

/// Sam owns "Family" (with teenage Ben and Mum) and helps in the "Office" team.
Map<String, dynamic> _overview() => {
  'age': 'adult',
  'groups': [
    {
      'id': _family,
      'name': 'Family',
      'style': 'together',
      'my_display_name': 'Sam',
      'i_own': true,
      'i_manage': true,
      'i_learn': true,
      'guardian_here': false,
      'my_share': {'scope': 'all', 'courses': []},
      'members': [
        _member(_me, 'Sam', me: true, owner: true),
        _member(_mum, 'Mum'),
        _member(
          _ben,
          'Ben',
          teen: true,
          myTeen: true,
          manages: false,
          iSee: true,
        ),
      ],
      'teen_approvals': [],
      'open_invites': [],
    },
    {
      'id': _team,
      'name': 'Office',
      'style': 'helping',
      'my_display_name': 'Sam',
      'i_own': false,
      'i_manage': true,
      'i_learn': false,
      'guardian_here': false,
      'my_share': null,
      'members': [
        _member(_me, 'Sam', me: true, learns: false),
        _member(_ann, 'Ann', manages: false, iSee: true),
      ],
      'teen_approvals': [],
      'open_invites': [],
    },
  ],
  'notes': [],
};

List<Map<String, dynamic>> _details() => [
  {
    'group_id': _family,
    'study_group': true,
    'organisation': null,
    'courses': [],
    'i_org_owner': false,
    'i_org_staff': false,
    'can_delete': true,
  },
  {
    'group_id': _team,
    'study_group': false,
    'organisation': {'id': _org, 'name': 'Acme', 'kind': 'workplace'},
    'courses': [_course(_excel, 'Excel basics'), _course(_word, 'Word basics')],
    'i_org_owner': false,
    'i_org_staff': true,
    'can_delete': false,
  },
];

Map<String, dynamic> _organisation() => {
  'id': _org,
  'name': 'Acme',
  'kind': 'workplace',
  'my_role': 'owner',
  'my_display_name': 'Sam',
  'staff': [
    {'user_id': _me, 'display_name': 'Sam', 'role': 'owner', 'is_me': true},
    {'user_id': _mum, 'display_name': 'Mum', 'role': 'manager', 'is_me': false},
  ],
  'groups': [
    {
      'id': _team,
      'name': 'Office',
      'courses': [_course(_excel, 'Excel basics')],
      'helpers': [
        {'user_id': _me, 'display_name': 'Sam'},
      ],
      'learner_count': 3,
      'i_am_in': true,
      'i_own': true,
    },
  ],
  'open_invites': [],
};

Map<String, Object? Function(Map<String, dynamic>?)> _answers() => {
  'get_my_people': (_) => _overview(),
  'get_my_group_details': (_) => _details(),
  'get_my_organisations': (_) => [_organisation()],
};

Widget _routed(List<Override> overrides, Widget home) => ProviderScope(
  overrides: overrides,
  child: MaterialApp.router(
    routerConfig: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => home),
        GoRoute(
          path: '/progress/people/org/:id',
          builder: (_, s) => Text('org ${s.pathParameters['id']}'),
        ),
      ],
    ),
  ),
);

Future<void> _tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('switches off', () {
    testWidgets('People asks nothing of Phase 3 and shows none of it', (
      tester,
    ) async {
      await _tall(tester);
      final server = FakePeopleServer(_answers());
      await tester.pumpWidget(
        _routed(peopleOverrides(server), const PeopleScreen()),
      );
      await tester.pumpAndSettle();
      expect(server.paramsOf('get_my_group_details'), isEmpty);
      expect(server.paramsOf('get_my_organisations'), isEmpty);
      expect(find.byKey(const ValueKey('people-organisations')), findsNothing);
      expect(
        find.byKey(const ValueKey('people-suggest-everyone-$_family')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('people-delete-group-$_family')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('people-roles-$_family-$_mum')),
        findsNothing,
      );
    });

    testWidgets('the organisation screens say they are not available', (
      tester,
    ) async {
      final server = FakePeopleServer(_answers());
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server),
          const OrganisationScreen(organisationId: _org),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-org-off')), findsOneWidget);
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server),
          const JoinOrganisationScreen(code: 'abc'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-org-off')), findsOneWidget);
      expect(server.calls, isEmpty);
    });
  });

  group('group tools', () {
    Future<FakePeopleServer> open(
      WidgetTester tester, [
      Map<String, Object? Function(Map<String, dynamic>?)> extra = const {},
    ]) async {
      await _tall(tester);
      final server = FakePeopleServer({..._answers(), ...extra});
      await tester.pumpWidget(
        _routed(
          peopleOverrides(server, groupTools: true, organisations: true),
          const PeopleScreen(),
        ),
      );
      await tester.pumpAndSettle();
      return server;
    }

    testWidgets("a team shows its organisation and the courses it shares", (
      tester,
    ) async {
      await open(tester);
      expect(
        find.byKey(const ValueKey('people-team-limits-$_team')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Part of Acme (workplace). Shares only: Excel basics, Word basics.',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('people-delete-group-$_team')),
        findsNothing,
      );
    });

    testWidgets('suggest to everyone in a team offers only its courses', (
      tester,
    ) async {
      final server = await open(tester, {
        'suggest_to_manager_group': (_) => {
          'suggestion_id': 's1',
          'sent_to': 2,
        },
      });
      await tester.tap(
        find.byKey(const ValueKey('people-suggest-everyone-$_team')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Suggest something to everyone in Office'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('people-suggest-item')));
      await tester.pumpAndSettle();
      expect(find.text('Excel basics'), findsWidgets);
      await tester.tap(find.text('Word basics').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suggest'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('suggest_to_manager_group'), [
        {
          'p_group': _team,
          'p_item_kind': 'course',
          'p_item_id': _word,
          'p_note': null,
          'p_due_on': null,
        },
      ]);
      expect(find.text('Suggested to 2 people'), findsOneWidget);
    });

    testWidgets(
      'the group view lists where each person stands, in name order',
      (tester) async {
        final server = await open(tester, {
          'get_manager_group_suggestions': (_) => [
            {
              'id': 's1',
              'item_kind': 'course',
              'item_id': _excel,
              'title': 'Excel basics',
              'from_name': 'Sam',
              'mine': true,
              'people': [
                {'user_id': _ann, 'display_name': 'Ann', 'status': 'done'},
                {
                  'user_id': _ben,
                  'display_name': 'Bea',
                  'status': 'not_shared',
                },
              ],
            },
          ],
          'withdraw_manager_group_suggestion': (_) => null,
        });
        await tester.tap(
          find.byKey(const ValueKey('people-group-suggestions-$_team')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ann: Done'), findsOneWidget);
        expect(find.text('Bea: Not shared with you'), findsOneWidget);
        await tester.tap(find.text('Withdraw for everyone'));
        await tester.pumpAndSettle();
        expect(server.paramsOf('withdraw_manager_group_suggestion'), [
          {'p_suggestion': 's1'},
        ]);
      },
    );

    testWidgets('an owner makes another adult a co-owner', (tester) async {
      final server = await open(tester, {
        'set_manager_member_roles': (_) => null,
      });
      await tester.tap(
        find.byKey(const ValueKey('people-roles-$_family-$_mum')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make co-owner'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('set_manager_member_roles'), [
        {
          'p_group': _family,
          'p_member': _mum,
          'p_helps': null,
          'p_co_owner': true,
        },
      ]);
    });

    testWidgets("a parent lets everyone now in the group see their teen", (
      tester,
    ) async {
      final server = await open(tester, {
        'approve_manager_group_for_minor': (_) => {
          'approved': 1,
          'names': ['Mum'],
        },
      });
      await tester.tap(
        find.byKey(const ValueKey('people-approve-all-$_family-$_ben')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining("People who join later won't"),
        findsOneWidget,
      );
      await tester.tap(find.text('Let them'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('approve_manager_group_for_minor'), [
        {'p_group': _family, 'p_minor': _ben, 'p_approve': true},
      ]);
    });

    testWidgets('deleting a group asks first and says progress is kept', (
      tester,
    ) async {
      final server = await open(tester, {'delete_manager_group': (_) => null});
      await tester.tap(
        find.byKey(const ValueKey('people-delete-group-$_family')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining("Nobody's own progress is touched."),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('people-delete-group-confirm')),
      );
      await tester.pumpAndSettle();
      expect(server.paramsOf('delete_manager_group'), [
        {'p_group': _family},
      ]);
    });
  });

  group('person summary in a team', () {
    testWidgets('says what the figures are for and hides the questions', (
      tester,
    ) async {
      final server = FakePeopleServer({
        ..._answers(),
        'get_manager_learner_summary': (_) => {
          'display_name': 'Ann',
          'scope': 'courses',
          'courses': [_course(_excel, 'Excel basics')],
          'activity': {'last_studied_at': null, 'days_last_7': 0},
          'assignments': [],
          'missed_concepts': [
            {'concept_id': 'c1', 'name': 'Formulas', 'missed_last_30_days': 2},
          ],
          'notes': [],
        },
      });
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server, groupTools: true, organisations: true),
          const PersonSummaryScreen(groupId: _team, learnerId: _ann),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('person-team-purpose')), findsOneWidget);
      expect(find.textContaining('Tap a topic'), findsNothing);
      await tester.tap(find.text('Formulas'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('get_manager_concept_questions'), isEmpty);
    });
  });

  group('joining', () {
    Map<String, dynamic> preview() => {
      'status': 'ok',
      'group_name': 'Office',
      'style': 'helping',
      'inviter_name': 'Sam',
      'offers_manages': false,
      'offers_learns': true,
      'from_guardian': false,
      'age': 'adult',
      'needs': null,
      'group_id': _team,
    };

    testWidgets('a team shows its organisation and ticks each of its courses', (
      tester,
    ) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'preview_manager_invite': (_) => preview(),
        'get_manager_invite_limits': (_) => {
          'limited': true,
          'study_group': false,
          'organisation_name': 'Acme',
          'organisation_kind': 'workplace',
          'courses': [
            _course(_excel, 'Excel basics'),
            _course(_word, 'Word basics'),
          ],
        },
        'accept_manager_invite': (_) => {'status': 'joined', 'group_id': _team},
      });
      await tester.pumpWidget(
        peopleApp(peopleOverrides(server), const JoinGroupScreen(code: 'abc')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-join-team')), findsOneWidget);
      expect(
        find.textContaining("It isn't for grading, hiring or discipline."),
        findsOneWidget,
      );
      // No "Everything" in a team: untick Word, keep Excel.
      expect(find.text('Everything'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('people-team-course-$_word')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      final sent = server.paramsOf('accept_manager_invite').single!;
      expect(sent['p_share_scope'], 'courses');
      expect(sent['p_courses'], [
        {'root_type': 'course', 'root_id': _excel},
      ]);
    });

    testWidgets('a team with nothing ticked cannot be joined', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'preview_manager_invite': (_) => preview(),
        'get_manager_invite_limits': (_) => {
          'limited': true,
          'organisation_name': 'Acme',
          'organisation_kind': 'workplace',
          'courses': [_course(_excel, 'Excel basics')],
        },
      });
      await tester.pumpWidget(
        peopleApp(peopleOverrides(server), const JoinGroupScreen(code: 'abc')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('people-team-course-$_excel')),
      );
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('people-join-button')),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a study group starts from sharing everything', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'preview_manager_invite': (_) => {...preview(), 'style': 'together'},
        'get_manager_invite_limits': (_) => {
          'limited': false,
          'study_group': true,
        },
        'accept_manager_invite': (_) => {
          'status': 'joined',
          'group_id': _family,
        },
      });
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server, groupTools: true),
          const JoinGroupScreen(code: 'abc'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('people-join-study-group')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('people-join-button')));
      await tester.pumpAndSettle();
      expect(
        server.paramsOf('accept_manager_invite').single!['p_share_scope'],
        'all',
      );
    });

    testWidgets(
      'with group tools off a study group joins sharing nothing yet',
      (tester) async {
        await _tall(tester);
        final server = FakePeopleServer({
          'preview_manager_invite': (_) => {...preview(), 'style': 'together'},
          'get_manager_invite_limits': (_) => {
            'limited': false,
            'study_group': true,
          },
          'accept_manager_invite': (_) => {
            'status': 'joined',
            'group_id': _family,
          },
        });
        await tester.pumpWidget(
          peopleApp(
            peopleOverrides(server),
            const JoinGroupScreen(code: 'abc'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('people-join-study-group')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('people-join-button')));
        await tester.pumpAndSettle();
        expect(
          server.paramsOf('accept_manager_invite').single!['p_share_scope'],
          'none',
        );
      },
    );
  });

  group('organisations', () {
    testWidgets('People lists my organisations', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer(_answers());
      await tester.pumpWidget(
        _routed(
          peopleOverrides(server, organisations: true),
          const PeopleScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('people-organisations')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('people-org-$_org')), findsOneWidget);
      expect(find.text('You own it'), findsOneWidget);
    });

    testWidgets('starting one needs the agreement', (tester) async {
      final server = FakePeopleServer({
        ..._answers(),
        'create_organisation': (_) => {'organisation_id': _org},
      });
      await tester.pumpWidget(
        _routed(
          peopleOverrides(server, organisations: true),
          const Scaffold(
            body: SingleChildScrollView(child: OrganisationsCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-start-organisation')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('people-org-name')),
        'Acme',
      );
      await tester.tap(find.byKey(const ValueKey('people-org-create')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_organisation'), isEmpty);
      await tester.tap(find.byKey(const ValueKey('people-org-agree')));
      await tester.tap(find.byKey(const ValueKey('people-org-create')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_organisation'), [
        {
          'p_name': 'Acme',
          'p_kind': 'workplace',
          'p_display_name': 'Sam',
          'p_agree_limits': true,
        },
      ]);
      expect(find.text('org $_org'), findsOneWidget);
    });

    testWidgets('the organisation shows teams and staff, never progress', (
      tester,
    ) async {
      await _tall(tester);
      final server = FakePeopleServer(_answers());
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server, organisations: true),
          const OrganisationScreen(organisationId: _org),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('people-org-team-$_team')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('people-org-staff-$_mum')),
        findsOneWidget,
      );
      expect(find.textContaining('Excel basics'), findsWidgets);
      expect(server.paramsOf('get_manager_learner_summary'), isEmpty);
    });

    testWidgets('an owner adds a staff member to a team as a helper', (
      tester,
    ) async {
      await _tall(tester);
      final server = FakePeopleServer({
        ..._answers(),
        'add_organisation_member_to_group': (_) => null,
      });
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server, organisations: true),
          const OrganisationScreen(organisationId: _org),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('people-org-add-helper-$_team')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Mum'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('add_organisation_member_to_group'), [
        {'p_group': _team, 'p_member': _mum},
      ]);
      // Opening the screen asks for the current list again.
      expect(
        server.paramsOf('get_my_organisations').length,
        greaterThanOrEqualTo(2),
      );
    });

    testWidgets('deleting it needs the name typed', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        ..._answers(),
        'delete_organisation': (_) => null,
      });
      await tester.pumpWidget(
        _routed(
          peopleOverrides(server, organisations: true),
          const OrganisationScreen(organisationId: _org),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-org-delete')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('people-org-delete-name')),
        'acme ',
      );
      await tester.tap(find.byKey(const ValueKey('people-org-delete-confirm')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('delete_organisation'), [
        {'p_organisation': _org, 'p_confirm_name': 'acme '},
      ]);
    });

    testWidgets('a staff invitation asks an adult for their name, then joins', (
      tester,
    ) async {
      final server = FakePeopleServer({
        'preview_organisation_invite': (_) => {
          'status': 'ok',
          'organisation_name': 'Acme',
          'organisation_kind': 'workplace',
          'inviter_name': 'Sam',
          'age': 'adult',
          'needs': null,
          'organisation_id': _org,
        },
        'accept_organisation_invite': (_) => {'organisation_id': _org},
      });
      await tester.pumpWidget(
        _routed(
          peopleOverrides(server, organisations: true),
          const JoinOrganisationScreen(code: 'xyz'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sam invites you to help run Acme.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-org-join-button')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('accept_organisation_invite'), [
        {'p_code': 'xyz', 'p_display_name': 'Sam'},
      ]);
      expect(find.text('org $_org'), findsOneWidget);
    });

    testWidgets('a teenager is told staff are adults', (tester) async {
      final server = FakePeopleServer({
        'preview_organisation_invite': (_) => {
          'status': 'ok',
          'organisation_name': 'Acme',
          'inviter_name': 'Sam',
          'age': 'teen',
          'needs': 'adult',
        },
      });
      await tester.pumpWidget(
        peopleApp(
          peopleOverrides(server, organisations: true),
          const JoinOrganisationScreen(code: 'xyz'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('people-org-join-adults')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('people-org-join-button')),
        findsNothing,
      );
    });
  });
}
