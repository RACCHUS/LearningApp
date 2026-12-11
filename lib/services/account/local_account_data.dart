import 'dart:convert';

import 'package:learning_pwa/services/account/guest_progress_adoption.dart';
import 'package:learning_pwa/services/fast_preference_store.dart';
import 'package:learning_pwa/services/goal_finder/ai_chat_answer_store.dart';
import 'package:learning_pwa/services/goal_finder/goal_request_service.dart';
import 'package:learning_pwa/services/goal_finder/pending_hand_off_store.dart';
import 'package:learning_pwa/services/goal_finder/saved_plan_store.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:learning_pwa/services/people/family_device.dart';
import 'package:learning_pwa/services/put_to_use/learned_item_store.dart';
import 'package:learning_pwa/services/readiness_checklist_service.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';
import 'package:learning_pwa/utils/account_owner.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Removes what LearningApp keeps on this device for a deleted account.
///
/// Everything goes unless it is listed here, so a new key is removed by
/// default. Two things stay: how the app looks and sounds on this device, and
/// data stored under the ID of a different account.
class LocalAccountData {
  const LocalAccountData({
    required this.hive,
    this.preferences = SharedPreferences.getInstance,
    this.resumes = const ResumeStore(),
  });

  final HiveService hive;
  final Future<SharedPreferences> Function() preferences;

  /// The résumé kept in this browser (NS-3).
  final ResumeStore resumes;

  static const deviceSettings = {
    'settings',
    'themeMode',
    'hands_free_settings',
    'hands_free_enabled_state',
  };

  /// Keys that continue with an account ID. Other keys can contain IDs too (a
  /// lesson, a goal), so only these can belong to somebody else.
  static const accountKeyPrefixes = [
    'learning_events_outbox_',
    'learningapp.product_events.v1.',
    'review_items_cache_',
    'progress.reinforcement_hidden.',
    'manual_generation_v2_job_v1:',
    'manual_generation_v2_capability_v1:',
    'learning_support_anchor_stack_v1:',
    'learning.backfill.v1.',
    'device_local_avatar_v2_',
    ReadinessChecklistStore.keyPrefix,
    DeviceLearnedItemStore.keyPrefix,
    SavedPlanStore.keyPrefix,
    PendingHandOffStore.keyPrefix,
    GoalRequestStore.keyPrefix,
    AiChatAnswerStore.keyPrefix,
    GuestProgressAdoption.declinedKeyPrefix,
    FamilyDevice.keyPrefix,
  ];

  Future<void> clear(String userId) async {
    final prefs = await preferences();
    // Another tab may have written since this one started.
    await prefs.reload();
    for (final key in prefs.getKeys().toList()) {
      if (deviceSettings.contains(key) || _isAnothersKey(key, userId)) continue;
      final rest = _restForOthers(key, prefs.get(key), userId);
      if (rest == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, rest);
      }
    }
    await hive.clearAccountData(userId);
    await resumes.clearAccount(userId);
  }

  /// Removes only what this device keeps under [userId]'s own keys: for a
  /// child's profile that a parent deleted from their own session, where
  /// everything else on the device is the parent's.
  Future<void> clearOnly(String userId) async {
    final prefs = await preferences();
    await prefs.reload();
    for (final key in prefs.getKeys().toList()) {
      if (accountKeyPrefixes.any((prefix) =>
          key.startsWith(prefix) && accountIdAt(key, prefix.length) == userId)) {
        await prefs.remove(key);
      }
    }
    await hive.clearAccountData(userId);
    await resumes.delete(userId);
  }

  static bool _isAnothersKey(String key, String userId) =>
      accountKeyPrefixes.any(
        (prefix) =>
            key.startsWith(prefix) &&
            isAnotherAccount(accountIdAt(key, prefix.length), userId),
      );

  /// The study pace choices of every account share two values. Returns what is
  /// left of them for other accounts, or null to remove the key.
  static String? _restForOthers(String key, Object? raw, String userId) {
    if (raw is! String) return null;
    try {
      switch (key) {
        case FastPreferenceStore.prefsStorageKey:
          final rest = (jsonDecode(raw) as Map<String, dynamic>)
            ..removeWhere(
              (k, _) => !isAnotherAccount(k.split('::').first, userId),
            );
          return rest.isEmpty ? null : jsonEncode(rest);
        case FastPreferenceStore.prefsOfflineQueueKey:
          final rest = [
            for (final change in jsonDecode(raw) as List)
              if (change is Map &&
                  isAnotherAccount(change['user_id'] as String?, userId))
                change,
          ];
          return rest.isEmpty ? null : jsonEncode(rest);
      }
    } catch (_) {
      // Unreadable, so no account can use it.
    }
    return null;
  }
}
