import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/companion_outcome_screen.dart';

void main() {
  final calls = <String, Map<String, dynamic>>{};

  Map<String, dynamic> report({bool small = false, bool gapChecks = true}) => {
    'target_version_id': 'v1',
    'goal_learners': small ? null : 40,
    'goal_learners_status': small ? 'small_cohort_suppressed' : 'ok',
    'with_outside_resource': small ? null : 12,
    'outside_resource_share': small ? null : 0.3,
    'outside_resource_status': small ? 'small_cohort_suppressed' : 'ok',
    'mapping': small
        ? {'status': 'small_cohort_suppressed'}
        : {
            'status': 'ok',
            'listed_only': 0,
            'ticked_objectives': 5,
            'outline_word_match': 7,
            'outline_own_ai': 0,
          },
    'studied_then_checked': small
        ? {'status': 'small_cohort_suppressed'}
        : {
            'status': 'ok',
            'studied_pairs': 30,
            'checked_within_7_days': 18,
            'checked_share': 0.6,
            'mean_check_score': 0.725,
          },
    'gap_offers_opened': small
        ? {'status': 'small_cohort_suppressed', 'check_status': 'small_cohort_suppressed'}
        : {
            'status': 'ok',
            'learners_who_opened': 9,
            'objectives_opened': 21,
            'check_status': gapChecks ? 'ok' : 'small_cohort_suppressed',
            'checkable_objectives_opened': gapChecks ? 10 : null,
            'checked_within_7_days': gapChecks ? 6 : null,
            'checked_share': gapChecks ? 0.6 : null,
          },
    'return_after_break': small
        ? {'status': 'small_cohort_suppressed'}
        : {
            'status': 'ok',
            'learners_with_break': 12,
            'returned': 7,
            'still_away': 5,
            'returned_share': 0.583,
          },
    'not_measured': [
      {
        'measure': 'readiness with and without outside resources',
        'reason': 'not defined yet',
      },
    ],
  };

  Future<void> pump(
    WidgetTester tester, {
    bool small = false,
    bool fails = false,
    bool gapChecks = true,
    bool olderServer = false,
  }) async {
    calls.clear();
    // Tall enough for every section: the list builds only what is on screen.
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: CompanionOutcomeScreen(
          loadVersions: () async => [
            {'id': 'v1', 'label': 'CLEP College Algebra · 2026'},
          ],
          rpc: (fn, params) async {
            calls[fn] = params;
            if (fails) throw StateError('forbidden');
            final r = report(small: small, gapChecks: gapChecks);
            if (olderServer) {
              r.remove('gap_offers_opened');
              r.remove('return_after_break');
            }
            return r;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the grouped counts for the chosen goal', (tester) async {
    await pump(tester);
    expect(calls['get_companion_outcome_report'], {
      'p_target_version_id': 'v1',
    });
    expect(find.text('Learners on this goal: 40'), findsOneWidget);
    expect(find.text('With an outside resource: 12 (30%)'), findsOneWidget);
    expect(find.text('Pasted an outline: 7'), findsOneWidget);
    expect(
      find.text('Followed by a LearningApp check within 7 days: 18 (60%)'),
      findsOneWidget,
    );
    expect(find.text('Mean check score: 73%'), findsOneWidget);
    expect(find.textContaining('readiness with and without'), findsOneWidget);
    expect(find.textContaining('It proves no effect'), findsOneWidget);
  });

  testWidgets('shows gaps opened and who came back after a break', (tester) async {
    await pump(tester);
    expect(find.text('Learners who opened a LearningApp lesson from a gap: 9'), findsOneWidget);
    expect(find.text('Objectives opened that way: 21'), findsOneWidget);
    expect(
      find.text('Of 10 with checks available, followed by a LearningApp check within 7 days: 6 (60%)'),
      findsOneWidget,
    );
    expect(find.text('Learners with such a break: 12'), findsOneWidget);
    expect(find.text('Came back: 7 (58%)'), findsOneWidget);
    expect(find.text('Still away: 5'), findsOneWidget);
  });

  testWidgets('a withheld follow-up is said to be withheld, not shown as nothing', (tester) async {
    await pump(tester, gapChecks: false);
    expect(find.text('Objectives opened that way: 21'), findsOneWidget);
    expect(find.textContaining('Followed by a check: fewer than 5'), findsOneWidget);
    expect(find.textContaining('with checks available, followed'), findsNothing);
  });

  testWidgets('withheld new groups show no number', (tester) async {
    await pump(tester, small: true);
    expect(find.byKey(const Key('outcome-gaps')), findsOneWidget);
    expect(find.byKey(const Key('outcome-breaks')), findsOneWidget);
    expect(find.textContaining('Came back'), findsNothing);
    expect(find.textContaining('who opened'), findsNothing);
  });

  testWidgets('a server without the new groups shows neither of them', (tester) async {
    await pump(tester, olderServer: true);
    expect(find.text('Learners on this goal: 40'), findsOneWidget);
    expect(find.byKey(const Key('outcome-gaps')), findsNothing);
    expect(find.byKey(const Key('outcome-breaks')), findsNothing);
  });

  testWidgets('says plainly when a group is too small to show', (tester) async {
    await pump(tester, small: true);
    expect(
      find.textContaining('Learners on this goal: fewer than 5'),
      findsOneWidget,
    );
    expect(find.textContaining('Breakdown fewer than 5'), findsOneWidget);
    // Studied-then-checked, gaps opened and back after a break.
    expect(find.textContaining('Counts fewer than 5'), findsNWidgets(3));
    expect(find.textContaining('40'), findsNothing);
  });

  testWidgets('a refusal from the server says who may read it', (tester) async {
    await pump(tester, fails: true);
    expect(find.textContaining('Admins and moderators only'), findsOneWidget);
  });
}
