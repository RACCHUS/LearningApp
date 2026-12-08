import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/readiness/readiness_checklist.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/readiness_checklist_provider.dart';
import 'package:learning_pwa/services/readiness_checklist_service.dart';
import 'package:learning_pwa/widgets/targets/readiness_checklists_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeService extends ReadinessChecklistService {
  _FakeService(this.rows);

  final List<ReadinessChecklist> rows;
  int calls = 0;

  @override
  Future<List<ReadinessChecklist>> load() async {
    calls++;
    return rows;
  }
}

const _me = '11111111-1111-4111-8111-111111111111';
const _goal = 'goal-1';

/// The checklists exactly as migration 20261213250000 publishes them.
List<ReadinessChecklist> _published() {
  final manifest = jsonDecode(File('content/checklists/readiness_checklists.json').readAsStringSync())
      as Map<String, dynamic>;
  return [
    for (final (i, c) in (manifest['checklists'] as List).indexed)
      ReadinessChecklist.fromJson({...(c as Map<String, dynamic>), 'id': 'id-$i'}),
  ];
}

Widget _host({
  required TargetType type,
  bool switchOn = true,
  bool child = false,
  _FakeService? service,
}) {
  return ProviderScope(
    overrides: [
      readinessChecklistsSwitchProvider.overrideWithValue(switchOn),
      isChildProfileProvider.overrideWithValue(child),
      readinessChecklistServiceProvider.overrideWithValue(service ?? _FakeService(_published())),
      learnerIdProvider.overrideWithValue(_me),
      contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: ReadinessChecklistsCard(targetId: _goal, targetType: type)),
      ),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the published content', () {
    test('parses every checklist with its items and sources', () {
      final lists = _published();
      expect(lists.map((c) => c.key), [
        'starting-a-job',
        'applying-for-a-job',
        'applying-to-college',
        'fafsa',
        'applying-for-a-scholarship',
        'training-or-apprenticeship',
      ]);
      for (final c in lists) {
        expect(c.items, isNotEmpty, reason: c.key);
        expect(c.sources, isNotEmpty, reason: c.key);
      }
      final teenItems = lists.expand((c) => c.items).where((i) => i.onlyIf != null);
      expect(teenItems.map((i) => i.onlyIf).toSet(),
          {ReadinessChecklistCondition.under18, ReadinessChecklistCondition.federalJob});
    });

    test('a career goal is offered the job checklists, a college goal the college ones', () {
      final lists = _published();
      expect(GoalChecklistState.empty.shown(lists, TargetType.career).map((c) => c.key),
          ['starting-a-job', 'applying-for-a-job', 'training-or-apprenticeship']);
      expect(GoalChecklistState.empty.shown(lists, TargetType.academicProgram).map((c) => c.key),
          ['applying-to-college', 'fafsa', 'applying-for-a-scholarship']);
      expect(GoalChecklistState.empty.shown(lists, TargetType.standardizedExam), isEmpty);
    });
  });

  group('device state', () {
    test('adding, removing and ticking survive a round trip', () {
      final state = GoalChecklistState.empty
          .add('fafsa')
          .remove('starting-a-job')
          .toggle('fafsa', 'account')
          .toggle('fafsa', 'right-year')
          .toggle('fafsa', 'right-year');
      final back = GoalChecklistState.fromJson(jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>);
      expect(back.added, {'fafsa'});
      expect(back.removed, {'starting-a-job'});
      expect(back.isTicked('fafsa', 'account'), isTrue);
      expect(back.isTicked('fafsa', 'right-year'), isFalse);
    });

    test('a tick on an item a later revision dropped no longer counts', () {
      final fafsa = _published().firstWhere((c) => c.key == 'fafsa');
      final state = GoalChecklistState.empty.toggle('fafsa', 'account').toggle('fafsa', 'gone-item');
      expect(state.tickedCount(fafsa), 1);
    });

    test('ticks are kept per account and goal', () async {
      final store = ReadinessChecklistStore();
      await store.save(_me, _goal, GoalChecklistState.empty.toggle('fafsa', 'account'));
      expect((await store.load(_me, _goal)).isTicked('fafsa', 'account'), isTrue);
      expect((await store.load(_me, 'goal-2')).isTicked('fafsa', 'account'), isFalse);
      expect((await store.load('local-user', _goal)).isTicked('fafsa', 'account'), isFalse);
    });
  });

  group('the card', () {
    testWidgets('shows nothing and asks the server nothing while the switch is off', (tester) async {
      final service = _FakeService(_published());
      await tester.pumpWidget(_host(type: TargetType.career, switchOn: false, service: service));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('readiness-checklists-card')), findsNothing);
      expect(service.calls, 0);
    });

    testWidgets("shows nothing on a child's profile, even with the switch on", (tester) async {
      final service = _FakeService(_published());
      await tester.pumpWidget(_host(type: TargetType.career, child: true, service: service));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('readiness-checklists-card')), findsNothing);
      expect(service.calls, 0);
    });

    testWidgets('a career goal shows its suggested checklists and the device-only line', (tester) async {
      await tester.pumpWidget(_host(type: TargetType.career));
      await tester.pumpAndSettle();
      expect(find.text(ReadinessChecklistsCard.title), findsOneWidget);
      expect(find.text(ReadinessChecklistsCard.intro), findsOneWidget);
      expect(find.text('Starting a new job'), findsOneWidget);
      expect(find.text('Applying to college (first year)'), findsNothing);
      expect(find.byKey(const Key('readiness-checklists-add')), findsOneWidget);
    });

    testWidgets('ticks are saved on the device and labelled items explain themselves', (tester) async {
      await tester.pumpWidget(_host(type: TargetType.career));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Starting a new job'));
      await tester.pumpAndSettle();
      expect(find.text('If you are under 18'), findsWidgets);
      expect(find.textContaining('Source: '), findsWidgets);

      final first = find.byKey(const Key('readiness-item-starting-a-job-id-and-work-permission'));
      await tester.ensureVisible(first);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(find.text('1 of 6 ticked'), findsOneWidget);

      final saved = await ReadinessChecklistStore().load(_me, _goal);
      expect(saved.isTicked('starting-a-job', 'id-and-work-permission'), isTrue);
    });

    testWidgets('an item with no source says it is general advice', (tester) async {
      await tester.pumpWidget(_host(type: TargetType.career));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Applying for a job'));
      await tester.pumpAndSettle();
      expect(find.text('General advice'), findsWidgets);
    });

    testWidgets('a checklist can be removed from a goal and another added', (tester) async {
      await tester.pumpWidget(_host(type: TargetType.academicProgram));
      await tester.pumpAndSettle();
      expect(find.text('The FAFSA (federal student aid)'), findsOneWidget);

      await tester.tap(find.text('The FAFSA (federal student aid)'));
      await tester.pumpAndSettle();
      final remove = find.byKey(const Key('readiness-checklist-remove-fafsa'));
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('The FAFSA (federal student aid)'), findsNothing);

      final add = find.byKey(const Key('readiness-checklists-add'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('readiness-checklists-add-starting-a-job')));
      await tester.pumpAndSettle();
      expect(find.text('Starting a new job'), findsOneWidget);

      final saved = await ReadinessChecklistStore().load(_me, _goal);
      expect(saved.removed, {'fafsa'});
      expect(saved.added, {'starting-a-job'});
    });
  });
}
