import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/providers/lesson_contribution_provider.dart';
import 'package:learning_pwa/screens/governance/resource_nominations_screen.dart';
import 'package:learning_pwa/services/companion/resource_nominations.dart';
import 'package:learning_pwa/widgets/companion/suggest_for_catalog.dart';

class FakeNominationApi implements ResourceNominationApi {
  FakeNominationApi({this.refuse, List<ResourceNomination>? queue}) : pendingQueue = queue ?? [];
  final String? refuse;
  final List<ResourceNomination> pendingQueue;
  final own = <ResourceNomination>[];
  final nominated = <String>[];
  final reviews = <(String, bool, String?)>[];
  bool queueFails = false;

  @override
  Future<List<ResourceNomination>> mine(String targetId) async => [...own];

  @override
  Future<void> nominate(String resourceId) async {
    if (refuse != null) throw NominationRefused(refuse!);
    nominated.add(resourceId);
    own.add(
      const ResourceNomination(
        id: 'n1',
        targetId: 't1',
        title: 'Algebra videos',
        kind: LearnerResourceKind.videoSeries,
        url: 'https://example.org/algebra',
        status: NominationStatus.pending,
      ),
    );
  }

  @override
  Future<void> withdraw(String nominationId) async => own.removeWhere((n) => n.id == nominationId);

  /// How many times the moderator queue was requested (a guest must cause none).
  int queueRequests = 0;

  @override
  Future<List<ResourceNomination>> queue(NominationStatus status) async {
    queueRequests++;
    if (queueFails) throw StateError('forbidden');
    return [...pendingQueue];
  }

  @override
  Future<void> review(String nominationId, {required bool accept, String? note}) async {
    reviews.add((nominationId, accept, note));
    pendingQueue.removeWhere((n) => n.id == nominationId);
  }
}

const resource = LearnerResource(
  id: 'r1',
  targetId: 't1',
  title: 'Algebra videos',
  kind: LearnerResourceKind.videoSeries,
  url: 'https://example.org/algebra',
  objectives: {'SECRET-OBJECTIVE': null},
);

