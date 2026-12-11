import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/goal_finder/ai_chat_answer_store.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

/// `learning.ai_chat_handoff` (figure-it-out plan §9, FIO-12). Seeded OFF, on
/// since 2026-12-11; fails closed. Part of Help me figure it out, so it needs
/// `learning.goal_finder` too, and it is never offered on a child's profile.
/// Nothing reaches the server either way: the prompt is copied by the
/// learner and the pasted answer stays on the device.
final aiChatHandOffEnabledProvider = Provider<bool>((ref) {
  return ref.watch(goalFinderEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.learningAiChatHandoff,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      ) &&
      !ref.watch(isChildProfileProvider);
});

/// The pasted answers and "I'm 18 or older", on this device. Replaced in
/// tests.
final aiChatAnswerStoreProvider = Provider<AiChatAnswerStore>(
  (ref) => AiChatAnswerStore(ref.watch(savedPlanOwnerProvider)),
);
