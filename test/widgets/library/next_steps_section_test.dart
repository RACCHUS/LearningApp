import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/widgets/library/next_steps_section.dart';

Widget _app({required bool guideOn, List<String>? opened}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(body: SingleChildScrollView(child: NextStepsSection())),
      ),
      GoRoute(
        path: '/lesson/:id',
        builder: (_, state) {
          opened?.add(state.pathParameters['id']!);
          return const Scaffold(body: Text('lesson page'));
        },
      ),
    ],
  );
  return ProviderScope(
    overrides: [jobSearchGuideEnabledProvider.overrideWithValue(guideOn)],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('hidden entirely while learning.job_search_guide is off', (tester) async {
    await tester.pumpWidget(_app(guideOn: false));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('library-next-steps')), findsNothing);
    expect(find.text('Next steps'), findsNothing);
    expect(find.text('Getting the job'), findsNothing);
  });

  testWidgets('shows Getting the job under Next steps and opens the lesson', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(_app(guideOn: true, opened: opened));
    await tester.pumpAndSettle();

    expect(find.text('Next steps'), findsOneWidget);
    expect(find.text('Getting the job'), findsOneWidget);
    expect(
      find.text('Job-search tips with the evidence behind them, interview practice and how to spot scams.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('library-next-steps-job-search-guide')));
    await tester.pumpAndSettle();
    expect(opened, [jobSearchGuideLessonId]);
    expect(find.text('lesson page'), findsOneWidget);
  });

  test('the switch fails closed', () async {
    const on = SiteFeatureSetting(enabled: true, maturity: 'experimental', revision: 1);
    const off = SiteFeatureSetting(enabled: false, maturity: 'experimental', revision: 1);
    // Without the snapshot runtime (SITE_FEATURE_RPC_READY) nothing turns on.
    expect(
      isSiteFeatureEnabled({SiteFeatureKeys.learningJobSearchGuide: on}, SiteFeatureKeys.learningJobSearchGuide,
          runtimeReady: false),
      isFalse,
    );
    expect(
      isSiteFeatureEnabled({SiteFeatureKeys.learningJobSearchGuide: off}, SiteFeatureKeys.learningJobSearchGuide,
          runtimeReady: true),
      isFalse,
    );
    expect(isSiteFeatureEnabled(const {}, SiteFeatureKeys.learningJobSearchGuide, runtimeReady: true), isFalse);
    expect(
      isSiteFeatureEnabled({SiteFeatureKeys.learningJobSearchGuide: on}, SiteFeatureKeys.learningJobSearchGuide,
          runtimeReady: true),
      isTrue,
    );

    final container = ProviderContainer(overrides: [
      siteFeatureSnapshotProvider.overrideWith((ref) async => {SiteFeatureKeys.learningJobSearchGuide: on}),
    ]);
    addTearDown(container.dispose);
    await container.read(siteFeatureSnapshotProvider.future);
    expect(container.read(jobSearchGuideEnabledProvider), SiteFeatureRuntime.snapshotEnabled);
  });
}
