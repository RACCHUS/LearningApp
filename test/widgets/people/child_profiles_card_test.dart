import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/people/child_profile_models.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/screens/people/child_profile_summary_screen.dart';
import 'package:learning_pwa/services/people/child_profile_service.dart';
import 'package:learning_pwa/services/people/family_device.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/widgets/people/child_profile_note.dart';
import 'package:learning_pwa/widgets/people/child_profiles_card.dart';

const _ana = 'dddddddd-0000-4000-8000-000000000001';
const _anaChild = 'cccccccc-0000-4000-8000-000000000001';
const _concept = 'eeeeeeee-0000-4000-8000-000000000001';

class _Server {
  _Server(this.answers);

  final Map<String, Object? Function(Map<String, dynamic>?)> answers;
  final calls = <({String fn, Map<String, dynamic>? params})>[];

  ChildProfileService get service => ChildProfileService.withRpc((fn, params) async {
        calls.add((fn: fn, params: params));
        final a = answers[fn];
        return a == null ? null : a(params);
      });

  List<Map<String, dynamic>?> paramsOf(String fn) =>
      [for (final c in calls) if (c.fn == fn) c.params];
}

Map<String, dynamic> _mine({bool enabled = true, List<Map<String, dynamic>> profiles = const []}) => {
      'enabled': enabled,
      'age_status': 'adult',
      'notice_version': 'child-profiles-2026-12-07',
      'profiles': profiles,
    };

Map<String, dynamic> _anaRow({bool started = true}) => {
      'id': _ana,
      'display_name': 'Ana',
      'child_id': started ? _anaChild : null,
      'age_years': 8,
      'started': started,
      'days_last_7': 2,
    };

Widget _app(_Server server, Widget home, {List<StoredChild> stored = const []}) =>
    ProviderScope(
      overrides: [
        childProfileServiceProvider.overrideWithValue(server.service),
        childProfilesOverviewProvider.overrideWith(
            (ref) => ref.read(childProfileServiceProvider).loadMine()),
        storedChildrenProvider.overrideWith((_) async => stored),
      ],
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: home))),
    );

