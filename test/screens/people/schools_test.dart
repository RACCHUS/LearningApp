import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/screens/governance/school_agreements_screen.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/screens/people/school_class_screen.dart';
import 'package:learning_pwa/screens/people/school_join_screen.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/services/people/school_service.dart';
import 'package:learning_pwa/widgets/people/schools_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_people_server.dart';

// Manager mode Phase 7 (SC-1): schools in the app. The server enforces every
// rule (switch, legal latch, signed agreement, roles); these check what the
// screens send, what they show, and that nothing shows while it is off.

const _school = 'eeeeeeee-0000-4000-8000-000000000007';
const _class = 'aaaaaaaa-0000-4000-8000-000000000007';
const _otherGroup = 'aaaaaaaa-0000-4000-8000-000000000001';
const _owen = 'bbbbbbbb-0000-4000-8000-000000000001';
const _tess = 'bbbbbbbb-0000-4000-8000-000000000002';
const _sam = 'bbbbbbbb-0000-4000-8000-000000000003';
const _ada = 'bbbbbbbb-0000-4000-8000-000000000004';
const _algebra = 'cccccccc-0000-4000-8000-000000000001';
const _concept = 'dddddddd-0000-4000-8000-000000000001';
const _agreement = 'ffffffff-0000-4000-8000-000000000001';

Map<String, dynamic> _course(String id, String title) =>
    {'root_type': 'course', 'root_id': id, 'title': title};

Map<String, dynamic> _overview({String age = 'adult', bool inClass = false}) => {
      'age': age,
      'groups': [
        {
          'id': _otherGroup,
          'name': 'Family',
          'style': 'together',
          'my_display_name': 'Sam',
          'i_own': true,
          'i_manage': true,
          'i_learn': true,
          'guardian_here': false,
          'my_share': null,
          'members': [],
          'teen_approvals': [],
          'open_invites': [],
        },
        if (inClass)
          {
            'id': _class,
            'name': 'Algebra 9B',
            'style': 'helping',
            'my_display_name': 'Sam',
            'i_own': false,
            'i_manage': false,
            'i_learn': true,
            'guardian_here': false,
            'my_share': null,
            'members': [],
            'teen_approvals': [],
            'open_invites': [],
          },
      ],
      'notes': [],
    };

Map<String, dynamic> _ownerSchools({
  String status = 'active',
  bool usable = true,
  bool enabled = true,
}) =>
    {
      'enabled': enabled,
      'age': 'adult',
      'schools': [
        {
          'id': _school,
          'name': 'Hill School',
          'my_role': 'owner',
          'my_display_name': 'Owen',
          'status': status,
          'usable': usable,
          'staff': [
            {'user_id': _owen, 'display_name': 'Owen', 'role': 'owner', 'is_me': true},
            {'user_id': _tess, 'display_name': 'Ms Tess', 'role': 'manager', 'is_me': false},
          ],
          'open_teacher_codes': [],
          'classes': status == 'waiting'
              ? []
              : [
                  {
                    'id': _class,
                    'name': 'Algebra 9B',
                    'i_teach': false,
                    'courses': [_course(_algebra, 'Algebra 1')],
                    'teachers': [
                      {'user_id': _tess, 'display_name': 'Ms Tess'},
                    ],
                    'student_count': 2,
                  },
                ],
        },
      ],
      'classes': [],
    };

Map<String, dynamic> _studentSchools({bool enabled = true}) => {
      'enabled': enabled,
      'age': 'teen',
      'schools': [],
      'classes': [
        {
          'id': _class,
          'name': 'Algebra 9B',
          'school_name': 'Hill School',
          'my_display_name': 'Sam',
          'teachers': [
            {'user_id': _tess, 'display_name': 'Ms Tess'},
          ],
          'courses': [_course(_algebra, 'Algebra 1')],
        },
      ],
    };

Map<String, dynamic> _classView({bool iTeach = true}) => {
      'id': _class,
      'name': 'Algebra 9B',
      'school_id': _school,
      'school_name': 'Hill School',
      'i_teach': iTeach,
      'courses': [_course(_algebra, 'Algebra 1')],
      'teachers': [
        {'user_id': _tess, 'display_name': 'Ms Tess'},
      ],
      'other_staff': [
        {'user_id': _owen, 'display_name': 'Owen'},
      ],
      'open_codes': [],
      'students': [
        {
          'user_id': _ada,
          'display_name': 'Ada',
          'last_studied_at': null,
          'suggestions_done': 0,
          'suggestions': 0,
        },
        {
          'user_id': _sam,
          'display_name': 'Sam',
          'last_studied_at': DateTime.now().toUtc().toIso8601String(),
          'suggestions_done': 1,
          'suggestions': 2,
        },
      ],
    };

