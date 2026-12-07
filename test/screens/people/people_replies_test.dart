import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/governance/moderation_report.dart';
import 'package:learning_pwa/models/people/people_reply_models.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/screens/people/person_summary_screen.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

import '../../support/fake_people_server.dart';

// Manager mode Phase 4 (people.note_replies): replies, report and block.

const _family = 'aaaaaaaa-0000-4000-8000-000000000001';
const _mum = 'bbbbbbbb-0000-4000-8000-000000000001';
const _me = 'bbbbbbbb-0000-4000-8000-000000000002';
const _ben = 'bbbbbbbb-0000-4000-8000-000000000003';
const _note = 'eeeeeeee-0000-4000-8000-000000000001';

Map<String, dynamic> _member(String id, String name,
        {bool me = false,
        bool iSee = false,
        bool theySee = false,
        bool myGuardian = false,
        bool myTeen = false,
        bool teen = false}) =>
    {
      'user_id': id,
      'display_name': name,
      'is_me': me,
      'is_owner': false,
      'manages': true,
      'learns': true,
      'is_teen': teen,
      'is_my_guardian': myGuardian,
      'is_my_teen': myTeen,
      'i_see_them': iSee,
      'they_see_me': theySee,
    };

/// Sam in "Family": Mum sees Sam and left a note; Sam helps Ben.
Map<String, dynamic> _overview({String age = 'adult', bool mumIsGuardian = false}) => {
      'age': age,
      'groups': [
        {
          'id': _family,
          'name': 'Family',
          'style': 'together',
          'my_display_name': 'Sam',
          'i_own': false,
          'i_manage': true,
          'i_learn': true,
          'guardian_here': mumIsGuardian,
          'my_share': {'scope': 'all', 'courses': []},
          'members': [
            _member(_mum, 'Mum', theySee: true, myGuardian: mumIsGuardian),
            _member(_me, 'Sam', me: true),
            _member(_ben, 'Ben', iSee: true),
          ],
          'teen_approvals': [],
          'open_invites': [],
        },
      ],
      'notes': [
        {
          'id': _note,
          'group_id': _family,
          'from_name': 'Mum',
          'body': 'Well done on fractions',
          'created_at': '2026-12-06T10:00:00Z',
          'seen_at': '2026-12-06T11:00:00Z',
        },
      ],
    };

Map<String, Object? Function(Map<String, dynamic>?)> _answers({
  String age = 'adult',
  bool mumIsGuardian = false,
  bool canReply = true,
  List<Map<String, dynamic>> replies = const [],
  List<Map<String, dynamic>> blocks = const [],
  List<Map<String, dynamic>> unseen = const [],
}) =>
    {
      'get_my_people': (_) => _overview(age: age, mumIsGuardian: mumIsGuardian),
      'get_my_assignments': (_) => <Object>[],
      'get_my_note_replies': (_) => [
            {
              'note_id': _note,
              'can_reply': canReply,
              'can_block': !mumIsGuardian,
              'replies': replies,
            },
          ],
      'get_my_blocks': (_) => blocks,
      'get_my_unseen_note_reply_counts': (_) => unseen,
      'reply_to_manager_note': (_) => {'reply_id': 'r9'},
      'report_people_message': (_) => {'report_id': 'm1', 'blocked': false},
      'block_person_from_message': (_) => {'blocked': true},
      'unblock_person': (_) => {'unblocked': true},
    };

Future<FakePeopleServer> _open(
  WidgetTester tester,
  Map<String, Object? Function(Map<String, dynamic>?)> answers, {
  bool replies = true,
}) async {
  final server = FakePeopleServer(answers);
  await tester.pumpWidget(
      peopleApp(peopleOverrides(server, replies: replies), const PeopleScreen()));
  await tester.pumpAndSettle();
  return server;
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('people-message-menu-$_note')));
  await tester.pumpAndSettle();
}

