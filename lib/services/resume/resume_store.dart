import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:learning_pwa/utils/account_owner.dart';

/// Keeps résumés in this browser only (plan NS-3 §5.4): a Hive box with one
/// entry per account, so two people who share a browser profile each see
/// their own. Nothing here talks to the server, and there is no sync.
///
/// Anyone using the same browser profile can read the box, which the screen
/// says. Encrypting it with a key kept in the same browser would not change
/// that, so it is not done.
class ResumeStore {
  const ResumeStore({this.boxName = defaultBoxName});

  /// Not `resume_pointers`, which is where a lesson resumes.
  static const defaultBoxName = 'resume_builder_v1';

  /// The owner used when nobody is signed in.
  static const guestOwner = 'guest';

  final String boxName;

  /// Whether the app's storage is set up. Settings and sign-out ask before
  /// looking for a résumé: opening a box before then fails in a way Hive
  /// reports as an uncaught error.
  bool get ready {
    try {
      return hiveService.isInitialized;
    } catch (_) {
      return false;
    }
  }

  Future<Box<String>> _box() async => Hive.isBoxOpen(boxName)
      ? Hive.box<String>(boxName)
      : await Hive.openBox<String>(boxName);

  Future<Resume?> load(String owner) async {
    final raw = (await _box()).get(owner);
    if (raw == null) return null;
    try {
      return Resume.fromStored(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      // Unreadable, so there is nothing to show; deleting it still works.
      return const Resume();
    }
  }

  Future<bool> has(String owner) async => (await _box()).containsKey(owner);

  /// Saves [resume] for [owner]. An empty résumé removes the entry, so the
  /// sign-out reminder is not shown for nothing.
  Future<void> save(String owner, Resume resume) async {
    final box = await _box();
    if (resume.isEmpty) {
      await box.delete(owner);
    } else {
      await box.put(owner, jsonEncode(resume.toStored()));
    }
  }

  Future<void> delete(String owner) async => (await _box()).delete(owner);

  /// A résumé started on this browser without an account, for an account
  /// that has none yet.
  Future<String?> guestOwnerWithResume() async {
    final box = await _box();
    for (final key in box.keys) {
      if (key is String && !isAccountId(key)) return key;
    }
    return null;
  }

  /// Moves the résumé of [from] to [to], replacing nothing: [to] must not
  /// have one.
  Future<bool> move(String from, String to) async {
    final box = await _box();
    final raw = box.get(from);
    if (raw == null || box.containsKey(to)) return false;
    await box.put(to, raw);
    await box.delete(from);
    return true;
  }

  /// Delete my account: removes [userId]'s résumé and any started here
  /// without an account, and keeps other accounts' (as
  /// `LocalAccountData.clear` does for everything else).
  Future<void> clearAccount(String userId) async {
    final box = await _box();
    for (final key in box.keys.toList()) {
      if (key is String && isAnotherAccount(key, userId)) continue;
      await box.delete(key);
    }
  }
}
