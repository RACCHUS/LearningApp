import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/lesson_progress.dart';
import 'package:learning_pwa/models/local_lesson.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/services/account/account_deletion_service.dart';
import 'package:learning_pwa/services/account/guest_progress_adoption.dart';
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/content_generation/manual_job_store.dart';
import 'package:learning_pwa/services/content_generation/model_capability_store.dart';
import 'package:learning_pwa/services/fast_preference_store.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:learning_pwa/services/learning_support/support_session_store.dart';
import 'package:learning_pwa/services/offline/learning_event_outbox.dart';
import 'package:learning_pwa/services/readiness_checklist_service.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';
import 'package:learning_pwa/services/study_reminder_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test_helpers/fake_supabase_client.dart';

const _me = '11111111-1111-4111-8111-111111111111';
const _other = '22222222-2222-4222-8222-222222222222';
const _lesson = '33333333-3333-4333-8333-333333333333';

class _Auth extends FakeGoTrueClient {
  _Auth(this.log)
    : super(
        const User(
          id: _me,
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '2026-12-01T00:00:00Z',
        ),
      );

  final List<String> log;
  Object? signOutError;

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    log.add('signOut');
    currentUser = null;
    if (signOutError case final error?) throw error;
  }
}

class _Client extends FakeSupabaseClient {
  _Client(this._auth);
  final _Auth _auth;

  @override
  _Auth get auth => _auth;
}

class _Push extends WebPushClient {
  const _Push(this.log);
  final List<String> log;

  @override
  Future<String?> unsubscribe() async {
    log.add('unsubscribe');
    return null;
  }
}

class _LocalData extends LocalAccountData {
  _LocalData(this.log) : super(hive: HiveService());
  final List<String> log;
  bool fail = false;

