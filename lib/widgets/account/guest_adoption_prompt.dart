import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/daily_plan_provider.dart';
import 'package:learning_pwa/providers/dashboard_progress_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/next_action_provider.dart';
import 'package:learning_pwa/services/account/guest_progress_adoption.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:learning_pwa/services/progress_sync_service.dart';

final guestProgressAdoptionProvider = Provider<GuestProgressAdoption>((ref) {
  final hive = ref.watch(hiveServiceProvider);
  return GuestProgressAdoption(
    contexts: hive.learningContextBox,
    pointers: hive.resumePointerBox,
    progress: hive.progressBox,
  );
});

/// Brings this device's copy of the account's goals up to date. True when
/// the account's own goals are known, so a guest goal for the same thing is
/// merged into it instead of overwriting it.
final guestAdoptionAccountSyncProvider =
    Provider<Future<bool> Function(String accountId)>((ref) {
      return (accountId) async {
        final report = await ref
            .read(learningContextSyncServiceProvider)
            .sync(accountId);
        return report.succeeded && !report.skipped;
      };
    });

/// Uploads lesson records the account now owns. Best effort; the regular
/// progress sync retries.
final guestAdoptionProgressUploadProvider = Provider<Future<void> Function()>((
  ref,
) {
  return () =>
      ProgressSyncService(ref.read(hiveServiceProvider)).syncProgress();
});

/// Asks "Keep what you did as a guest?" once a real account signs in on a
/// device that holds guest work (goals, places, finished lessons). See
/// `docs/ui/learn.md` §5.1D.
class GuestAdoptionPrompt extends ConsumerStatefulWidget {
  final Widget child;
  const GuestAdoptionPrompt({super.key, required this.child});

  static const title = 'Keep what you did as a guest?';
  static const keepLabel = 'Keep it';
  static const declineLabel = 'No thanks';

  /// "CLEP College Algebra", "A and B", "A, B and 2 more".
  @visibleForTesting
  static String goalList(List<String> labels) {
    const shown = 2;
    if (labels.length <= shown) return labels.join(' and ');
    final rest = labels.length - shown;
    return '${labels.take(shown).join(', ')} and $rest more';
  }

  @visibleForTesting
  static String body(GuestWork work) {
    if (work.goals.isEmpty) {
      return 'Before you logged in, you studied on this device as a guest. '
          'Add it to your account so your progress is kept with it.';
    }
    final labels = [for (final g in work.goals) g.label];
    return 'Before you logged in, you started '
        '${goalList(labels)} on this device as a guest. '
        'Add it to your account to pick up where you left off.';
  }

  @override
  ConsumerState<GuestAdoptionPrompt> createState() =>
      _GuestAdoptionPromptState();
}

class _GuestAdoptionPromptState extends ConsumerState<GuestAdoptionPrompt> {
  final _settled = <String>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AuthState>(
      authProvider,
      (_, next) => _check(next),
      fireImmediately: true,
    );
  }

  Future<void> _check(AuthState auth) async {
    if (auth is! AuthSuccess) {
      // Signed out: work done as a guest from now on is a new question.
      _settled.clear();
      return;
    }
    if (auth.user.isAnonymous) return;
    final accountId = auth.user.id;
    if (_busy || _settled.contains(accountId)) return;
    _busy = true;
    try {
      final adoption = ref.read(guestProgressAdoptionProvider);
      if ((await adoption.pending(accountId)).isEmpty) {
        _settled.add(accountId);
        return;
      }
      // Offline or failed: ask on a later sign-in or launch, never merge
      // against an account whose goals this device has not seen.
      if (!await ref.read(guestAdoptionAccountSyncProvider)(accountId)) return;
      if (!mounted || !_stillSignedIn(accountId)) return;
      final work = await adoption.pending(accountId);
      if (work.isEmpty || !mounted) return;
      _settled.add(accountId);

      final keep = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          key: const Key('guest-adoption-dialog'),
          title: const Text(GuestAdoptionPrompt.title),
          content: Text(GuestAdoptionPrompt.body(work)),
          actions: [
            TextButton(
              key: const Key('guest-adoption-decline'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(GuestAdoptionPrompt.declineLabel),
            ),
            FilledButton(
              key: const Key('guest-adoption-keep'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(GuestAdoptionPrompt.keepLabel),
            ),
          ],
        ),
      );
      if (!_stillSignedIn(accountId)) return;
      if (keep != true) {
        await adoption.decline(accountId);
        return;
      }
      await adoption.adopt(accountId);
      if (!mounted) return;
      await ref.read(learningContextsProvider.notifier).load();
      unawaited(_uploadProgress());
      ref
        ..invalidate(nextActionProvider)
        ..invalidate(dailyPlanProvider)
        ..invalidate(dashboardProgressProvider);
    } catch (e, stack) {
      debugPrint('⚠️ Guest progress adoption failed: $e\n$stack');
    } finally {
      _busy = false;
    }
  }

  bool _stillSignedIn(String accountId) {
    final auth = ref.read(authProvider);
    return auth is AuthSuccess && auth.user.id == accountId;
  }

  Future<void> _uploadProgress() async {
    try {
      await ref.read(guestAdoptionProgressUploadProvider)();
    } catch (e) {
      debugPrint('Adopted lesson records saved locally; sync pending: $e');
    }
    if (mounted) ref.invalidate(dashboardProgressProvider);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
