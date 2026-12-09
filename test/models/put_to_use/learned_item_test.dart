import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/put_to_use/learned_item.dart';
import 'package:learning_pwa/models/put_to_use/put_to_use_texts.dart';
import 'package:learning_pwa/providers/put_it_to_use_provider.dart';
import 'package:learning_pwa/screens/library/library_screen.dart' show matchesPutItToUse;
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/put_to_use/learned_item_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An account that takes [room] more items, then refuses (like `item_limit`).
class _FakeAccount implements LearnedItemStore {
  _FakeAccount(this.room);

  int room;
  final saved = <LearnedItem>[];

  @override
  Future<List<LearnedItem>> list() async => List.of(saved);

  @override
  Future<String> save(LearnedItem item) async {
    if (room-- <= 0) throw StateError('item_limit');
    saved.add(item.copyWith(id: 'acc-${saved.length}'));
    return 'acc-${saved.length - 1}';
  }

  @override
  Future<void> delete(String id) async => saved.removeWhere((i) => i.id == id);
}

void main() {
  group('LearnedItem', () {
    test('round-trips through JSON, keeping only the month', () {
      final item = LearnedItem(
        id: 'a',
        title: 'CNA certificate',
        kind: LearnedKind.certificate,
        place: ' Valencia College ',
        finishedOn: DateTime(2026, 5, 17),
      );
      final json = item.toJson();
      expect(json['finished_on'], '2026-05-01');
      expect(json['place'], 'Valencia College');
      final back = LearnedItem.fromJson(json)!;
      expect(back.finishedOn, DateTime(2026, 5));
      expect(back.place, 'Valencia College');
      expect(back.summary, 'Certificate · Valencia College · May 2026');
    });

    test('says when it is not finished yet, and leaves out what is missing', () {
      const item = LearnedItem(id: 'b', title: 'Excel', kind: LearnedKind.course, status: LearnedStatus.almost);
      expect(item.summary, 'Course · Nearly finished');
      expect(item.toJson().containsKey('place'), isFalse);
      expect(item.toJson().containsKey('finished_on'), isFalse);
    });

    test('unreadable rows are dropped; unknown kinds and statuses fall back', () {
      expect(LearnedItem.fromJson('nonsense'), isNull);
      expect(LearnedItem.fromJson({'id': 'x', 'title': '  '}), isNull);
      expect(LearnedItem.fromJson({'title': 'No id'}), isNull);
      final odd = LearnedItem.fromJson({'id': 1, 'title': 'Odd', 'kind': 'spaceship', 'status': '?'})!;
      expect(odd.id, '1');
      expect(odd.kind, LearnedKind.other);
      expect(odd.status, LearnedStatus.finished);
    });

    test('degrees and courses go under Education on a résumé, the rest under certifications', () {
      expect(LearnedKind.degree.isEducation, isTrue);
      expect(LearnedKind.course.isEducation, isTrue);
      expect(LearnedKind.licence.isEducation, isFalse);
      expect(LearnedKind.certificate.isEducation, isFalse);
    });
  });

  group('DeviceLearnedItemStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('adds, edits and deletes, per owner', () async {
      final store = DeviceLearnedItemStore('guest');
      final id = await store.save(const LearnedItem(id: '', title: 'Forklift licence', kind: LearnedKind.licence));
      expect(id, startsWith('local-'));
      expect((await store.list()).single.title, 'Forklift licence');

      await store.save(LearnedItem(id: id, title: 'Forklift certification', kind: LearnedKind.certificate));
      expect((await store.list()).single.title, 'Forklift certification');
      expect(await DeviceLearnedItemStore('someone-else').list(), isEmpty);

      expect(() => store.save(const LearnedItem(id: 'missing', title: 'Nope')), throwsStateError);
      await store.delete(id);
      expect(await store.list(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(DeviceLearnedItemStore.storageKey('guest')), isFalse);
    });

    test('keeps at most fifty', () async {
      final store = DeviceLearnedItemStore('guest');
      for (var i = 0; i < LearnedItem.maxItems; i++) {
        await store.save(LearnedItem(id: '', title: 'Item $i'));
      }
      expect(() => store.save(const LearnedItem(id: '', title: 'One more')), throwsStateError);
    });

    test('an unreadable entry reads as empty', () async {
      SharedPreferences.setMockInitialValues({DeviceLearnedItemStore.storageKey('guest'): '{not json'});
      expect(await DeviceLearnedItemStore('guest').list(), isEmpty);
    });

    test('deleting an account removes the browser list', () {
      expect(LocalAccountData.accountKeyPrefixes, contains(DeviceLearnedItemStore.keyPrefix));
    });
  });

  group('Put it to use', () {
    test('Library search offers it for job, school, licence, business and hobby words', () {
      for (final q in ['resume', 'Résumé', 'CV', 'job', 'jobs near me', 'interview', 'college', 'FAFSA',
          'apprenticeship', 'licence', 'license', 'certificate', 'start a business', 'LLC', 'soccer league',
          'hobby', 'what next step', 'res', 'busi']) {
        expect(matchesPutItToUse(q), isTrue, reason: q);
      }
      for (final q in ['', 'a', 'algebra', 'photosynthesis', 'excel formulas', 'cvs pharmacy notes']) {
        expect(matchesPutItToUse(q), isFalse, reason: q);
      }
    });

    test('sections that fit what the learner told us come first', () {
      expect(PutToUseDoor.ordered(const []), PutToUseDoor.values);
      final order = PutToUseDoor.ordered(const [LearnedItem(id: '1', title: 'Chess', kind: LearnedKind.hobby)]);
      expect(order.first, PutToUseDoor.hobby);
      expect(order.toSet(), PutToUseDoor.values.toSet());
      final licence =
          PutToUseDoor.ordered(const [LearnedItem(id: '2', title: 'NCLEX', kind: LearnedKind.exam)]);
      expect(licence.take(2), [PutToUseDoor.job, PutToUseDoor.licence]);
    });

    test('the AI words name what was learned and the goal, and ask for official sources', () {
      final prompt = PutToUseTexts.aiPrompt(
        door: PutToUseDoor.business,
        learned: const [LearnedItem(id: '1', title: 'Baking course', kind: LearnedKind.course)],
      );
      expect(prompt, contains('- Baking course (Course)'));
      expect(prompt, contains('What I want: start a small business'));
      expect(prompt, contains('official sources'));
      final many = [for (var i = 0; i < 15; i++) LearnedItem(id: '$i', title: 'Thing $i')];
      expect(RegExp('^- ', multiLine: true).allMatches(PutToUseTexts.aiPrompt(learned: many)), hasLength(10));
      expect(PutToUseTexts.aiPrompt(), isNot(contains("What I've learned")));
    });

    test('every section has a page or a place to go, and the AI examples are https', () {
      for (final d in PutToUseDoor.values) {
        expect(PutToUseDoor.fromId(d.id), d);
      }
      expect(PutToUseDoor.fromId('nope'), isNull);
      for (final ai in PutToUseTexts.aiExamples) {
        expect(Uri.parse(ai.url).scheme, 'https');
      }
    });
  });

  group('Move to my account', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    ProviderContainer container(_FakeAccount account) {
      final c = ProviderContainer(overrides: [
        learnedItemsEnabledProvider.overrideWithValue(true),
        learnedItemsUseAccountProvider.overrideWithValue(true),
        learnedItemStoreProvider.overrideWithValue(account),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('moves each item once, and keeps the rest in the browser if the account refuses', () async {
      final browser = DeviceLearnedItemStore(learnedItemsDeviceOwner);
      for (final title in ['One', 'Two', 'Three']) {
        await browser.save(LearnedItem(id: '', title: title));
      }
      final account = _FakeAccount(2);
      final c = container(account);
      expect(await c.read(learnedItemsLeftInBrowserProvider.future), 3);

      await expectLater(c.read(learnedItemsProvider.notifier).moveFromBrowser(), throwsStateError);
      expect(account.saved.map((i) => i.title), ['One', 'Two']);
      expect((await browser.list()).map((i) => i.title), ['Three'], reason: 'moved items left the browser');
      expect(await c.read(learnedItemsLeftInBrowserProvider.future), 1);

      account.room = 5;
      expect(await c.read(learnedItemsProvider.notifier).moveFromBrowser(), 1);
      expect(account.saved.map((i) => i.title), ['One', 'Two', 'Three'], reason: 'nothing copied twice');
      expect(await browser.list(), isEmpty);
      expect((await c.read(learnedItemsProvider.future)).length, 3);
    });
  });
}
