import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/providers/goal_finder/topic_directory_provider.dart';
import 'package:learning_pwa/screens/governance/goal_requests_review_screen.dart';
import 'package:learning_pwa/services/goal_finder/goal_request_service.dart';

class _FakeService extends GoalRequestService {
  _FakeService(this.items);

  final List<GoalNeedReview> items;

  @override
  Future<List<GoalNeedReview>> review() async => items;
}

GoalNeedReview _need(String kind, String key, int count) =>
    GoalNeedReview.fromJson({
      'id': '$kind-$key',
      'need_kind': kind,
      'need_key': key,
      'label': key,
      'last_path': 'topic page → $key',
      'status': 'open',
      'request_count': count,
      'accounts': count,
      'visitor_requests': 0,
      'last_30_days': count,
      'first_asked_at': '2026-12-10T10:00:00Z',
      'last_asked_at': '2026-12-11T10:00:00Z',
    });

/// The owner's review list shows the topic directory's gaps (FIO-10), with
/// how often each was asked for by name.
void main() {
  testWidgets('topics with nothing to learn from yet, most asked first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const GoalRequestsReviewScreen(),
        ),
        GoRoute(
          path: '/figure-it-out/topic/:id',
          builder: (context, state) =>
              Scaffold(body: Text('Opened ${state.uri}')),
        ),
      ],
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goalRequestServiceProvider.overrideWithValue(
            _FakeService([
              _need('search', 'toefl ibt', 2),
              _need('job', '29-1141', 5),
            ]),
          ),
          topicDirectoryLoaderProvider.overrideWithValue(
            (path) async => File(path).readAsStringSync(),
          ),
        ],
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('goal-review-gaps')), findsOneWidget);
    final gaps = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('goal-review-gap-'),
    );
    final ids = [
      for (final w in tester.widgetList(gaps))
        (w.key! as ValueKey<String>).value.substring('goal-review-gap-'.length),
    ];
    expect(ids.first, 'toefl');
    expect(ids, containsAll(['hunter-education', 'hiset']));
    expect(find.text('Exam · 2 requests'), findsOneWidget);
    expect(find.text('Safety training · 0 requests'), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal-review-gap-toefl')));
    await tester.pumpAndSettle();
    expect(r.state.uri.toString(), '/figure-it-out/topic/toefl');
  });
}
