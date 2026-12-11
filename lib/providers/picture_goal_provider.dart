import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/literacy/picture_goal.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The goal a grown-up picked on the pictures path's "What do you want to
/// do?" (figure-it-out plan §13.2, FIO-5), kept on this device only. Nothing
/// is sent; Delete my account clears it with the rest of the device's keys.
class PictureGoalNotifier extends StateNotifier<String?> {
  PictureGoalNotifier({String? initial, bool load = true}) : super(initial) {
    loaded = load ? _load() : Future<void>.value();
  }

  static const String key = 'pre_reader_goal';

  /// Done once the kept goal has been read: the start screen waits for it
  /// before it speaks.
  late final Future<void> loaded;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(key);
      if (mounted && id != null && pictureGoalById(id) != null) state = id;
    } catch (_) {
      // No storage: no goal picture.
    }
  }

  Future<void> choose(PictureGoal goal) async {
    state = goal.id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, goal.id);
    } catch (_) {}
  }

  Future<void> clear() async {
    state = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {}
  }
}

final pictureGoalStoreProvider =
    StateNotifierProvider<PictureGoalNotifier, String?>(
      (ref) => PictureGoalNotifier(),
    );

/// Whether "What do you want to do?" is offered: `learning.goal_finder` is
/// on and a grown-up is learning. The child path skips the question.
final pictureGoalsOfferedProvider = Provider<bool>((ref) {
  if (!ref.watch(goalFinderEnabledProvider)) return false;
  return ref.watch(preReaderProvider).track == PreReaderTrack.adult;
});

/// The chosen goal, or null while the question isn't offered.
final activePictureGoalProvider = Provider<PictureGoal?>((ref) {
  if (!ref.watch(pictureGoalsOfferedProvider)) return null;
  return pictureGoalById(ref.watch(pictureGoalStoreProvider));
});
