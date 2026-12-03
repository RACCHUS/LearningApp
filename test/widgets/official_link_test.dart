import 'dart:async';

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

  final shown = <String>[];

  @override
  Future<void> officialLinkShown({
    required String catalogId,
    required String kind,
  }) async {
    shown.add('$kind $catalogId');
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
      // An opened link was always shown, however quickly it was opened.
      expect(telemetry.shown, ['regulator state:license-1']);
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

  group('OfficialLinkShown', () {
    Widget link(String id) => OfficialLinkShown(
          key: ValueKey(id),
          kind: OfficialLinkKind.issuer,
          catalogId: id,
          child: SizedBox(height: 100, child: Text(id)),
        );
    Widget app(Widget home) => ProviderScope(
          overrides: [productTelemetryProvider.overrideWithValue(telemetry)],
          child: MaterialApp(home: Scaffold(body: home)),
        );
    const second = Duration(seconds: 1);

    testWidgets('records a link after a second on the screen, once',
        (tester) async {
      await tester.pumpWidget(app(link('a')));
      await tester.pump(second);
      expect(telemetry.shown, isEmpty);
      await tester.pump(second);
      expect(telemetry.shown, ['issuer a']);
      await tester.pump(second * 5);
      expect(telemetry.shown, ['issuer a']);
    });

    testWidgets('a link below the fold counts once it is scrolled to',
        (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(app(Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: 240,
          // Builds everything at once, as the catalog list does.
          child: SingleChildScrollView(
            controller: scroll,
            child: Column(children: [for (var i = 0; i < 6; i++) link('$i')]),
          ),
        ),
      )));
      await tester.pump(second);
      await tester.pump(second);
      // Less than half of the third link is inside the box.
      expect(telemetry.shown, ['issuer 0', 'issuer 1']);
      scroll.jumpTo(300);
      await tester.pump();
      await tester.pump(second);
      await tester.pump(second);
      expect(telemetry.shown.skip(2), ['issuer 3', 'issuer 4']);
    });

    testWidgets('a link scrolled past is not counted', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(app(ListView(
        controller: scroll,
        children: [link('a'), const SizedBox(height: 3000)],
      )));
      await tester.pump(second);
      scroll.jumpTo(90);
      await tester.pump();
      await tester.pump(second * 3);
      expect(telemetry.shown, isEmpty);
    });

    testWidgets('a hidden tab or a page underneath is not shown',
        (tester) async {
      Widget page(bool onstage) => app(Offstage(
            offstage: !onstage,
            child: TickerMode(enabled: onstage, child: link('a')),
          ));
      await tester.pumpWidget(page(false));
      await tester.pump(second * 3);
      expect(telemetry.shown, isEmpty);
      await tester.pumpWidget(page(true));
      unawaited(showDialog<void>(
        context: tester.element(find.text('a')),
        builder: (_) => const Text('on top'),
      ));
      await tester.pumpAndSettle();
      await tester.pump(second * 3);
      expect(telemetry.shown, isEmpty);
      Navigator.of(tester.element(find.text('on top'))).pop();
      await tester.pumpAndSettle();
      await tester.pump(second);
      await tester.pump(second);
      expect(telemetry.shown, ['issuer a']);
    });

    testWidgets('nothing is counted while the app is in the background',
        (tester) async {
      final binding = tester.binding;
      addTearDown(() =>
          binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      await tester.pumpWidget(app(link('a')));
      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(second * 3);
      expect(telemetry.shown, isEmpty);
    });

    testWidgets('works without a ProviderScope', (tester) async {
      await tester.pumpWidget(MaterialApp(home: link('a')));
      await tester.pump(second);
      await tester.pump(second);
      expect(find.text('a'), findsOneWidget);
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