  @override
  Future<void> clear(String userId) async {
    log.add('clear $userId');
    if (fail) throw StateError('disk full');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AccountDeletionService', () {
    late List<String> log;
    late _Auth auth;
    late _LocalData local;
    late AccountDeletionService service;
    Object? rpcError;

    setUp(() {
      log = [];
      rpcError = null;
      auth = _Auth(log);
      local = _LocalData(log);
      final client = _Client(auth)
        ..rpcHandler = (fn, {params}) {
          log.add('$fn $params');
          if (rpcError case final error?) throw error;
          return null;
        };
      service = AccountDeletionService(
        client: client,
        localData: local,
        push: _Push(log),
      );
    });

    Future<AccountDeletionProblem> problem() async {
      try {
        await service.deleteMyAccount(confirmation: 'DELETE');
      } on AccountDeletionException catch (error) {
        return error.problem;
      }
      fail('expected a refusal');
    }

    test('deletes on the server first, then signs out and clears', () async {
      expect(await service.deleteMyAccount(confirmation: 'DELETE'), isTrue);
      expect(log, [
        'delete_my_account {p_confirmation: DELETE}',
        'signOut',
        'unsubscribe',
        'clear $_me',
      ]);
    });

    test('an account that is already gone counts as deleted', () async {
      rpcError = const PostgrestException(
        message: 'account_not_found',
        code: 'P0002',
      );
      expect(await service.deleteMyAccount(confirmation: 'DELETE'), isTrue);
      expect(log.last, 'clear $_me');
    });

    test('a refusal leaves the session and the device alone', () async {
      const cases = {
        'recent_sign_in_required': AccountDeletionProblem.recentSignInRequired,
        'session_ended': AccountDeletionProblem.sessionEnded,
        'stored_files_remain': AccountDeletionProblem.storedFilesRemain,
        'feature_disabled': AccountDeletionProblem.unavailable,
        'confirmation_required': AccountDeletionProblem.failed,
      };
      for (final entry in cases.entries) {
        rpcError = PostgrestException(message: entry.key, code: '42501');
        expect(await problem(), entry.value, reason: entry.key);
      }
      expect(log.where((l) => !l.startsWith('delete_my_account')), isEmpty);
      expect(auth.currentUser, isNotNull);
    });

    test('only a database answer proves that nothing was deleted', () async {
      rpcError = const PostgrestException(message: 'timeout', code: '57014');
      expect(await problem(), AccountDeletionProblem.failed);
      rpcError = const PostgrestException(message: 'JWT', code: 'PGRST301');
      expect(await problem(), AccountDeletionProblem.failed);
      rpcError = const PostgrestException(message: 'Gateway', code: '504');
      expect(await problem(), AccountDeletionProblem.unconfirmed);
      rpcError = const SocketException('offline');
      expect(await problem(), AccountDeletionProblem.unconfirmed);
      expect(auth.currentUser, isNotNull);
    });

    test('trouble after the deletion is not a failed deletion', () async {
      auth.signOutError = const AuthException('network');
      expect(await service.deleteMyAccount(confirmation: 'DELETE'), isTrue);
    });

    test('says when the device could not be cleared', () async {
      local.fail = true;
      expect(await service.deleteMyAccount(confirmation: 'DELETE'), isFalse);
    });

    test('without a session nothing is sent', () async {
      auth.currentUser = null;
      expect(await problem(), AccountDeletionProblem.sessionEnded);
      expect(log, isEmpty);
    });
  });

  group('LocalAccountData', () {
    late Directory dir;
    late HiveService hive;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('account_data_test_');
      Hive.init(dir.path);
      registerHiveAdapters();
      hive = HiveService();
      await hive.init();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('the account prefixes are the ones the stores use', () {
      const prefixes = LocalAccountData.accountKeyPrefixes;
      expect(prefixes, contains(ManualJobStore.keyPrefix));
      expect(prefixes, contains(ModelCapabilityStore.keyPrefix));
      expect(prefixes, contains(SupportSessionStore.keyPrefix));
      expect(prefixes, contains(GuestProgressAdoption.declinedKeyPrefix));
      expect(prefixes, contains(ReadinessChecklistStore.keyPrefix));
      expect(ReadinessChecklistStore.storageKey(_me, 'goal-1'),
          startsWith('${ReadinessChecklistStore.keyPrefix}$_me'));
      expect(prefixes, contains(LearningEventOutbox.storageKeyForUser('')));
    });

    test('removes everything but device settings and other accounts', () async {
      SharedPreferences.setMockInitialValues({
        // Stays: how the app looks and sounds here.
        'settings': '{}',
        'themeMode': 'light',
        'hands_free_settings': '{}',
        // Stays: another account's own data.
        for (final prefix in LocalAccountData.accountKeyPrefixes)
          '$prefix$_other': 'other',
        'learningapp.product_events.v1.$_other.event-1': 'other',
        // Goes: this account, no account, and anything unknown.
        for (final prefix in LocalAccountData.accountKeyPrefixes)
          '$prefix$_me': 'mine',
        'learningapp.product_events.v1.$_me.event-1': 'mine',
        'manual_generation_v2_job_v1:guest': 'guest',
        'learning_events_outbox_anonymous': ['guest'],
        'learner_resources_v1': '[]',
        'study_mode_$_lesson': 'quiz',
        'generation_session_v1': '{}',
        'a_key_added_later': 'x',
        // Shared values: only the other account's part stays.
        FastPreferenceStore.prefsStorageKey: jsonEncode({
          '$_me::c1': {'context_id': 'c1'},
          '__guest__::c2': {'context_id': 'c2'},
          '$_other::c3': {'context_id': 'c3'},
        }),
        FastPreferenceStore.prefsOfflineQueueKey: jsonEncode([
          {'mutation_id': 'm1', 'user_id': _me},
          {'mutation_id': 'm2', 'user_id': null},
          {'mutation_id': 'm3', 'user_id': _other},
        ]),
      });

      await LocalAccountData(hive: hive).clear(_me);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {
        'settings',
        'themeMode',
        'hands_free_settings',
        for (final prefix in LocalAccountData.accountKeyPrefixes)
          '$prefix$_other',
        'learningapp.product_events.v1.$_other.event-1',
        FastPreferenceStore.prefsStorageKey,
        FastPreferenceStore.prefsOfflineQueueKey,
      });
      expect(
        jsonDecode(prefs.getString(FastPreferenceStore.prefsStorageKey)!),
        {
          '$_other::c3': {'context_id': 'c3'},
        },
      );
      expect(
        jsonDecode(prefs.getString(FastPreferenceStore.prefsOfflineQueueKey)!),
        [
          {'mutation_id': 'm3', 'user_id': _other},
        ],
      );
    });

    test('removes a shared value that nobody can read', () async {
      SharedPreferences.setMockInitialValues({
        FastPreferenceStore.prefsStorageKey: 'not json',
      });
      await LocalAccountData(hive: hive).clear(_me);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    test('keeps only other accounts in the offline boxes', () async {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime.utc(2026, 12, 2);
      for (final owner in [_me, 'local', _other]) {
        await hive.cacheLocalLesson(
          LocalLesson(
            id: 'lesson-$owner',
            title: 't',
            description: 'd',
            tags: const [],
            createdAt: now,
            updatedAt: now,
            userId: owner,
          ),
        );
        await hive.cacheProgress(
          UserProgress(
            id: 'progress-$owner',
            userId: owner,
            lessonId: _lesson,
            studyMode: StudyMode.lesson,
            date: now,
            questionsAnswered: 0,
            correctCount: 0,
            lessonCompleted: false,
            studyTimeSeconds: 0,
          ),
        );
        await hive.learningContextBox.put(
          'context-$owner',
          LearningContext(
            id: 'context-$owner',
            userId: owner,
            label: 'l',
            rootType: ContextRootType.lesson,
            rootId: _lesson,
            lastActiveAt: now,
          ),
        );
        await hive.resumePointerBox.put(
          'context-$owner',
          ResumePointer(
            contextId: 'context-$owner',
            kind: ResumableKind.lesson,
            activityId: _lesson,
            updatedAt: now,
          ),
        );
      }

      await LocalAccountData(hive: hive).clear(_me);

      expect(await hive.getLocalLesson('lesson-$_me'), isNull);
      expect(await hive.getLocalLesson('lesson-local'), isNull);
      expect(await hive.getLocalLesson('lesson-$_other'), isNotNull);
      expect((await hive.getProgress()).map((p) => p.userId), [_other]);
      expect(hive.learningContextBox.keys, ['context-$_other']);
      expect(hive.resumePointerBox.keys, ['context-$_other']);
    });

    test("removes the résumé kept in this browser (NS-3), not another's",
        () async {
      const resumes = ResumeStore();
      await resumes.save(_me, const Resume(name: 'Me'));
      await resumes.save(ResumeStore.guestOwner, const Resume(name: 'Guest'));
      await resumes.save(_other, const Resume(name: 'Other'));

      await LocalAccountData(hive: hive).clear(_me);

      expect(await resumes.has(_me), isFalse);
      expect(await resumes.has(ResumeStore.guestOwner), isFalse);
      expect(await resumes.has(_other), isTrue);
    });

    test("a deleted child's profile loses only its own résumé", () async {
      const resumes = ResumeStore();
      await resumes.save(_me, const Resume(name: 'Child'));
      await resumes.save(_other, const Resume(name: 'Parent'));

      await LocalAccountData(hive: hive).clearOnly(_me);

      expect(await resumes.has(_me), isFalse);
      expect(await resumes.has(_other), isTrue);
    });
  });
}