void main() {
  group('Learner side', () {
    testWidgets('with replies off, a note is as before and nothing is asked',
        (tester) async {
      final server = await _open(tester, _answers(), replies: false);
      expect(find.text('Well done on fractions'), findsOneWidget);
      expect(find.byKey(const ValueKey('people-note-reply-$_note')), findsNothing);
      expect(find.byKey(const ValueKey('people-message-menu-$_note')), findsNothing);
      expect(find.byKey(const ValueKey('people-blocked-list')), findsNothing);
      for (final fn in [
        'get_my_note_replies',
        'get_my_blocks',
        'get_my_unseen_note_reply_counts',
      ]) {
        expect(server.paramsOf(fn), isEmpty, reason: fn);
      }
    });

    testWidgets('shows my replies and sends a quick reply', (tester) async {
      final server = await _open(
          tester,
          _answers(replies: [
            {'id': 'r1', 'body': 'Thanks!', 'seen': true},
          ]));
      expect(find.text('You replied: Thanks!'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('people-note-reply-$_note')));
      await tester.pumpAndSettle();
      expect(find.text('Reply to Mum'), findsOneWidget);
      expect(find.byKey(const ValueKey('people-reply-teen-line')), findsNothing);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('people-reply-send')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('reply_to_manager_note'),
          [{'p_note': _note, 'p_body': 'Got it'}]);
      expect(find.text('Reply to Mum'), findsNothing);
    });

    testWidgets('an empty reply is not sent', (tester) async {
      final server = await _open(tester, _answers());
      await tester.tap(find.byKey(const ValueKey('people-note-reply-$_note')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-reply-send')));
      await tester.pumpAndSettle();
      expect(find.text('Write a few words first.'), findsOneWidget);
      expect(server.paramsOf('reply_to_manager_note'), isEmpty);
    });

    testWidgets('no Reply once the server says no more', (tester) async {
      await _open(tester, _answers(canReply: false));
      expect(find.byKey(const ValueKey('people-note-reply-$_note')), findsNothing);
      expect(find.byKey(const ValueKey('people-message-menu-$_note')), findsOneWidget);
    });

    testWidgets('a teenager is told their parent sees replies, cannot block '
        'their parent, and may say it feels unsafe', (tester) async {
      await _open(tester, _answers(age: 'teen', mumIsGuardian: true));
      await tester.tap(find.byKey(const ValueKey('people-note-reply-$_note')));
      await tester.pumpAndSettle();
      expect(find.text('Your parent or guardian can see your replies.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await _openMenu(tester);
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Block Mum'), findsNothing);
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(find.text('Makes me feel unsafe'), findsOneWidget);
      expect(find.byKey(const ValueKey('people-report-also-block')), findsNothing);
    });

    testWidgets('reports a note with a reason and blocks the writer too',
        (tester) async {
      final server = await _open(tester, _answers());
      await _openMenu(tester);
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(find.text('Report this note'), findsOneWidget);
      expect(find.text('Makes me feel unsafe'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('people-report-send')));
      await tester.pumpAndSettle();
      expect(find.text('Choose what is wrong.'), findsOneWidget);
      expect(server.paramsOf('report_people_message'), isEmpty);

      await tester.tap(find.text('Unkind or upsetting'));
      await tester.tap(find.byKey(const ValueKey('people-report-also-block')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('people-report-send')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('report_people_message'), [
        {
          'p_kind': 'note',
          'p_id': _note,
          'p_reason': 'harassment',
          'p_details': null,
          'p_also_block': true,
        }
      ]);
      expect(find.text("Thanks. It's been removed and the app's owner will look at it."),
          findsOneWidget);
    });

    testWidgets('blocks only after confirming', (tester) async {
      final server = await _open(tester, _answers());
      await _openMenu(tester);
      await tester.tap(find.text('Block Mum'));
      await tester.pumpAndSettle();
      expect(find.text('Block Mum?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.paramsOf('block_person_from_message'), isEmpty);

      await _openMenu(tester);
      await tester.tap(find.text('Block Mum'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-block-confirm')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('block_person_from_message'),
          [{'p_kind': 'note', 'p_id': _note}]);
      expect(find.text('Blocked Mum.'), findsOneWidget);
    });

    testWidgets('lists people I blocked and unblocks them', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = await _open(
          tester,
          _answers(blocks: [
            {'user_id': _ben, 'display_name': 'Ben', 'created_at': '2026-12-06T10:00:00Z'},
            {'user_id': _mum, 'display_name': null},
          ]));
      expect(find.text('People you blocked'), findsOneWidget);
      expect(find.text('Someone you blocked'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-unblock-$_ben')));
      await tester.pumpAndSettle();
      expect(server.paramsOf('unblock_person'), [{'p_person': _ben}]);
    });

    testWidgets('says when someone I help has replied', (tester) async {
      await _open(
          tester,
          _answers(unseen: [
            {'group_id': _family, 'learner_id': _ben, 'count': 2},
          ]));
      expect(find.text('Family · New reply'), findsOneWidget);
    });
  });

  group('Manager side', () {
    Map<String, dynamic> summary() => {
          'display_name': 'Ben',
          'scope': 'all',
          'courses': [],
          'activity': {'last_studied_at': null, 'days_last_7': 0},
          'assignments': [],
          'missed_concepts': [],
          'notes': [
            {'id': 'n1', 'from_name': 'Sam', 'mine': true, 'body': 'Keep going', 'seen': true},
            {'id': 'n2', 'from_name': 'Mum', 'mine': false, 'body': 'From Mum', 'seen': true},
          ],
        };

    Future<FakePeopleServer> openSummary(WidgetTester tester,
        {bool replies = true}) async {
      final server = FakePeopleServer({
        'get_manager_learner_summary': (_) => summary(),
        'get_my_people': (_) => _overview(),
        'get_manager_note_replies': (_) => [
              {'id': 'r1', 'note_id': 'n1', 'body': 'Thanks!', 'seen': false,
               'to_me': true, 'to_name': 'Sam'},
              {'id': 'r2', 'note_id': 'n2', 'body': 'ok', 'seen': false,
               'to_me': false, 'to_name': 'Mum'},
            ],
        'mark_note_replies_seen': (_) => {'seen': 1},
      });
      await tester.pumpWidget(peopleApp(
        peopleOverrides(server, replies: replies),
        const PersonSummaryScreen(groupId: _family, learnerId: _ben),
      ));
      await tester.pumpAndSettle();
      return server;
    }

    testWidgets('shows replies under notes and marks mine seen', (tester) async {
      final server = await openSummary(tester);
      expect(find.text('Ben replied: Thanks!'), findsOneWidget);
      expect(find.text('Ben replied to Mum: ok'), findsOneWidget);
      expect(server.paramsOf('get_manager_note_replies'),
          [{'p_group': _family, 'p_learner': _ben}]);
      expect(server.paramsOf('mark_note_replies_seen'), [
        {'p_ids': ['r1']}
      ]);
      // Only a reply to me can be reported or blocked from here.
      expect(find.byKey(const ValueKey('people-message-menu-r1')), findsOneWidget);
      expect(find.byKey(const ValueKey('people-message-menu-r2')), findsNothing);
    });

    testWidgets('with replies off, no reply is asked for', (tester) async {
      final server = await openSummary(tester, replies: false);
      expect(find.text('Keep going'), findsOneWidget);
      expect(server.paramsOf('get_manager_note_replies'), isEmpty);
    });
  });

  group('Wording and parsing', () {
    test('new refusals read plainly', () {
      expect(peopleProblemText(const PeopleProblem('guardian_link')),
          contains("can't block your parent or guardian"));
      expect(peopleProblemText(const PeopleProblem('blocked')),
          contains('blocked the other'));
      expect(peopleProblemText(const PeopleProblem('too_many_replies')),
          contains('as many times as you can'));
    });

    test('the moderation queue knows Manager mode report types', () {
      for (final v in ['manager_note', 'manager_assignment', 'manager_note_reply']) {
        expect(ModerationTargetType.fromDb(v).isPeopleMessage, isTrue, reason: v);
      }
      expect(ModerationTargetType.lesson.isPeopleMessage, isFalse);
    });

    test('the service sends what the server expects and parses the answers',
        () async {
      final server = FakePeopleServer({
        'get_my_note_replies': (_) => [
              {
                'note_id': _note,
                'can_reply': true,
                'can_block': false,
                'replies': [
                  {'id': 'r1', 'body': 'hi', 'created_at': '2026-12-06T10:00:00Z', 'seen': true},
                ],
              },
            ],
        'get_reported_people_message': (_) => {
              'available': true,
              'kind': 'reply',
              'body': 'hi',
              'context_body': 'Well done',
              'author_was_teen': true,
            },
      });
      final s = server.service;
      final threads = await s.loadMyNoteThreads();
      expect(threads[_note]!.canReply, isTrue);
      expect(threads[_note]!.canBlock, isFalse);
      expect(threads[_note]!.replies.single.seen, isTrue);
      await s.reportMessage(
        kind: PeopleMessageKind.reply,
        id: 'r1',
        reason: PeopleReportReason.unsafe,
        details: 'x',
      );
      await s.blockPerson(_family, _ben);
      await s.unblockPerson(_ben);
      await s.markRepliesSeen(['r1']);
      final reported = await s.loadReportedMessage('m1');
      expect(reported.available, isTrue);
      expect(reported.contextBody, 'Well done');
      expect(reported.authorWasTeen, isTrue);
      expect(server.paramsOf('report_people_message'), [
        {
          'p_kind': 'reply',
          'p_id': 'r1',
          'p_reason': 'minor_safety',
          'p_details': 'x',
          'p_also_block': false,
        }
      ]);
      expect(server.paramsOf('block_person'), [{'p_group': _family, 'p_person': _ben}]);
      expect(server.paramsOf('unblock_person'), [{'p_person': _ben}]);
      expect(server.paramsOf('mark_note_replies_seen'), [
        {'p_ids': ['r1']}
      ]);
    });
  });
}
