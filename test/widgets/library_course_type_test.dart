import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/scope_resolver_provider.dart';
import 'package:learning_pwa/screens/library/library_screen.dart';
import 'package:learning_pwa/screens/targets/target_detail_screen.dart';
import 'package:learning_pwa/services/learning_target_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A plain course is shown as "Course" in the Library and on its own page,
/// and a real certification still says "Certification" (found 2026-12-03:
/// Microsoft Word and Excel Fundamentals were labelled "Certification").

LearningTarget _target(String id, String title, TargetType type) => LearningTarget(
      id: id,
      title: title,
      slug: id,
      targetType: type,
      reviewStatus: TargetReviewStatus.approved,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

final _word =
    _target('word', 'Microsoft Word Fundamentals', TargetType.course);
final _securityPlus =
    _target('secplus', 'CompTIA Security+ (SY0-701)', TargetType.certification);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _library() => ProviderScope(
      overrides: [
        targetIdsWithContentProvider.overrideWith((ref) => Future.value(null)),
        authProvider.overrideWith((ref) => _GuestAuthNotifier()),
        learningContextsProvider.overrideWith(
          (ref) => LearningContextsNotifier.stub(const LearningContextsState()),
        ),
        activeResolvedScopeProvider.overrideWith((ref) => Future.value(null)),
        catalogClustersProvider.overrideWith((ref) => Future.value(const [])),
        assetLessonsProvider.overrideWith((ref) => Future.value(const [])),
        remoteCatalogLessonsProvider.overrideWith((ref) => Future.value(const [])),
        offlineCatalogLessonsProvider.overrideWith((ref) => Future.value(const [])),
        learningTargetServiceProvider.overrideWithValue(_NoTargetsService()),
        targetsListProvider((type: null, types: null, search: null))
            .overrideWith((ref) => Future.value([_word, _securityPlus])),
        targetsListProvider((type: TargetType.course, types: null, search: null))
            .overrideWith((ref) => Future.value([_word])),
        targetsListProvider(
                (type: TargetType.certification, types: null, search: null))
            .overrideWith((ref) => Future.value([_securityPlus])),
      ],
      child: const MaterialApp(home: LibraryScreen()),
    );

String _subtitleOf(WidgetTester tester, String id) {
  final tile = tester.widget<ListTile>(
    find.byKey(Key('library-target-$id'), skipOffstage: false),
  );
  return (tile.subtitle! as Text).data!;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpLibrary(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_library());
    await _settle(tester);
  }

  testWidgets('a course is listed as Course and a certification as Certification',
      (tester) async {
    await pumpLibrary(tester);

    expect(_subtitleOf(tester, 'word'), 'Course · Catalog');
    expect(_subtitleOf(tester, 'secplus'), 'Certification · Catalog');
    final wordTile = tester.widget<ListTile>(
      find.byKey(const Key('library-target-word'), skipOffstage: false),
    );
    expect((wordTile.leading! as Text).data, '📚');
  });

  testWidgets('Courses & Lessons lists courses and Certifications does not',
      (tester) async {
    await pumpLibrary(tester);

    await tester.ensureVisible(find.byKey(const Key('library-filter-courses')));
    await tester.tap(find.byKey(const Key('library-filter-courses')));
    await _settle(tester);
    expect(find.byKey(const Key('library-target-word'), skipOffstage: false),
        findsOneWidget);
    expect(find.byKey(const Key('library-target-secplus'), skipOffstage: false),
        findsNothing);

    await tester.ensureVisible(find.byKey(const Key('library-filter-certs')));
    await tester.tap(find.byKey(const Key('library-filter-certs')));
    await _settle(tester);
    expect(find.byKey(const Key('library-target-secplus'), skipOffstage: false),
        findsOneWidget);
    expect(find.byKey(const Key('library-target-word'), skipOffstage: false),
        findsNothing);
  });

  testWidgets('the course page badge says Course', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          targetIdsWithContentProvider.overrideWith((ref) => Future.value(null)),
          authProvider.overrideWith((ref) => _GuestAuthNotifier()),
          targetDetailProvider('word').overrideWith((ref) => Future.value(_word)),
          targetVersionProvider('word').overrideWith((ref) => Future.value(null)),
        ],
        child: const MaterialApp(home: TargetDetailScreen(targetId: 'word')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Microsoft Word Fundamentals'), findsOneWidget);
    expect(find.text('Course'), findsOneWidget);
    expect(find.text('Certification'), findsNothing);
  });
}

class _GuestAuthNotifier extends StateNotifier<AuthState> implements AuthNotifier {
  _GuestAuthNotifier() : super(GuestMode());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoTargetsService extends Fake implements LearningTargetService {
  @override
  Future<List<LearningTarget>> getTargets({
    TargetType? type,
    List<TargetType>? types,
    String? fieldId,
    String? search,
    int limit = 50,
  }) async =>
      const [];
}