void main() {
  group('ChildProfilesCard', () {
    testWidgets('shows nothing while the switch is off and there are no profiles',
        (tester) async {
      final server = _Server({'get_my_child_profiles': (_) => _mine(enabled: false)});
      await tester.pumpWidget(_app(server, const ChildProfilesCard()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('child-profiles-card')), findsNothing);
    });

    testWidgets('with the switch off a parent still sees and can delete a profile',
        (tester) async {
      final server = _Server({
        'get_my_child_profiles': (_) => _mine(enabled: false, profiles: [_anaRow()]),
      });
      await tester.pumpWidget(_app(server, const ChildProfilesCard()));
      await tester.pumpAndSettle();
      expect(find.text('Ana'), findsOneWidget);
      expect(find.byKey(const ValueKey('child-profiles-add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('child-profile-menu-$_ana')));
      await tester.pumpAndSettle();
      expect(find.text("Delete Ana's profile"), findsOneWidget);
      expect(find.text('Set up on this device'), findsNothing);
      expect(find.text('Rename'), findsNothing);
    });

    testWidgets('says where each profile is', (tester) async {
      final server = _Server({'get_my_child_profiles': (_) => _mine(profiles: [_anaRow()])});
      await tester.pumpWidget(_app(server, const ChildProfilesCard(),
          stored: const [StoredChild(childId: _anaChild, name: 'Ana')]));
      await tester.pumpAndSettle();
      expect(find.textContaining('On this device'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('child-profile-menu-$_ana')));
      await tester.pumpAndSettle();
      expect(find.text("Open Ana's profile"), findsOneWidget);
    });

    testWidgets('adding a child needs the consent and sends the notice version',
        (tester) async {
      final server = _Server({
        'get_my_child_profiles': (_) => _mine(),
        'create_child_profile': (_) => {'profile_id': _ana, 'code': 'one-time'},
      });
      await tester.pumpWidget(_app(server, const ChildProfilesCard()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('child-profiles-add')));
      await tester.pumpAndSettle();
      expect(find.text(childProfileNotice), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('child-add-name')), 'Ana');
      await tester.tap(find.byKey(const ValueKey('child-add-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('March').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('child-add-year')), '2018');
      await tester.tap(find.byKey(const ValueKey('child-add-save')));
      await tester.pumpAndSettle();
      expect(find.text('Tick the box to agree first.'), findsOneWidget);
      expect(server.paramsOf('create_child_profile'), isEmpty);

      await tester.ensureVisible(find.byKey(const ValueKey('child-add-consent')));
      await tester.tap(find.byKey(const ValueKey('child-add-consent')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('child-add-save')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('create_child_profile'), [
        {
          'p_display_name': 'Ana',
          'p_birth_year': 2018,
          'p_birth_month': 3,
          'p_consent': true,
          'p_notice_version': 'child-profiles-2026-12-07',
        }
      ]);
      // Then it asks before signing the parent out.
      expect(find.byKey(const ValueKey('child-start-dialog')), findsOneWidget);
      expect(find.text("Start Ana's profile on this device"), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
    });

    testWidgets('a child of 13 is told to use their own account', (tester) async {
      final server = _Server({
        'get_my_child_profiles': (_) => _mine(),
        'create_child_profile': (_) => throw const PeopleProblem('too_old'),
      });
      await tester.pumpWidget(_app(server, const ChildProfilesCard()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('child-profiles-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('child-add-name')), 'Ana');
      await tester.tap(find.byKey(const ValueKey('child-add-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('March').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('child-add-year')), '2010');
      await tester.ensureVisible(find.byKey(const ValueKey('child-add-consent')));
      await tester.tap(find.byKey(const ValueKey('child-add-consent')));
      await tester.tap(find.byKey(const ValueKey('child-add-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Children 13 and over can have their own account'),
          findsOneWidget);
    });

    testWidgets('delete asks for DELETE before calling the server', (tester) async {
      final server = _Server({
        'get_my_child_profiles': (_) => _mine(profiles: [_anaRow(started: false)]),
        'delete_child_profile': (_) => {'deleted': true, 'child_id': null},
      });
      await tester.pumpWidget(_app(server, const ChildProfilesCard()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('child-profile-menu-$_ana')));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Delete Ana's profile"));
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('child-delete-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('child-delete-typed')), 'DELETE');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(server.paramsOf('delete_child_profile'),
          [{'p_profile': _ana, 'p_confirmation': 'DELETE'}]);
      expect(find.text("Ana's profile was deleted."), findsOneWidget);
    });

    testWidgets('an old sign-in is asked to sign in again before deleting',
        (tester) async {
      final server = _Server({
        'get_my_child_profiles': (_) => _mine(profiles: [_anaRow()]),
        'delete_child_profile': (_) => throw const PeopleProblem('recent_sign_in_required'),
      });
      await tester.pumpWidget(_app(server, const ChildProfilesCard()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('child-profile-menu-$_ana')));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Delete Ana's profile"));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('child-delete-typed')), 'DELETE');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('child-delete-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('For safety, sign in again, then delete.'), findsOneWidget);
    });
  });

  group('ChildProfileSummaryScreen', () {
    testWidgets('shows activity, lessons and topics, with questions on tap',
        (tester) async {
      final server = _Server({
        'get_child_profile_summary': (_) => {
              'id': _ana,
              'display_name': 'Ana',
              'started': true,
              'age_years': 8,
              'activity': {'last_studied_at': null, 'days_last_7': 3},
              'lessons_finished': {'total': 4, 'last_30_days': 2},
              'missed_concepts': [
                {'concept_id': _concept, 'name': 'Fractions', 'missed_last_30_days': 2},
              ],
            },
        'get_child_profile_concept_questions': (_) => [
              {'kind': 'question', 'prompt': 'What is half of 4?'},
            ],
      });
      await tester.pumpWidget(ProviderScope(
        overrides: [childProfileServiceProvider.overrideWithValue(server.service)],
        child: const MaterialApp(home: ChildProfileSummaryScreen(profileId: _ana)),
      ));
      await tester.pumpAndSettle();
      expect(find.text("Ana's progress"), findsOneWidget);
      expect(find.text('Studied on 3 days in the last 7'), findsOneWidget);
      expect(find.text('Lessons finished: 4 (2 in the last 30 days)'), findsOneWidget);
      await tester.tap(find.text('Fractions'));
      await tester.pumpAndSettle();
      expect(find.text('• What is half of 4?'), findsOneWidget);
      expect(server.paramsOf('get_child_profile_concept_questions'),
          [{'p_profile': _ana, 'p_concept': _concept}]);
    });
  });

  group('ChildProfileNote', () {
    testWidgets("names the child's profile and offers only a parent's sign-in",
        (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          myChildStatusProvider.overrideWith((_) async =>
              const MyChildStatus(isChild: true, displayName: 'Ana')),
        ],
        child: const MaterialApp(home: Scaffold(body: ChildProfileNote())),
      ));
      await tester.pumpAndSettle();
      expect(find.text("This is Ana's profile."), findsOneWidget);
      expect(find.text('A parent can see your progress.'), findsOneWidget);
      expect(find.byKey(const ValueKey('child-parent-signs-in')), findsOneWidget);
    });

    testWidgets('shows nothing on an ordinary account', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          myChildStatusProvider.overrideWith((_) async => MyChildStatus.notChild),
        ],
        child: const MaterialApp(home: Scaffold(body: ChildProfileNote())),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('child-profile-note')), findsNothing);
    });
  });
}
