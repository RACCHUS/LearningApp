import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/taxonomy/taxonomy.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/taxonomy_provider.dart';
import 'package:learning_pwa/screens/taxonomy/occupation_detail_screen.dart';

const _electricians = OccupationNode(
  id: 'occ-47-2111',
  code: '47-2111',
  title: 'Electricians',
  level: 'detailed_occupation',
  taxonomySystem: 'bls_soc',
  taxonomyVersion: '2018',
);

void main() {
  testWidgets('OccupationDetailScreen renders occupation details and crosswalks',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Offline sample goals; the lessons check can't run without a
          // backend, so it reports "unknown" and every goal can be started.
          targetIdsWithContentProvider.overrideWith((ref) async => null),
        ],
        child: const MaterialApp(
          home: OccupationDetailScreen(occupationCode: '15-1252'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify header and codes
    expect(find.text('15-1252'), findsOneWidget);
    expect(find.text('Software Developers'), findsAtLeastNWidgets(1));
    expect(find.text('DETAILED OCCUPATION'), findsOneWidget);

    // Verify Job Zone
    expect(
      find.textContaining('Job Zone 4: Considerable Preparation Needed'),
      findsOneWidget,
    );
    expect(
      find.textContaining('four-year bachelor\'s degree'),
      findsOneWidget,
    );

    // Verify Aligned Learning Targets section
    expect(find.text('Goals you can study here'), findsOneWidget);
    expect(find.text('B.S. in Computer Science'), findsOneWidget);
    expect(find.text('Software Engineer Career Path'), findsOneWidget);
    expect(find.text('Start Learning'), findsAtLeastNWidgets(1));
    expect(find.text('Outline'), findsAtLeastNWidgets(1));

    // Verify CIP crosswalk section
    expect(
      find.textContaining('Crosswalked Educational Programs'),
      findsOneWidget,
    );
    expect(find.text('CIP 11.0701'), findsOneWidget);

    // Verify pedagogical safeguards notice
    expect(
      find.textContaining('Crosswalk alignments derive from published federal qualitative matrices'),
      findsOneWidget,
    );
  });

  // With a live backend an occupation with nothing linked must say so, and a
  // failed lookup must say it failed: never the offline computing samples.
  testWidgets('no linked goals shows the empty state, not sample goals',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          occupationByCodeProvider('47-2111')
              .overrideWith((ref) async => _electricians),
          targetsForOccupationProvider('47-2111')
              .overrideWith((ref) async => const []),
          cipCrosswalksForOccupationProvider('47-2111')
              .overrideWith((ref) async => const []),
          goalFinderRequestsEnabledProvider.overrideWithValue(false),
        ],
        child: const MaterialApp(
          home: OccupationDetailScreen(occupationCode: '47-2111'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Electricians'), findsAtLeastNWidgets(1));
    expect(
      find.text('LearningApp has no goals linked to this job yet.'),
      findsOneWidget,
    );
    expect(find.textContaining('Computer Science'), findsNothing);
    expect(find.textContaining('Software Engineer'), findsNothing);
    expect(find.textContaining('CIP 11.0701'), findsNothing);
    // Nothing to study, but with content.goal_finder_requests off nothing
    // about Ask us to add this shows (FIO-6).
    expect(find.text('Ask us to add this'), findsNothing);
    expect(find.text('Added since someone asked'), findsNothing);
    expect(find.textContaining('Tell us, and'), findsNothing);
  });

  testWidgets('failed sections show a retry message, not raw errors',
      (tester) async {
    var targetCalls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          occupationByCodeProvider('47-2111')
              .overrideWith((ref) async => _electricians),
          targetsForOccupationProvider('47-2111').overrideWith((ref) async {
            targetCalls++;
            throw Exception('PostgrestException(code: 42703)');
          }),
          cipCrosswalksForOccupationProvider('47-2111')
              .overrideWith((ref) async => throw Exception('boom')),
        ],
        child: const MaterialApp(
          home: OccupationDetailScreen(occupationCode: '47-2111'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Couldn't load the learning goals for this job."),
        findsOneWidget);
    expect(find.text("Couldn't load the programs for this job."),
        findsOneWidget);
    expect(find.textContaining('PostgrestException'), findsNothing);
    expect(find.textContaining('boom'), findsNothing);

    expect(targetCalls, 1);
    await tester.tap(find.text('Try again').first);
    await tester.pumpAndSettle();
    expect(targetCalls, 2);
  });

  testWidgets('a failed occupation lookup is not shown as "not found"',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          occupationByCodeProvider('47-2111')
              .overrideWith((ref) async => throw Exception('offline')),
          targetsForOccupationProvider('47-2111')
              .overrideWith((ref) async => const []),
          cipCrosswalksForOccupationProvider('47-2111')
              .overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: OccupationDetailScreen(occupationCode: '47-2111'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining("Couldn't load this job."), findsOneWidget);
    expect(find.textContaining('not found'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('a linked goal with no lessons cannot be started from here',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          occupationByCodeProvider('47-2111')
              .overrideWith((ref) async => _electricians),
          targetsForOccupationProvider('47-2111').overrideWith(
            (ref) async => const [
              OccupationTargetLink(
                targetId: 'with-lessons',
                targetTitle: 'Electrical basics',
                targetSlug: 'with-lessons',
              ),
              OccupationTargetLink(
                targetId: 'empty',
                targetTitle: 'Electrician licence',
                targetSlug: 'empty',
                fieldRole: 'supporting',
              ),
            ],
          ),
          cipCrosswalksForOccupationProvider('47-2111')
              .overrideWith((ref) async => const []),
          targetIdsWithContentProvider
              .overrideWith((ref) async => {'with-lessons'}),
        ],
        child: const MaterialApp(
          home: OccupationDetailScreen(occupationCode: '47-2111'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final withLessons = find.byKey(const Key('occupation-goal-with-lessons'));
    final empty = find.byKey(const Key('occupation-goal-empty'));
    expect(
      find.descendant(of: withLessons, matching: find.text('Start Learning')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: empty, matching: find.text('Start Learning')),
      findsNothing,
    );
    expect(
      find.descendant(of: empty, matching: find.text('Outline')),
      findsNothing,
    );
    expect(
      find.descendant(of: empty, matching: find.text('No lessons here yet.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: empty, matching: find.text('Open goal')),
      findsOneWidget,
    );
    expect(find.text('Main goal'), findsOneWidget);
    expect(find.text('Related goal'), findsOneWidget);
  });
}
