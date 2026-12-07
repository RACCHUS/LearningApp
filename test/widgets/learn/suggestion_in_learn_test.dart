import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/services/next_action_engine.dart';
import 'package:learning_pwa/widgets/learn/continue_card.dart';
import 'package:learning_pwa/widgets/learn/suggestion_line.dart';

/// Manager mode suggestions in Learn (`people.assignments_in_learn`).
void main() {
  final item = AssignedItem(
    id: 's1',
    kind: 'course',
    itemId: 'course-2',
    title: 'Fractions',
    fromName: 'Mum',
    note: 'For your test',
    dueOn: DateTime(2026, 12, 11),
  );

  Future<List<String>> pump(WidgetTester tester, Widget child) async {
    final opened = <String>[];
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(body: child)),
      GoRoute(
        path: '/course/:id/outline',
        builder: (_, s) {
          opened.add(s.uri.path);
          return const Scaffold(body: Text('outline'));
        },
      ),
      GoRoute(path: '/library', builder: (_, __) => const Text('library')),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        learningContextsProvider.overrideWith(
            (_) => LearningContextsNotifier.stub(const LearningContextsState())),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    return opened;
  }

  testWidgets('the quiet line names who suggests what, and opens it', (tester) async {
    final opened = await pump(tester, SuggestionLine(item: item));
    expect(find.text('Mum suggests: Fractions'), findsOneWidget);
    expect(find.text('For Fri, Dec 11 · For your test'), findsOneWidget);
    await tester.tap(find.byKey(const Key('learn-suggestion-open')));
    await tester.pumpAndSettle();
    expect(opened, ['/course/course-2/outline']);
  });

  testWidgets("a parent's leading suggestion is the primary action", (tester) async {
    final opened = await pump(tester, ContinueCard(action: AssignedActivity(item: item)));
    expect(find.text('Suggested'), findsOneWidget);
    expect(find.text('Fractions'), findsOneWidget);
    expect(find.text('From Mum.'), findsOneWidget);
    expect(find.text('Choose something else'), findsOneWidget);
    await tester.tap(find.byKey(const Key('learn-primary-action')));
    await tester.pumpAndSettle();
    expect(opened, ['/course/course-2/outline']);
  });
}
