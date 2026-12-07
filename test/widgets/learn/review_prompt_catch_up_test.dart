import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/services/return_catch_up_policy.dart';
import 'package:learning_pwa/widgets/learn/review_prompt.dart';

/// §5.2.2: after a break the secondary review prompt offers only the short
/// batch, with a welcome back, and never shows the whole pile.
void main() {
  String? opened;

  Widget host(Widget prompt) {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(body: prompt)),
      GoRoute(
        path: '/review',
        builder: (_, state) {
          opened = state.uri.toString();
          return const Scaffold(body: Text('REVIEW'));
        },
      ),
    ]);
    return ProviderScope(
      overrides: [
        learningContextsProvider.overrideWith(
          (ref) => _Stub(const LearningContextsState(activeId: 'ctx-1')),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  setUp(() => opened = null);

  testWidgets('without a catch-up the prompt is unchanged', (tester) async {
    await tester.pumpWidget(host(const ReviewPrompt(dueCount: 48, contextId: 'ctx-1')));
    expect(find.text('48 concepts ready for review · ~34 min'), findsOneWidget);
    await tester.tap(find.byKey(const Key('review-action')));
    await tester.pumpAndSettle();
    expect(opened, '/review?contextId=ctx-1');
  });

  testWidgets('after a break it offers the short batch only', (tester) async {
    final plan = ReturnCatchUpPolicy.plan([for (var i = 0; i < 48; i++) 'c$i'])!;
    await tester.pumpWidget(host(ReviewPrompt(dueCount: 48, contextId: 'ctx-1', catchUp: plan)));
    expect(
      find.text('Welcome back. A short catch-up: 10 concepts · ~7 min'),
      findsOneWidget,
    );
    expect(find.textContaining('48'), findsNothing);
    await tester.tap(find.byKey(const Key('review-action')));
    await tester.pumpAndSettle();
    expect(
      opened,
      '/review?contextId=ctx-1&concepts=${plan.conceptIds.join(',')}',
    );
  });
}

class _Stub extends LearningContextsNotifier {
  _Stub(super.initial) : super.stub();
}
