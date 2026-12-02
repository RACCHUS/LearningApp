import 'package:flutter/foundation.dart';
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/study_reminder_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AccountDeletionProblem {
  /// A registered account has to sign in again first. Nothing was deleted.
  recentSignInRequired,

  /// This session is no longer valid. Nothing was deleted.
  sessionEnded,

  /// Excel practice files have to be removed by the operator first. Nothing
  /// was deleted.
  storedFilesRemain,

  /// The feature is switched off. Nothing was deleted.
  unavailable,

  /// The server refused or rolled back. Nothing was deleted.
  failed,

  /// No answer arrived, so the account may or may not be gone. Trying again
  /// is safe: an account that is already gone counts as deleted.
  unconfirmed,
}

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.problem);

  final AccountDeletionProblem problem;

  @override
  String toString() => 'AccountDeletionException(${problem.name})';
}

/// Deletes the signed-in person's own account (`delete_my_account`, migration
/// `20261202050000`) and then what this device holds for it. The server
/// decides everything: which account, whether the feature is on and whether
/// the sign-in is recent enough.
class AccountDeletionService {
  const AccountDeletionService({
    required this.client,
    required this.localData,
    this.push = const WebPushClient(),
  });

  final SupabaseClient client;
  final LocalAccountData localData;
  final WebPushClient push;

  /// The word a person types. The server checks the same word.
  static const confirmationWord = 'DELETE';

  /// Returns whether this device was cleared as well. Throws
  /// [AccountDeletionException] when the account was not deleted, or when that
  /// is not known.
  Future<bool> deleteMyAccount({required String confirmation}) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw const AccountDeletionException(AccountDeletionProblem.sessionEnded);
    }
    try {
      await client.rpc(
        'delete_my_account',
        params: {'p_confirmation': confirmation},
      );
    } on PostgrestException catch (error) {
      final problem = problemFor(error);
      if (problem != null) throw AccountDeletionException(problem);
    } catch (_) {
      throw const AccountDeletionException(AccountDeletionProblem.unconfirmed);
    }

    // The account is gone. Nothing below may look like a failed deletion.
    try {
      await client.auth.signOut();
    } catch (error) {
      debugPrint('Sign-out after account deletion: $error');
    }
    await push.unsubscribe();
    return clearDevice(userId);
  }

  Future<bool> clearDevice(String userId) async {
    try {
      await localData.clear(userId);
      return true;
    } catch (error) {
      debugPrint('Local data not cleared after account deletion: $error');
      return false;
    }
  }

  /// Null when the account is already gone.
  @visibleForTesting
  static AccountDeletionProblem? problemFor(PostgrestException error) {
    switch (error.message) {
      case 'account_not_found':
        return null;
      case 'recent_sign_in_required':
        return AccountDeletionProblem.recentSignInRequired;
      case 'session_ended':
      case 'not_signed_in':
        return AccountDeletionProblem.sessionEnded;
      case 'stored_files_remain':
        return AccountDeletionProblem.storedFilesRemain;
      case 'feature_disabled':
        return AccountDeletionProblem.unavailable;
    }
    // A database or API error code means the transaction did not commit. A
    // bare HTTP status (a gateway timeout, for example) says nothing.
    return RegExp(r'^([0-9A-Z]{5}|PGRST\w+)$').hasMatch(error.code ?? '')
        ? AccountDeletionProblem.failed
        : AccountDeletionProblem.unconfirmed;
  }
}
