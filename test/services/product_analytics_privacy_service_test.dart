import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/product_analytics_privacy_service.dart';

void main() {
  String user = 'synthetic-user';
  var consent = false;
  var pageCalls = 0;
  Object? sentVersion;
  Object? answers;
  Object? hints;
  Object? versions;

  ProductAnalyticsPrivacyService fake({
    bool eligible = true,
    bool collectionActive = false,
    bool policyReady = false,
    bool guest = false,
    String? policyVersion = productAnalyticsNoticeVersion,
  }) => ProductAnalyticsPrivacyService(
        currentUserId: () => user,
        rpc: (name,params) async {
          if (name == 'get_my_product_analytics_privacy_status') {
            return {
              'schema_version': 1,
              'eligible': eligible,
              'consented': consent,
              'is_anonymous': guest,
              'collection_active': collectionActive,
              'policy_ready': policyReady,
              'policy_version': policyVersion,
              'changed_at': null,
            };
          }
          if (name == 'set_product_analytics_consent') {
            consent = params?['p_consent'] == true;
            sentVersion = params?['p_policy_version'];
            return {'consented': consent};
          }
          if (name == 'export_my_product_events_page') {
            pageCalls++;
            final id = params?['p_before_event_id'];
            if (id == null) {
              return {
                'events': [
                  {'event_id': 'event-a'},
                  {'event_id': 'event-b'},
                ],
                'has_more': true,
                'next_before_received_at': '2026-11-10T03:00:00Z',
                'next_before_event_id': 'event-b',
              };
            }
            if (id == 'event-b') {
              return {
                'events': [
                  {'event_id': 'event-c'},
                ],
                'has_more': false,
                'next_before_received_at': null,
                'next_before_event_id': null,
              };
            }
          }
          if (name == 'export_my_scored_answers') return answers;
          if (name == 'export_my_lesson_versions') return versions;
          if (name == 'export_my_hint_marks') return hints;
          throw StateError('Unexpected RPC: $name');
        });

  setUp(() {
    user = 'synthetic-user';
    consent = false;
    pageCalls = 0;
    versions = [
      {'lesson_id': 'l1', 'version': 'other'},
    ];
    answers = [
      {'question_id': 'q1', 'score': 1, 'option_chosen': '2'},
    ];
    hints = [
      {'question_id': 'q2', 'hint_opened_at': '2026-12-07T10:00:00Z'},
    ];
  });

  test('unapproved consent and collection remain disabled by default',
      () async {
    final service = fake();
    final status = await service.status();
    expect(status.eligible, isTrue);
    expect(status.canCollect, isFalse);
    expect(status.canOptIn, isFalse);
    await expectLater(service.chooseConsent(true), throwsStateError);
    expect(consent, isFalse);
  });

  test('missing policyReady is not interpreted as approval', () {
    final state = ProductAnalyticsPrivacyStatus.fromJson({
      'schema_version': 1, 'eligible': true, 'consented': true,
      'is_anonymous': false, 'collection_active': true,
    });
    expect(state.policyReady, isFalse);
    expect(state.canCollect, isFalse);
  });

  test('reviewed eligible account can opt in only after release signals',
      () async {
    final service = fake(collectionActive:true,policyReady:true);
    expect((await service.chooseConsent(true)).consented, isTrue);
    expect((await service.status()).canCollect, isTrue);
    expect(sentVersion, productAnalyticsNoticeVersion);
    expect((await service.chooseConsent(false)).consented, isFalse);
    expect(sentVersion, isNull);
  });

  test('a notice this build does not show cannot be agreed to or used',
      () async {
    for (final version in <String?>[null, 'basic-2026-12-03', 'later']) {
      consent = true;
      final service = fake(
          collectionActive: true, policyReady: true, policyVersion: version);
      final status = await service.status();
      expect(status.canOptIn, isFalse, reason: '$version');
      expect(status.canCollect, isFalse, reason: '$version');
      await expectLater(service.chooseConsent(true), throwsStateError);
      // Withdrawing still works.
      expect((await service.chooseConsent(false)).consented, isFalse);
    }
  });

  test('withdrawal works even before policy approval', () async {
    consent = true;
    final service = fake();
    final next = await service.chooseConsent(false);
    expect(next.consented, isFalse);
  });

  test('guest cannot become collection-eligible', () async {
    final service = fake(
        guest:true,collectionActive:true,policyReady:true);
    final state = await service.status();
    expect(state.canCollect, isFalse);
    expect(state.canOptIn, isFalse);
  });

  test('export reads all pages, not just the first 100', () async {
    final service = fake();
    final json = jsonDecode(await service.exportJson()) as Map;
    expect((json['events'] as List).length, 3);
    expect(pageCalls, 2);
    expect(json['format'], 'learningapp-product-analytics-export');
    expect((json['first_answers'] as List).single['question_id'], 'q1');
    expect((json['lesson_versions'] as List).single['version'], 'other');
    expect((json['hints_opened'] as List).single['question_id'], 'q2');
    expect(json['schema_version'], 4);
  });

  test('an export without the hint marks is refused, not half given',
      () async {
    hints = null;
    await expectLater(fake().exportJson(), throwsStateError);
  });

  test('an export without the lesson versions is refused, not half given',
      () async {
    versions = null;
    await expectLater(fake().exportJson(), throwsStateError);
  });

  test('an export without the first answers is refused, not half given',
      () async {
    for (final missing in <Object?>[null, {}]) {
      answers = missing;
      await expectLater(fake().exportJson(), throwsStateError);
    }
  });

  test('account switch interrupts export before exposing prior account data',
      () async {
    final service = ProductAnalyticsPrivacyService(
      currentUserId: () => user,
      rpc: (name,params) async {
        user = 'another-user';
        return {
          'events': [], 'has_more': false,
          'next_before_received_at': null,'next_before_event_id': null,
        };
      },
    );
    await expectLater(service.exportJson(), throwsStateError);
  });

  test('malformed status is never silently interpreted as no consent', () {
    expect(() => ProductAnalyticsPrivacyStatus.fromJson({
      'eligible': false, 'consented': false,
    }), throwsFormatException);
  });
}
