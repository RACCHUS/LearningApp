import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/widgets/goal_finder/ask_us_to_add_this.dart';

/// Says once, on opening the app, that something a signed-in learner asked
/// for is here now (figure-it-out plan §5.4, the FR-6 pattern). Asks only
/// when the switch is on, the learner is signed in, and this browser sent
/// a request, so everyone else costs nothing.
class GoalRequestReportBack extends ConsumerStatefulWidget {
  const GoalRequestReportBack({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GoalRequestReportBack> createState() =>
      _GoalRequestReportBackState();
}

class _GoalRequestReportBackState extends ConsumerState<GoalRequestReportBack> {
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<bool>(
      goalFinderRequestsEnabledProvider,
      (_, _) => _check(),
      fireImmediately: true,
    );
    ref.listenManual<bool>(
      goalRequestHearsBackProvider,
      (_, _) => _check(),
      fireImmediately: true,
    );
  }

  Future<void> _check() async {
    if (_asked ||
        !ref.read(goalFinderRequestsEnabledProvider) ||
        !ref.read(goalRequestHearsBackProvider)) {
      return;
    }
    _asked = true;
    try {
      final store = ref.read(goalRequestStoreProvider);
      if ((await store.asked()).isEmpty) return;
      final mine = await ref.read(goalRequestServiceProvider).mine();
      final told = await store.told();
      final fresh = [
        for (final r in mine)
          if (r.status == GoalRequestStatus.made && !told.contains(r.tellKey))
            r,
      ];
      final message = goalRequestReportBackMessage(fresh);
      if (message == null || !mounted) return;
      await store.markTold(fresh.map((r) => r.tellKey));
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          key: const Key('goal-request-report-back'),
          duration: const Duration(seconds: 10),
          content: Text(message),
          action: SnackBarAction(
            label: 'See',
            onPressed: () => context.push(goalRequestsRoute),
          ),
        ),
      );
    } catch (_) {
      // Best effort: Things you asked for still shows every answer.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
