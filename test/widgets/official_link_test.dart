import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/course_models.dart';
import 'package:learning_pwa/models/knowledge_concept.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/providers/scope_resolver_provider.dart';
import 'package:learning_pwa/screens/home/home_courses_list.dart';
import 'package:learning_pwa/screens/library/library_screen.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/services/analytics/product_telemetry.dart';
import 'package:learning_pwa/services/learning_target_service.dart';
import 'package:learning_pwa/widgets/analytics/official_link.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/offline_supabase_client.dart';

/// Records what the app asks to send. The real class decides consent.
class _RecordingTelemetry implements ProductTelemetry {
  final events = <(ProductEventKind, Map<String, String>)>[];

  @override
  Future<void> track(ProductEventKind kind,
      [Map<String, String> dimensions = const {}]) async {
    events.add((kind, dimensions));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthNotifier extends StateNotifier<AuthState>
    implements AuthNotifier {
  _FakeAuthNotifier() : super(GuestMode());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _RecordingTelemetry telemetry;
  setUp(() {
    telemetry = _RecordingTelemetry();
    SharedPreferences.setMockInitialValues({});
  });

  group('openOfficialLink', () {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final copied = <String>[];

    Future<void> tapLink(WidgetTester tester, {required bool opens}) async {
      copied.clear();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => opens);
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      await tester.pumpWidget(ProviderScope(
        overrides: [productTelemetryProvider.overrideWithValue(telemetry)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openOfficialLink(
                  context,
                  Uri.parse('https://example.org/board?licence=1'),
                  kind: OfficialLinkKind.regulator,
                  catalogId: 'state:license-1',
                  copiedMessage: 'Copied instead',
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('records the catalog entry, never the address', (tester) async {
      await tapLink(tester, opens: true);
      expect(telemetry.events, hasLength(1));
      final (kind, dimensions) = telemetry.events.single;
      expect(kind, ProductEventKind.externalResourceClicked);
      expect(dimensions, {
        'resource_id': 'state:license-1',
        'provider_category': 'regulator',
      });
      expect(copied, isEmpty);
    });

    testWidgets('a link that cannot open is copied and not recorded',
        (tester) async {
      await tapLink(tester, opens: false);
      expect(telemetry.events, isEmpty);
      expect(copied, ['https://example.org/board?licence=1']);
      expect(find.text('Copied instead'), findsOneWidget);
    });
  });

  group('Library search', () {
    Future<void> search(WidgetTester tester, {required bool offline}) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          productTelemetryProvider.overrideWithValue(telemetry),
          authProvider.overrideWith((ref) => _FakeAuthNotifier()),
          remoteCatalogLessonsProvider.overrideWith((ref) async => const []),
          offlineCatalogLessonsProvider.overrideWith((ref) async => const []),
          learningContextsProvider.overrideWith((ref) =>
              LearningContextsNotifier.stub(const LearningContextsState())),
          activeResolvedScopeProvider.overrideWith((ref) async => null),
          learningTargetServiceProvider.overrideWith((ref) =>
              LearningTargetService(
                supabase: OfflineSupabaseClient(),
                onListFailed:
                    ref.watch(featureFailureReporterProvider).libraryReadFailed,
              )),
          searchCoursesProvider('zzz my illness')
              .overrideWith((ref) async => const <Course>[]),
          if (!offline) ...[
            targetsListProvider(
                    (type: null, types: null, search: 'zzz my illness'))
                .overrideWith((ref) async => const <LearningTarget>[]),
            searchConceptsProvider('zzz my illness')
                .overrideWith((ref) async => const <KnowledgeConcept>[]),
          ],
        ],
        child: const MaterialApp(
            home: LibraryScreen(initialQuery: 'zzz my illness')),
      ));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
    }

    Iterable<Map<String, String>> of(ProductEventKind kind) =>
        telemetry.events.where((e) => e.$1 == kind).map((e) => e.$2);

    testWidgets('that found nothing is recorded without its words',
        (tester) async {
      await search(tester, offline: false);
      expect(of(ProductEventKind.resourceSearchSubmitted), [
        {'source_type': 'library', 'result_band': 'none'},
      ]);
      expect(telemetry.events.toString(), isNot(contains('illness')));
    });

    testWidgets('that failed is a failure, not "found nothing"',
        (tester) async {
      await search(tester, offline: true);
      expect(of(ProductEventKind.resourceSearchSubmitted), isEmpty);
      expect(of(ProductEventKind.featureErrorObserved).map((d) => d['feature']),
          contains('library_search'));
      expect(telemetry.events.toString(), isNot(contains('illness')));
    });
  });
}
