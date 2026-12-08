import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/feature_control_center_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

class _FakeFeatureService extends SiteFeatureService {
  bool allowed = true;
  int writes = 0;
  bool lastEnabled = true;
  List<AdminFeatureChange> history = const [
    AdminFeatureChange(
      key: 'tel.fast',
      reason: 'Previous controlled emergency drill',
      priorEnabled: true,
      nextEnabled: false,
      priorMaturity: 'experimental',
      nextMaturity: 'experimental',
      newRevision: 1,
      actorId: 'synthetic-admin',
    ),
  ];
  List<AdminSiteFeature> rows = const [
    AdminSiteFeature(
      key: 'tel.fast',
      label: 'Fast learning approach',
      category: 'Learning',
      kind: 'release',
      description: 'Fast available, verification pending',
      enabled: true,
      releaseReady: true,
      maturity: 'experimental',
      revision: 0,
    ),
    AdminSiteFeature(
      key: 'ai.byok',
      label: 'Bring Your Own Key AI',
      category: 'AI',
      kind: 'release',
      description: 'BYOK remains unavailable',
      enabled: false,
      releaseReady: false,
      maturity: 'experimental',
      revision: 0,
    ),
  ];

  List<Map<String, String>> reviews = [];
  bool reviewFails = false;

  @override
  Future<void> recordChildProfilesLegalReview({
    required String reviewer,
    required String summary,
    required String reference,
  }) async {
    if (reviewFails) throw StateError('administrator_required');
    reviews.add({'reviewer': reviewer, 'summary': summary, 'reference': reference});
  }

  @override
  Future<bool> isAdmin() async => allowed;

  @override
  Future<List<AdminSiteFeature>> listAdminFeatures() async => rows;

  @override
  Future<List<AdminFeatureChange>> listRecentChanges({int limit = 20}) async =>
      history;

  @override
  Future<void> updateFeature({
    required AdminSiteFeature current,
    required bool enabled,
    required String maturity,
    required String reason,
  }) async {
    writes++;
    lastEnabled = enabled;
    expect(current.key, 'tel.fast');
    expect(reason.length >= 8, isTrue);
  }
}

void main() {
  testWidgets('Non-admin cannot view feature controls', (tester) async {
    final fake = _FakeFeatureService()..allowed = false;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: FeatureControlCenterScreen(service: fake),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Administrator access required.'), findsOneWidget);
    expect(find.text('Fast learning approach'), findsNothing);
  });

  testWidgets('Unready BYOK is locked and Fast can be turned off with an audit reason',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final fake = _FakeFeatureService();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: FeatureControlCenterScreen(service: fake),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Fast learning approach'), findsOneWidget);
    expect(find.text('Bring Your Own Key AI'), findsOneWidget);
    expect(find.byKey(const Key('feature-audit-history')), findsOneWidget);

    final switches = tester.widgetList<SwitchListTile>(
      find.byType(SwitchListTile),
    ).toList();
    expect(switches.length, 2);
    expect(switches[0].value, true);
    expect(switches[0].onChanged, isNotNull);
    expect(switches[1].value, false);
    expect(switches[1].onChanged, isNull);

    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Confirm change'), findsOneWidget);
    expect(find.byKey(const Key('feature-verified-evidence')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('feature-change-reason')),
      'Emergency shutdown after smoke test',
    );
    await tester.pump();
    await tester.tap(find.text('Confirm change'));
    await tester.pumpAndSettle();
    expect(fake.writes, 1);
    expect(fake.lastEnabled, isFalse);
    await tester.tap(find.text('Recent changes (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Previous controlled emergency drill'),
        findsWidgets);
  });

  testWidgets('Marking a feature verified says what the reason must record',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final fake = _FakeFeatureService();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(home: FeatureControlCenterScreen(service: fake)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verified').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('feature-verified-evidence')), findsOneWidget);
    expect(fake.writes, 0);
  });

  group("Children's profiles legal review", () {
    const latched = AdminSiteFeature(
      key: 'people.child_profiles',
      label: "Children's profiles",
      category: 'People',
      kind: 'release',
      description: 'Parent-created profiles for children under 13',
      enabled: false,
      releaseReady: false,
      maturity: 'experimental',
      revision: 0,
    );

    Future<_FakeFeatureService> open(WidgetTester tester,
        {bool ready = false}) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final fake = _FakeFeatureService()
        ..rows = [
          ready
              ? const AdminSiteFeature(
                  key: 'people.child_profiles',
                  label: "Children's profiles",
                  category: 'People',
                  kind: 'release',
                  description: 'Parent-created profiles for children under 13',
                  enabled: false,
                  releaseReady: true,
                  maturity: 'experimental',
                  revision: 1,
                )
              : latched,
        ];
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(home: FeatureControlCenterScreen(service: fake)),
      ));
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('the latched switch is locked and offers the review form',
        (tester) async {
      await open(tester);
      final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(tile.onChanged, isNull);
      expect(find.text('Stays off until a legal review is recorded.'),
          findsOneWidget);
      expect(find.byKey(const Key('feature-record-legal-review')),
          findsOneWidget);
    });

    testWidgets('recording needs every field, then sends them once',
        (tester) async {
      final fake = await open(tester);
      await tester.tap(find.byKey(const Key('feature-record-legal-review')));
      await tester.pumpAndSettle();
      FilledButton confirm() => tester
          .widget<FilledButton>(find.byKey(const Key('legal-review-confirm')));
      expect(confirm().onPressed, isNull);

      await tester.enterText(
          find.byKey(const Key('legal-review-reviewer')), 'Law school clinic');
      await tester.enterText(
          find.byKey(const Key('legal-review-summary')), 'Too short');
      await tester.enterText(
          find.byKey(const Key('legal-review-reference')), 'Letter 2027-01-10');
      await tester.pump();
      expect(confirm().onPressed, isNull, reason: 'summary under 20 characters');

      await tester.enterText(find.byKey(const Key('legal-review-summary')),
          'Answers to questions 1-12 are in the letter; no changes needed.');
      await tester.pump();
      expect(confirm().onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('legal-review-confirm')));
      await tester.pumpAndSettle();

      expect(fake.reviews, hasLength(1));
      expect(fake.reviews.single['reviewer'], 'Law school clinic');
      expect(find.text('Legal review recorded. The switch can now be turned on.'),
          findsOneWidget);
    });

    testWidgets('a refused review says so', (tester) async {
      final fake = await open(tester);
      fake.reviewFails = true;
      await tester.tap(find.byKey(const Key('feature-record-legal-review')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('legal-review-reviewer')), 'Law school clinic');
      await tester.enterText(find.byKey(const Key('legal-review-summary')),
          'Answers to questions 1-12 are in the letter; no changes needed.');
      await tester.enterText(
          find.byKey(const Key('legal-review-reference')), 'Letter 2027-01-10');
      await tester.pump();
      await tester.tap(find.byKey(const Key('legal-review-confirm')));
      await tester.pumpAndSettle();
      expect(find.textContaining('The review was not recorded.'), findsOneWidget);
    });

    testWidgets('once recorded, the form is gone and the switch can be used',
        (tester) async {
      await open(tester, ready: true);
      expect(find.byKey(const Key('feature-record-legal-review')), findsNothing);
      final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(tile.onChanged, isNotNull);
    });
  });
}