Future<void> pumpLearner(
  WidgetTester tester,
  FakeNominationApi api, {
  bool enabled = true,
  LearnerResource of = resource,
}) async {
  tester.view.physicalSize = const Size(700, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        resourceNominationsEnabledProvider.overrideWithValue(enabled),
        resourceNominationApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        home: Scaffold(body: SuggestForCatalog(resource: of)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> pumpModerator(
  WidgetTester tester,
  FakeNominationApi api, {
  bool moderator = true,
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        resourceNominationApiProvider.overrideWithValue(api),
        contributionRolesProvider.overrideWith(
          (ref) async => ContributionRoles(moderator: moderator, admin: false),
        ),
      ],
      child: const MaterialApp(home: ResourceNominationsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('the learner', () {
    testWidgets('is offered nothing while switched off, without a link, or for a catalog resource', (tester) async {
      await pumpLearner(tester, FakeNominationApi(), enabled: false);
      expect(find.byKey(const Key('suggest_catalog')), findsNothing);
      await pumpLearner(
        tester,
        FakeNominationApi(),
        of: const LearnerResource(id: 'r2', targetId: 't1', title: 'A book', kind: LearnerResourceKind.book),
      );
      expect(find.byKey(const Key('suggest_catalog')), findsNothing);
      await pumpLearner(
        tester,
        FakeNominationApi(),
        of: const LearnerResource(
          id: 'r3',
          targetId: 't1',
          title: 'From the catalog',
          kind: LearnerResourceKind.book,
          url: 'https://example.org/b',
          catalogId: 'some-catalog-entry',
        ),
      );
      expect(find.byKey(const Key('suggest_catalog')), findsNothing);
    });

    testWidgets('sees exactly what will be sent, and nothing goes until they confirm', (tester) async {
      final api = FakeNominationApi();
      await pumpLearner(tester, api);
      await tester.tap(find.byKey(const Key('suggest_catalog')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Algebra videos\nhttps://example.org/algebra'), findsOneWidget);
      expect(
        find.textContaining('What you ticked, your outline and what you marked studied are not sent.'),
        findsOneWidget,
      );
      expect(find.textContaining('SECRET-OBJECTIVE'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(api.nominated, isEmpty);

      await tester.tap(find.byKey(const Key('suggest_catalog')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('suggest_catalog_confirm')));
      await tester.pumpAndSettle();
      expect(api.nominated, ['r1']);
      expect(
        tester.widget<Text>(find.byKey(const Key('suggest_catalog_status'))).data,
        'Suggested to the maintainers. Waiting for a decision.',
      );
    });

    testWidgets('can withdraw a suggestion', (tester) async {
      final api = FakeNominationApi();
      await api.nominate('r1');
      await pumpLearner(tester, api);
      await tester.tap(find.byKey(const Key('suggest_catalog_withdraw')));
      await tester.pumpAndSettle();
      expect(api.own, isEmpty);
      expect(find.byKey(const Key('suggest_catalog')), findsOneWidget);
    });

    testWidgets('is told plainly what an accepted or declined suggestion means', (tester) async {
      final api = FakeNominationApi()
        ..own.add(
          const ResourceNomination(
            id: 'n1',
            targetId: 't1',
            title: 'Algebra videos',
            kind: LearnerResourceKind.videoSeries,
            url: 'https://example.org/algebra',
            status: NominationStatus.accepted,
          ),
        );
      await pumpLearner(tester, api);
      expect(
        find.text('Your suggestion was accepted. Others see it once a reviewed entry is written.'),
        findsOneWidget,
      );
      api.own
        ..clear()
        ..add(
          const ResourceNomination(
            id: 'n1',
            targetId: 't1',
            title: 'Algebra videos',
            kind: LearnerResourceKind.videoSeries,
            url: 'https://example.org/algebra',
            status: NominationStatus.declined,
            reviewNote: 'Already in the catalog.',
          ),
        );
      await pumpLearner(tester, FakeNominationApi()..own.addAll(api.own));
      expect(find.text('Your suggestion was not taken up: Already in the catalog.'), findsOneWidget);
    });

    testWidgets('is told why the server refused', (tester) async {
      await pumpLearner(tester, FakeNominationApi(refuse: 'nomination_limit'));
      await tester.tap(find.byKey(const Key('suggest_catalog')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('suggest_catalog_confirm')));
      await tester.pumpAndSettle();
      expect(find.textContaining('You have five suggestions waiting'), findsOneWidget);
      expect(find.byKey(const Key('suggest_catalog_status')), findsNothing);
    });
  });

  group('the moderator', () {
    ResourceNomination waiting(String id, {int same = 1}) => ResourceNomination(
      id: id,
      targetId: 't1',
      targetTitle: 'CLEP College Algebra',
      title: 'Algebra videos $id',
      kind: LearnerResourceKind.videoSeries,
      url: 'https://example.org/$id',
      status: NominationStatus.pending,
      sameLinkCount: same,
    );

    testWidgets('sees each suggestion with its goal, and how many learners sent it', (tester) async {
      await pumpModerator(tester, FakeNominationApi(queue: [waiting('a', same: 3), waiting('b')]));
      expect(find.text('Algebra videos a'), findsOneWidget);
      expect(find.textContaining('For: CLEP College Algebra · Video series · sent by 3 learners'), findsOneWidget);
      expect(find.text('https://example.org/a'), findsOneWidget);
      expect(find.textContaining('Accepting publishes nothing'), findsOneWidget);
      expect(find.textContaining('Who sent a suggestion is not shown.'), findsOneWidget);
    });

    testWidgets('accepts with a note, and the suggestion leaves the queue', (tester) async {
      final api = FakeNominationApi(queue: [waiting('a')]);
      await pumpModerator(tester, api);
      await tester.tap(find.byKey(const Key('nomination_accept_a')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Accepting publishes nothing. It records that a catalog entry'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('nomination_note')), '  Worth a record.  ');
      await tester.tap(find.byKey(const Key('nomination_decide')));
      await tester.pumpAndSettle();
      expect(api.reviews, [('a', true, 'Worth a record.')]);
      expect(find.text('No suggestions are waiting.'), findsOneWidget);
    });

    testWidgets('declines without a note', (tester) async {
      final api = FakeNominationApi(queue: [waiting('a')]);
      await pumpModerator(tester, api);
      await tester.tap(find.byKey(const Key('nomination_decline_a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nomination_decide')));
      await tester.pumpAndSettle();
      expect(api.reviews, [('a', false, null)]);
    });

    testWidgets('a guest sees a denial and the queue is never requested', (tester) async {
      final api = FakeNominationApi(queue: [waiting('a')]);
      await pumpModerator(tester, api, moderator: false);
      expect(find.byKey(const Key('nominations_denied')), findsOneWidget);
      expect(find.text('Only moderators can review suggestions.'), findsOneWidget);
      expect(api.queueRequests, 0);
    });

    testWidgets('a moderator gets the queue, requested once', (tester) async {
      final api = FakeNominationApi(queue: [waiting('a')]);
      await pumpModerator(tester, api);
      expect(api.queueRequests, 1);
      expect(find.byKey(const Key('nomination_accept_a')), findsOneWidget);
    });

    testWidgets('a refusal from the server says who may read the queue', (tester) async {
      await pumpModerator(tester, FakeNominationApi()..queueFails = true);
      expect(find.text('Could not load the queue. Moderators only.'), findsOneWidget);
    });

    testWidgets('the queue meets tap-target, label and contrast guidelines at phone width', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpModerator(tester, FakeNominationApi(queue: [waiting('a', same: 2)]));
      tester.view.physicalSize = const Size(360, 1600);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });
}
