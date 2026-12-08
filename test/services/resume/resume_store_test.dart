import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';

const _me = '11111111-1111-4111-8111-111111111111';
const _other = '22222222-2222-4222-8222-222222222222';

void main() {
  late Directory dir;
  const store = ResumeStore(boxName: 'resume_store_test');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('resume_store_test');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.deleteBoxFromDisk('resume_store_test');
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('one résumé per account; another account cannot read it', () async {
    await store.save(_me, const Resume(name: 'Me', federalJob: true));
    await store.save(_other, const Resume(name: 'Other'));
    expect(await store.load(_me), const Resume(name: 'Me', federalJob: true));
    expect((await store.load(_other))!.name, 'Other');
    expect(await store.load(ResumeStore.guestOwner), isNull);
  });

  test('saving an empty résumé removes it', () async {
    await store.save(_me, const Resume(name: 'Me'));
    expect(await store.has(_me), isTrue);
    await store.save(_me, const Resume());
    expect(await store.has(_me), isFalse);
  });

  test('delete removes only that owner', () async {
    await store.save(_me, const Resume(name: 'Me'));
    await store.save(_other, const Resume(name: 'Other'));
    await store.delete(_me);
    expect(await store.has(_me), isFalse);
    expect(await store.has(_other), isTrue);
  });

  test(
    'delete my account clears mine and any without an account, keeps others',
    () async {
      await store.save(_me, const Resume(name: 'Me'));
      await store.save(_other, const Resume(name: 'Other'));
      await store.save(ResumeStore.guestOwner, const Resume(name: 'Guest'));
      await store.clearAccount(_me);
      expect(await store.has(_me), isFalse);
      expect(await store.has(ResumeStore.guestOwner), isFalse);
      expect(await store.has(_other), isTrue);
    },
  );

  test('a résumé started without an account can move to one', () async {
    await store.save(ResumeStore.guestOwner, const Resume(name: 'Guest'));
    expect(await store.guestOwnerWithResume(), ResumeStore.guestOwner);
    expect(await store.move(ResumeStore.guestOwner, _me), isTrue);
    expect((await store.load(_me))!.name, 'Guest');
    expect(await store.guestOwnerWithResume(), isNull);
  });

  test('moving never replaces an existing résumé', () async {
    await store.save(ResumeStore.guestOwner, const Resume(name: 'Guest'));
    await store.save(_me, const Resume(name: 'Mine'));
    expect(await store.move(ResumeStore.guestOwner, _me), isFalse);
    expect((await store.load(_me))!.name, 'Mine');
  });

  test('an unreadable entry loads empty and can still be deleted', () async {
    final box = await Hive.openBox<String>('resume_store_test');
    await box.put(_me, 'not json');
    expect(await store.load(_me), const Resume());
    await store.delete(_me);
    expect(await store.has(_me), isFalse);
  });
}
