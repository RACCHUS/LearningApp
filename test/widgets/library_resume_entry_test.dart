import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/scope_resolver_provider.dart';
import 'package:learning_pwa/screens/library/library_screen.dart';
import 'package:learning_pwa/services/learning_target_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/resume_fakes.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _NoTargetsService implements LearningTargetService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app({required bool enabled}) => ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => FakeAuth(GuestMode())),
      resumeBuilderEnabledProvider.overrideWithValue(enabled),
      learningContextsProvider.overrideWith(
        (ref) => LearningContextsNotifier.stub(const LearningContextsState()),
      ),
      activeResolvedScopeProvider.overrideWith((ref) => Future.value(null)),
      catalogClustersProvider.overrideWith((ref) => Future.value(const [])),
      assetLessonsProvider.overrideWith((ref) => Future.value(const [])),
      remoteCatalogLessonsProvider.overrideWith(
        (ref) => Future.value(const []),
      ),
      offlineCatalogLessonsProvider.overrideWith(
        (ref) => Future.value(const []),
      ),
      learningTargetServiceProvider.overrideWithValue(_NoTargetsService()),
      targetsListProvider((
        type: null,
        types: null,
        search: null,
      )).overrideWith((ref) => Future.value(const <LearningTarget>[])),
    ],
    child: const MaterialApp(home: LibraryScreen()),
  );

  testWidgets('Résumé row in Your learning while the switch is on', (
    tester,
  ) async {
    await tester.pumpWidget(app(enabled: true));
    await settle(tester);
    expect(find.byKey(const Key('library-resume')), findsOneWidget);
    expect(find.text(ResumeTexts.libraryTitle), findsOneWidget);
  });

  testWidgets('no row while off (or on a child\'s profile)', (tester) async {
    await tester.pumpWidget(app(enabled: false));
    await settle(tester);
    expect(find.byKey(const Key('library-resume')), findsNothing);
  });
}