Map<String, dynamic> _studentSummary({bool showsQuestions = true}) => {
      'display_name': 'Sam',
      'class_name': 'Algebra 9B',
      'courses': [_course(_algebra, 'Algebra 1')],
      'activity': {
        'last_studied_at': DateTime.now().toUtc().toIso8601String(),
        'days_last_7': 3,
      },
      'suggestions': [
        {
          'id': 's1',
          'item_kind': 'course',
          'item_id': _algebra,
          'title': 'Algebra 1',
          'note': null,
          'due_on': null,
          'from_name': 'Ms Tess',
          'mine': true,
          'status': 'started',
        },
      ],
      'missed_concepts': [
        {
          'concept_id': _concept,
          'name': 'Linear equations',
          'last_seen_at': null,
          'missed_last_30_days': 2,
        },
      ],
      'shows_questions': showsQuestions,
      'notes': [],
    };

Widget _routed(List<Override> overrides, Widget home) => ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, __) => home),
            GoRoute(
              path: '/progress/people',
              builder: (_, __) => const Text('people home'),
            ),
            GoRoute(
              path: '/progress/people/class/:id',
              builder: (_, s) => Text('class ${s.pathParameters['id']}'),
            ),
            GoRoute(
              path: '/progress/people/class/:id/:student',
              builder: (_, s) => Text('student ${s.pathParameters['student']}'),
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

final _learning = [
  LearningContext(
    id: 'ctx',
    userId: _owen,
    label: 'Algebra 1',
    rootType: ContextRootType.course,
    rootId: _algebra,
    lastActiveAt: DateTime.utc(2027, 1, 1),
  ),
];

void main() {
  group('switch off', () {
    testWidgets('People shows no school card to someone with none', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => {'enabled': false, 'age': 'adult', 'schools': [], 'classes': []},
      });
      await tester.pumpWidget(_routed(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-schools')), findsNothing);
      expect(find.byKey(const ValueKey('people-your-classes')), findsNothing);
      expect(find.byKey(const ValueKey('people-school-request')), findsNothing);
    });

    testWidgets('a guest asks the server nothing about schools', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, hasAccount: false, schools: true),
          const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(server.paramsOf('get_my_schools'), isEmpty);
    });

    testWidgets('a student can still leave a class while schools are off', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(age: 'teen', inClass: true),
        'get_my_schools': (_) => _studentSchools(enabled: false),
        'leave_school_class': (_) => {'status': 'left'},
      });
      await tester.pumpWidget(_routed(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-your-classes')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-leave-class-$_class')));
      await tester.pumpAndSettle();
      expect(
        find.text('Your teachers will no longer see your progress, and their '
            'suggestions and notes go. Your own progress stays.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Leave class'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('leave_school_class'), [
        {'p_class': _class},
      ]);
    });

    testWidgets('a paused school says so and can still be ended', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => _ownerSchools(usable: false, enabled: false),
      });
      await tester.pumpWidget(_routed(peopleOverrides(server), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-school-paused')), findsOneWidget);
      expect(find.byKey(const ValueKey('people-school-request')), findsNothing);
      expect(find.byKey(const ValueKey('people-school-add-teacher-$_school')),
          findsNothing);
      expect(find.byKey(const ValueKey('people-school-make-class-$_school')),
          findsNothing);
      expect(find.byKey(const ValueKey('people-school-end-$_school')), findsOneWidget);
    });

    testWidgets('the join screen says schools are not available', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server), const SchoolJoinScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('school-join-off')), findsOneWidget);
      expect(server.calls, isEmpty);
    });
  });

  group('People cards', () {
    testWidgets('a class shows only in Your classes, never in Your groups', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(age: 'teen', inClass: true),
        'get_my_schools': (_) => _studentSchools(),
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Algebra 9B at Hill School'), findsOneWidget);
      expect(find.text('Teachers: Ms Tess'), findsOneWidget);
      expect(find.text(schoolTeachersSeeLine), findsOneWidget);
      expect(find.byKey(const ValueKey('people-my-share-$_class')), findsNothing);
      expect(find.byKey(const ValueKey('people-group-$_class')), findsNothing);
      // A teenager can't set up a school.
      expect(find.byKey(const ValueKey('people-school-request')), findsNothing);
    });

    testWidgets('an adult asks to set up a school', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => {'enabled': true, 'age': 'adult', 'schools': [], 'classes': []},
        'request_school': (_) => {'organisation_id': _school, 'status': 'waiting'},
      });
      await tester.pumpWidget(_routed(
          peopleOverrides(server, schools: true, displayName: 'Owen'),
          const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-school-request')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('people-school-name')), 'Hill School');
      await tester.enterText(
          find.byKey(const ValueKey('people-school-legal-name')), 'Hill School District 4');
      await tester.tap(find.byKey(const ValueKey('people-school-authority')));
      await tester.tap(find.widgetWithText(FilledButton, 'Set up'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('request_school'), [
        {
          'p_name': 'Hill School',
          'p_legal_name': 'Hill School District 4',
          'p_display_name': 'Owen',
          'p_has_authority': true,
        },
      ]);
    });

    testWidgets('a waiting school says what happens next and offers nothing else', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => _ownerSchools(status: 'waiting', usable: false),
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-school-waiting')), findsOneWidget);
      expect(find.byKey(const ValueKey('people-school-make-class-$_school')), findsNothing);
      expect(find.text('Cancel this request'), findsOneWidget);
    });

    testWidgets('the owner makes a one-use teacher link', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => _ownerSchools(),
        'create_school_teacher_code': (_) => {'code': 'TEACH-1234', 'expires_at': null},
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true), const PeopleScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-school-staff-$_tess')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-school-add-teacher-$_school')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-school-make-link')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_school_teacher_code'), [
        {'p_organisation': _school},
      ]);
      final link = tester.widget<SelectableText>(
          find.byKey(const ValueKey('people-school-link')));
      expect(link.data, contains('#/progress/people/school-join?code=TEACH-1234'));
    });

    testWidgets('ending the agreement needs END typed', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => _ownerSchools(),
        'end_school_agreement': (_) => {'status': 'ended'},
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true), const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-school-end-$_school')));
      await tester.pumpAndSettle();
      expect(
        find.text('This deletes every class at Hill School and everything '
            "teachers can see. Students keep their own progress. It can't be "
            'undone. Type END to confirm.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('people-school-end-go')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('end_school_agreement'), isEmpty);
      expect(find.text('Type END to confirm.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('people-school-end-confirm')), 'END');
      await tester.tap(find.byKey(const ValueKey('people-school-end-go')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('end_school_agreement'), [
        {'p_organisation': _school, 'p_confirm': 'END'},
      ]);
    });

    testWidgets('the owner makes a class with chosen courses', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_my_people': (_) => _overview(),
        'get_my_schools': (_) => _ownerSchools(),
        'create_school_class': (_) => {'class_id': _class},
      });
      await tester.pumpWidget(_routed(
          peopleOverrides(server, schools: true, contexts: _learning),
          const PeopleScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-school-make-class-$_school')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('people-class-name')), 'Algebra 9B');
      await tester.tap(find.byKey(const ValueKey('people-class-save')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_school_class'), isEmpty);
      await tester.tap(find.byKey(const ValueKey('people-class-course-$_algebra')));
      await tester.tap(find.byKey(const ValueKey('people-class-save')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_school_class'), [
        {
          'p_organisation': _school,
          'p_name': 'Algebra 9B',
          'p_courses': [
            {'root_type': 'course', 'root_id': _algebra},
          ],
        },
      ]);
      expect(find.text('class $_class'), findsOneWidget);
    });
  });

  group('teacher screens', () {
    testWidgets('the class list: purpose line, students by name, no scores', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({'get_school_class': (_) => _classView()});
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true),
          const SchoolClassScreen(classId: _class)));
      await tester.pumpAndSettle();
      expect(find.text(schoolPurposeLine), findsOneWidget);
      final ada = tester.getTopLeft(find.byKey(const ValueKey('school-student-$_ada')));
      final sam = tester.getTopLeft(find.byKey(const ValueKey('school-student-$_sam')));
      expect(ada.dy, lessThan(sam.dy));
      expect(find.textContaining('Suggestions done: 1 of 2'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining('score'), findsNothing);
      expect(find.textContaining('behind'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('school-student-$_sam')));
      await tester.pumpAndSettle();
      expect(find.text('student $_sam'), findsOneWidget);
    });

    testWidgets('a suggestion to the class goes to every student', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_school_class': (_) => _classView(),
        'suggest_to_school_class': (_) => {'sent_to': 2},
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true),
          const SchoolClassScreen(classId: _class)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('school-class-suggest-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('school-suggest-item')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Algebra 1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('school-suggest-send')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('suggest_to_school_class'), [
        {
          'p_class': _class,
          'p_student': null,
          'p_item_kind': 'course',
          'p_item_id': _algebra,
          'p_note': null,
          'p_due_on': null,
        },
      ]);
      expect(find.text('Suggested to 2 students'), findsOneWidget);
    });

    testWidgets('the owner who does not teach sees no suggest or code buttons', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({'get_school_class': (_) => _classView(iTeach: false)});
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true),
          const SchoolClassScreen(classId: _class)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('school-class-suggest-all')), findsNothing);
      expect(find.byKey(const ValueKey('school-class-new-code')), findsNothing);
    });

    testWidgets('a refusal shows in plain words', (tester) async {
      final server = FakePeopleServer({
        'get_school_class': FakePeopleServer.refuse('school_not_active'),
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true),
          const SchoolClassScreen(classId: _class)));
      await tester.pumpAndSettle();
      expect(find.text("This school can't do this until its agreement is in place."),
          findsOneWidget);
    });

    testWidgets('one student: activity, topics with questions on tap, a note', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_school_class': (_) => _classView(),
        'get_school_student_summary': (_) => _studentSummary(),
        'get_school_student_concept_questions': (_) => [
          {'kind': 'question', 'prompt': 'Solve 2x + 3 = 7', 'missed_at': null},
        ],
        'add_school_note': (_) => {'note_id': 'n1'},
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true),
          const SchoolStudentScreen(classId: _class, studentId: _sam)));
      await tester.pumpAndSettle();
      expect(find.text(schoolPurposeLine), findsOneWidget);
      expect(find.text('Days studied this week: 3'), findsOneWidget);
      expect(find.textContaining('Started · from you'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      await tester.tap(find.text('Linear equations'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('get_school_student_concept_questions'), [
        {'p_class': _class, 'p_student': _sam, 'p_concept': _concept},
      ]);
      expect(find.text('• Solve 2x + 3 = 7'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('school-student-note')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('school-note-body')), 'Good work');
      await tester.tap(find.byKey(const ValueKey('school-note-send')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('add_school_note'), [
        {'p_class': _class, 'p_student': _sam, 'p_body': 'Good work'},
      ]);
    });

    testWidgets('topics without questions are plain rows', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_school_class': (_) => _classView(),
        'get_school_student_summary': (_) => _studentSummary(showsQuestions: false),
      });
      await tester.pumpWidget(_routed(peopleOverrides(server, schools: true),
          const SchoolStudentScreen(classId: _class, studentId: _sam)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('school-topic-$_concept')), findsNothing);
      expect(find.text('Linear equations'), findsOneWidget);
    });
  });

  group('join screen', () {
    Map<String, dynamic> preview({String kind = 'student', String age = 'teen'}) => {
          'status': 'ok',
          'kind': kind,
          'school_name': 'Hill School',
          'class_name': kind == 'student' ? 'Algebra 9B' : null,
          'teachers': kind == 'student'
              ? [
                  {'user_id': _tess, 'display_name': 'Ms Tess'},
                ]
              : [],
          'courses': kind == 'student' ? [_course(_algebra, 'Algebra 1')] : [],
          'age': age,
          'already_in': false,
        };

    testWidgets('a guest is asked to sign in first', (tester) async {
      final server = FakePeopleServer();
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, hasAccount: false, schools: true),
          const SchoolJoinScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('school-join-sign-in')), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('under 13 is refused', (tester) async {
      final server = FakePeopleServer({'preview_school_code': (_) => preview(age: 'too_young')});
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, schools: true), const SchoolJoinScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.text('Classes are for students 13 and over.'), findsOneWidget);
      expect(find.byKey(const ValueKey('school-join-go')), findsNothing);
    });

    testWidgets('a student sees what teachers will see, then joins', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'preview_school_code': (_) => preview(),
        'join_school': (_) => {'status': 'joined', 'kind': 'student', 'class_id': _class},
      });
      await tester.pumpWidget(_routed(
          peopleOverrides(server, schools: true), const SchoolJoinScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.text('Join Algebra 9B at Hill School?'), findsOneWidget);
      expect(
        find.text('Your teachers (Ms Tess) will see when you last studied, how '
            'many days you studied this week, how their suggestions are going, '
            "and the topics you keep missing in this class's courses. They "
            "won't see your answers, your scores or anything else you learn."),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('school-join-go')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('join_school'), [
        {'p_code': 'abc', 'p_display_name': 'Sam'},
      ]);
      expect(find.text('people home'), findsOneWidget);
    });

    testWidgets('a teacher code needs an adult', (tester) async {
      final server = FakePeopleServer({'preview_school_code': (_) => preview(kind: 'teacher')});
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, schools: true), const SchoolJoinScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('school-join-adults-only')), findsOneWidget);
    });

    testWidgets('an ended code says so', (tester) async {
      final server = FakePeopleServer({'preview_school_code': (_) => {'status': 'invalid'}});
      await tester.pumpWidget(peopleApp(
          peopleOverrides(server, schools: true), const SchoolJoinScreen(code: 'abc')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('school-join-invalid')), findsOneWidget);
    });
  });

  group('Admin › Schools', () {
    Map<String, dynamic> admin({bool review = false}) => {
          'review': review
              ? {'reviewer': 'A. Lawyer', 'reference': 'Letter 2027-01-05', 'recorded_at': '2027-01-05T00:00:00Z'}
              : null,
          'switch_on': false,
          'schools': [
            {
              'id': _agreement,
              'organisation_id': _school,
              'school_name': 'Hill School',
              'school_legal_name': 'Hill School District 4',
              'requested_by_name': 'Owen',
              'requested_at': '2027-01-02T00:00:00Z',
              'status': 'waiting',
              'class_count': 0,
            },
          ],
        };

    testWidgets('without a review, no agreement can be recorded', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({'get_school_requests': (_) => admin()});
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const SchoolAgreementsScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-schools-record-review')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-school-record-$_agreement')), findsNothing);
    });

    testWidgets('with a review, the signed agreement is recorded', (tester) async {
      await _tall(tester);
      final server = FakePeopleServer({
        'get_school_requests': (_) => admin(review: true),
        'record_school_agreement': (_) => {'status': 'active'},
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const SchoolAgreementsScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-schools-record-review')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('admin-school-record-$_agreement')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('admin-schools-field-0')), 'Pat Head');
      await tester.enterText(find.byKey(const ValueKey('admin-schools-field-1')), 'Principal');
      await tester.enterText(find.byKey(const ValueKey('admin-schools-field-2')), '1.0');
      await tester.enterText(find.byKey(const ValueKey('admin-schools-field-3')), 'Signed 2027-01-10');
      await tester.tap(find.byKey(const ValueKey('admin-schools-submit')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('record_school_agreement'), [
        {
          'p_agreement': _agreement,
          'p_signatory_name': 'Pat Head',
          'p_signatory_title': 'Principal',
          'p_agreement_version': '1.0',
          'p_reference': 'Signed 2027-01-10',
          'p_ends_on': null,
        },
      ]);
    });

    testWidgets('someone who is not an administrator is refused', (tester) async {
      final server = FakePeopleServer({
        'get_school_requests': FakePeopleServer.refuse('administrator_required'),
      });
      await tester.pumpWidget(peopleApp(peopleOverrides(server), const SchoolAgreementsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Only an administrator can do this.'), findsOneWidget);
    });
  });

  group('service', () {
    test('a server refusal becomes a PeopleProblem with its code', () async {
      final service = SchoolService.withRpc((fn, params) async =>
          throw const PostgrestException(message: 'too_young', code: 'P0001'));
      expect(
        () => service.join(code: 'x', displayName: 'Sam'),
        throwsA(isA<PeopleProblem>().having((p) => p.code, 'code', 'too_young')),
      );
    });

    test('dates go as plain days', () async {
      Map<String, dynamic>? sent;
      final service = SchoolService.withRpc((fn, params) async {
        sent = params;
        return {'sent_to': 1};
      });
      await service.suggest(
        classId: _class,
        studentId: _sam,
        item: const PeopleItem(kind: 'course', id: _algebra, title: 'Algebra 1'),
        dueOn: DateTime(2027, 3, 4, 15, 30),
      );
      expect(sent!['p_due_on'], '2027-03-04');
    });

    test('every refusal the server sends has plain words', () {
      for (final code in [
        'account_required', 'feature_disabled', 'school_not_active', 'invalid_code',
        'invalid_name', 'too_young', 'student_here', 'staff_here', 'class_full',
        'authority_needed', 'invalid_school', 'too_many_schools', 'too_many_codes',
        'invalid_class', 'too_many_classes', 'not_allowed', 'item_not_available',
        'course_not_in_group', 'invalid_assignment', 'too_many_notes', 'invalid_note',
        'confirmation_required', 'administrator_required', 'legal_review_required',
        'review_details_required', 'agreement_details_required', 'not_waiting',
      ]) {
        expect(schoolProblemText(PeopleProblem(code)),
            isNot("That didn't work. Check your connection and try again."),
            reason: code);
      }
    });
  });
}
