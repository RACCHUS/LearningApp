import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/lesson_progress.dart';
import 'package:learning_pwa/services/account/guest_progress_adoption.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = '11111111-1111-4111-8111-111111111111';
const _other = '22222222-2222-4222-8222-222222222222';

/// A guest's goals, places and lesson records become the account's own only
/// on a yes, an account's own goal is never overwritten by a guest one, and
/// another account's records are never touched.
void main() {
  const testPath = 'build/test_hive_guest_progress_adoption';
  late Box<LearningContext> contexts;
  late Box<ResumePointer> pointers;
  late Box<UserProgress> progress;

  final older = DateTime.utc(2026, 12, 1);
  final newer = DateTime.utc(2026, 12, 5);

  LearningContext goal(
    String id,
    String rootId, {
    String userId = 'local-user',
    DateTime? at,
    String label = 'Goal',
    Map<String, dynamic> scope = const {},
  }) => LearningContext(
    id: id,
    userId: userId,
    label: label,
    rootType: ContextRootType.target,
    rootId: rootId,
    lastActiveAt: at ?? older,
    scopeConfig: scope,
  );

  ResumePointer place(String contextId, String activity, DateTime at) =>
      ResumePointer(
        contextId: contextId,
        kind: ResumableKind.lesson,
        activityId: activity,
        updatedAt: at,
      );

  UserProgress record(String id, {String userId = 'local', DateTime? at}) =>
      UserProgress(
        id: id,
        userId: userId,
        lessonId: 'lesson-1',
        studyMode: StudyMode.lesson,
        date: at ?? older,
        questionsAnswered: 0,
        correctCount: 0,
        lessonCompleted: true,
        studyTimeSeconds: 0,
      );

  GuestProgressAdoption adoption() => GuestProgressAdoption(
    contexts: contexts,
    pointers: pointers,
    progress: progress,
  );

  setUpAll(() {
    final dir = Directory(testPath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    Hive.init(testPath);
    // One by one: a list would register them all as TypeAdapter<dynamic>.
    if (!Hive.isAdapterRegistered(LearningContextAdapter().typeId)) {
      Hive.registerAdapter(LearningContextAdapter());
    }
    if (!Hive.isAdapterRegistered(ResumePointerAdapter().typeId)) {
      Hive.registerAdapter(ResumePointerAdapter());
    }
    if (!Hive.isAdapterRegistered(UserProgressAdapter().typeId)) {
      Hive.registerAdapter(UserProgressAdapter());
    }
  });

  tearDownAll(() async {
    await Hive.close();
    final dir = Directory(testPath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final stamp = DateTime.now().microsecondsSinceEpoch;
    contexts = await Hive.openBox<LearningContext>('ctx_$stamp');
    pointers = await Hive.openBox<ResumePointer>('ptr_$stamp');
    progress = await Hive.openBox<UserProgress>('prog_$stamp');
  });

  tearDown(() async {
    await contexts.deleteFromDisk();
    await pointers.deleteFromDisk();
    await progress.deleteFromDisk();
  });

  group('pending', () {
    test('lists guest goals and lesson records, newest goal first', () async {
      await contexts.put('g1', goal('g1', 'algebra', label: 'Algebra'));
      await contexts.put(
        'g2',
        goal('g2', 'psych', label: 'Psychology', at: newer),
      );
      await contexts.put('a1', goal('a1', 'excel', userId: _me));
      await contexts.put('o1', goal('o1', 'word', userId: _other));
      await progress.put('p1', record('p1'));
      await progress.put('p2', record('p2', userId: 'local-user'));
      await progress.put('p3', record('p3', userId: _other));

      final work = await adoption().pending(_me);

      expect(work.goals.map((g) => g.id), ['g2', 'g1']);
      expect(work.lessonRecords, 2);
    });

    test('is empty with nothing from a guest', () async {
      await contexts.put('a1', goal('a1', 'excel', userId: _me));
      await contexts.put('o1', goal('o1', 'word', userId: _other));
      expect((await adoption().pending(_me)).isEmpty, isTrue);
    });

    test('never offers anything to a guest or placeholder id', () async {
      await contexts.put('g1', goal('g1', 'algebra'));
      for (final id in ['local-user', 'local', '', 'guest']) {
        expect((await adoption().pending(id)).isEmpty, isTrue, reason: id);
        await adoption().adopt(id);
      }
      expect(contexts.get('g1')!.userId, 'local-user');
    });

    test('a no is remembered for that work and that account only', () async {
      await contexts.put('g1', goal('g1', 'algebra'));
      await progress.put('p1', record('p1'));

      await adoption().decline(_me);

      expect((await adoption().pending(_me)).isEmpty, isTrue);
      expect((await adoption().pending(_other)).isEmpty, isFalse);
      // Declining changes nothing: the guest still has it.
      expect(contexts.get('g1')!.userId, 'local-user');
      expect(progress.get('p1')!.userId, 'local');
    });

    test('new guest work after a no is asked about again', () async {
      await contexts.put('g1', goal('g1', 'algebra'));
      await adoption().decline(_me);

      await contexts.put('g2', goal('g2', 'psych'));
      final work = await adoption().pending(_me);
      expect(work.goals.map((g) => g.id), containsAll(['g1', 'g2']));

      await adoption().decline(_me);
      await progress.put('p1', record('p1', at: newer));
      expect((await adoption().pending(_me)).lessonRecords, 1);
    });

    test('an unreadable remembered no asks again', () async {
      SharedPreferences.setMockInitialValues({
        '${GuestProgressAdoption.declinedKeyPrefix}$_me': 'not json',
      });
      await contexts.put('g1', goal('g1', 'algebra'));
      expect((await adoption().pending(_me)).isEmpty, isFalse);
    });
  });

  group('adopt', () {
    test(
      'a goal the account lacks becomes its own, place and id kept',
      () async {
        await contexts.put('g1', goal('g1', 'algebra', label: 'Algebra'));
        await pointers.put('g1', place('g1', 'lesson-3', older));

        final report = await adoption().adopt(_me);

        expect(report.movedGoals, 1);
        expect(report.mergedGoals, 0);
        final owned = contexts.get('g1')!;
        expect(owned.userId, _me);
        expect(owned.label, 'Algebra');
        expect(pointers.get('g1')!.activityId, 'lesson-3');
        expect((await adoption().pending(_me)).isEmpty, isTrue);
      },
    );

    test('a goal the account has keeps the account settings', () async {
      await contexts.put(
        'a1',
        goal(
          'a1',
          'algebra',
          userId: _me,
          label: 'Mine',
          at: older,
          scope: {'k': 'account'},
        ),
      );
      await contexts.put(
        'g1',
        goal('g1', 'algebra', label: 'Guest', at: newer, scope: {'k': 'guest'}),
      );

      final report = await adoption().adopt(_me);

      expect(report.mergedInto, {'g1': 'a1'});
      expect(contexts.containsKey('g1'), isFalse);
      final kept = contexts.get('a1')!;
      expect(kept.label, 'Mine');
      expect(kept.scopeConfig, {'k': 'account'});
      // Recency moves forward to when the guest last studied it.
      expect(kept.lastActiveAt, newer);
    });

    test('the account goal never moves back in time', () async {
      await contexts.put('a1', goal('a1', 'algebra', userId: _me, at: newer));
      await contexts.put('g1', goal('g1', 'algebra', at: older));
      await adoption().adopt(_me);
      expect(contexts.get('a1')!.lastActiveAt, newer);
    });

    test('the newer place wins when both have one', () async {
      await contexts.put('a1', goal('a1', 'algebra', userId: _me));
      await contexts.put('g1', goal('g1', 'algebra'));
      await pointers.put('a1', place('a1', 'account-lesson', newer));
      await pointers.put('g1', place('g1', 'guest-lesson', older));

      await adoption().adopt(_me);

      expect(pointers.get('a1')!.activityId, 'account-lesson');
      expect(pointers.containsKey('g1'), isFalse);

      await contexts.put('a2', goal('a2', 'psych', userId: _me));
      await contexts.put('g2', goal('g2', 'psych'));
      await pointers.put('a2', place('a2', 'account-lesson', older));
      await pointers.put('g2', place('g2', 'guest-lesson', newer));

      await adoption().adopt(_me);

      final moved = pointers.get('a2')!;
      expect(moved.activityId, 'guest-lesson');
      expect(moved.contextId, 'a2');
    });

    test('a guest place fills an account goal that has none', () async {
      await contexts.put('a1', goal('a1', 'algebra', userId: _me));
      await contexts.put('g1', goal('g1', 'algebra'));
      await pointers.put('g1', place('g1', 'guest-lesson', older));

      await adoption().adopt(_me);

      expect(pointers.get('a1')!.activityId, 'guest-lesson');
    });

    test('lesson records become the account\'s, unsynced, ids kept', () async {
      await progress.put('p1', record('p1'));
      await progress.put('p2', record('p2', userId: 'local-user'));
      await progress.put('p3', record('p3', userId: _other));

      final report = await adoption().adopt(_me);

      expect(report.lessonRecords, 2);
      for (final id in ['p1', 'p2']) {
        expect(progress.get(id)!.userId, _me, reason: id);
        expect(progress.get(id)!.isSynced, isFalse, reason: id);
      }
      expect(progress.get('p3')!.userId, _other);
    });

    test('another account\'s goals and places are never touched', () async {
      await contexts.put('o1', goal('o1', 'algebra', userId: _other));
      await pointers.put('o1', place('o1', 'theirs', older));
      await contexts.put('g1', goal('g1', 'algebra'));

      final report = await adoption().adopt(_me);

      // Same root as the other account's goal, but that is not this
      // account's, so the guest goal moves in as a new one.
      expect(report.movedGoals, 1);
      expect(contexts.get('o1')!.userId, _other);
      expect(pointers.get('o1')!.activityId, 'theirs');
    });

    test('the active goal follows a merge', () async {
      SharedPreferences.setMockInitialValues({
        GuestProgressAdoption.defaultContextKey: 'g1',
      });
      await contexts.put('a1', goal('a1', 'algebra', userId: _me));
      await contexts.put('g1', goal('g1', 'algebra'));

      await adoption().adopt(_me);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(GuestProgressAdoption.defaultContextKey), 'a1');
    });

    test('two guest goals for one root merge into one account goal', () async {
      // Saved under both placeholders by older builds.
      await contexts.put('g1', goal('g1', 'algebra', at: older));
      await contexts.put(
        'g2',
        goal('g2', 'algebra', userId: 'local', at: newer),
      );

      final report = await adoption().adopt(_me);

      expect(report.movedGoals, 1);
      expect(report.mergedGoals, 1);
      final mine = contexts.values.where((c) => c.userId == _me).toList();
      expect(mine, hasLength(1));
      expect(mine.single.lastActiveAt, newer);
    });

    test('running it again changes nothing', () async {
      await contexts.put('g1', goal('g1', 'algebra'));
      await progress.put('p1', record('p1'));
      await adoption().adopt(_me);
      final again = await adoption().adopt(_me);
      expect(again.movedGoals + again.mergedGoals + again.lessonRecords, 0);
      expect(contexts.get('g1')!.userId, _me);
    });
  });
}
