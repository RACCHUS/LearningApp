import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/companion/goal_coverage.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/content_generation/coverage_matrix.dart';
import 'package:learning_pwa/models/curriculum_node.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/screens/companion/goal_gaps_screen.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/services/analytics/product_telemetry.dart';

/// Records what would be sent. The real class decides consent; this test is
/// about what the gaps screen asks it to record.
class RecordingTelemetry implements ProductTelemetry {
  final events = <(ProductEventKind, Map<String, String>)>[];

  @override
  Future<void> track(ProductEventKind kind, [Map<String, String> dimensions = const {}]) async {
    events.add((kind, dimensions));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const objectiveOne = '5e200000-0000-4000-8000-000000000a21';
const objectiveTwo = '5e200000-0000-4000-8000-000000000a22';

CoverageRow row(String id, String code) => CoverageRow(
  objectiveId: id,
  code: code,
  title: code,
  cells: const {CoverageRole.teach: CoverageState.reviewed, CoverageRole.check: CoverageState.gap},
);

final coverage = GoalCoverage.build(
  outline: const ResourceOutline([
    ResourceOutlineGroup(
      title: 'Algebra',
      items: [
        ResourceOutlineItem(key: '1.1', code: '1.1', label: '1.1 Exponents'),
        ResourceOutlineItem(key: '1.2', code: '1.2', label: '1.2 Radicals'),
      ],
    ),
  ]),
  resources: const [],
  coverageRows: [row(objectiveOne, '1.1'), row(objectiveTwo, '1.2')],
);

CurriculumNodeLesson lesson(String node, String id) => CurriculumNodeLesson(curriculumNodeId: node, lessonId: id);

Future<RecordingTelemetry> pump(WidgetTester tester) async {
  final telemetry = RecordingTelemetry();
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const GoalGapsScreen(goal: (targetId: 't1', targetVersionId: 'v1', targetSlug: 's1')),
      ),
      GoRoute(path: '/lesson/:id', builder: (_, s) => Scaffold(body: Text('lesson ${s.pathParameters['id']}'))),
      GoRoute(
        path: '/target/:id/outline',
        builder: (_, s) => Scaffold(body: Text('outline ${s.pathParameters['id']}')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        goalCoverageProvider.overrideWith((ref, goal) async => coverage),
        // 1.1 has one lesson; 1.2 has two, so the learner must choose.
        nodeLessonsProvider.overrideWith(
          (ref, id) async => id == objectiveOne
              ? [lesson(id, 'lesson-a')]
              : [lesson(id, 'lesson-b'), lesson(id, 'lesson-c')],
        ),
        productTelemetryProvider.overrideWithValue(telemetry),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return telemetry;
}

void main() {
  testWidgets('a gap with one LearningApp lesson opens that lesson', (tester) async {
    final telemetry = await pump(tester);
    await tester.tap(find.byKey(const Key('gap_open_1.1')));
    await tester.pumpAndSettle();
    expect(find.text('lesson lesson-a'), findsOneWidget);
    expect(telemetry.events, hasLength(1));
  });

  testWidgets('a gap with several lessons opens the goal outline to choose from', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('gap_open_1.2')));
    await tester.pumpAndSettle();
    expect(find.text('outline t1'), findsOneWidget);
  });

  testWidgets('opening a gap asks to record the objective id and nothing about outside study', (tester) async {
    final telemetry = await pump(tester);
    await tester.tap(find.byKey(const Key('gap_open_1.1')));
    await tester.pumpAndSettle();
    final (kind, dimensions) = telemetry.events.single;
    expect(kind, ProductEventKind.resourceOpened);
    expect(dimensions, {
      'resource_id': objectiveOne,
      'resource_type': 'objective',
      'source_tier': 'companion_gap',
    });
    // The event dictionary accepts exactly these values.
    ProductEvent(
      eventId: objectiveOne,
      sessionId: objectiveOne,
      kind: kind,
      occurredAt: DateTime.utc(2026),
      dimensions: dimensions,
    );
  });
}
