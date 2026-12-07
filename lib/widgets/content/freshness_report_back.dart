import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';

/// Telling people what happened to what they reported (freshness FR-6, plan
/// Part 4 step 6; rules in docs/ui/visual/freshness-labels.md).

const freshnessReportsRoute = '/settings/content-reports';

String freshnessReportDay(DateTime d) => DateFormat('d MMM y').format(d);

/// Who looked, in the same words as the label: an AI check is never
/// presented as a person's.
String? freshnessReportChecker(MyFreshnessReport r) => switch (r.checkerKind) {
  'ai' => 'an AI assistant',
  'automatic' => 'an automatic comparison',
  'person' => 'a person',
  _ => null,
};

/// "Checked: still correct, 9 Dec 2026, by an AI assistant."
String freshnessReportAnswer(MyFreshnessReport r) {
  if (!r.answered) return '${r.result.headline}.';
  final who = freshnessReportChecker(r);
  final parts = [
    r.result.headline,
    if (r.resultAt != null) freshnessReportDay(r.resultAt!),
    if (who != null) 'by $who',
  ];
  final line = '${parts.join(', ')}.';
  return switch (r.result) {
    FreshnessReportResult.changed =>
      '$line The page now shows the corrected version.',
    FreshnessReportResult.couldNotConfirm =>
      '$line It stays on the list to be checked again.',
    _ => line,
  };
}

/// The one-time message for answers not told yet, or null.
@visibleForTesting
String? freshnessReportBackMessage(List<MyFreshnessReport> fresh) {
  if (fresh.isEmpty) return null;
  if (fresh.length == 1) {
    final r = fresh.single;
    return 'You reported "${r.label}". ${r.result.headline}.';
  }
  return '${fresh.length} things you reported have been looked at.';
}

/// Says once, on opening the app, that something reported from this device
/// has an answer. Asks only when this device has sent a report and the
/// switch is on, so learners who never reported cost nothing.
class FreshnessReportBack extends ConsumerStatefulWidget {
  const FreshnessReportBack({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FreshnessReportBack> createState() =>
      _FreshnessReportBackState();
}

class _FreshnessReportBackState extends ConsumerState<FreshnessReportBack> {
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<bool>(contentFreshnessReportsEnabledProvider, (_, on) {
      if (on) _check();
    }, fireImmediately: true);
  }

  Future<void> _check() async {
    if (_asked) return;
    _asked = true;
    try {
      final store = ref.read(freshnessReportStoreProvider);
      final ids = await store.ids();
      if (ids.isEmpty) return;
      final reports = await ref
          .read(contentFreshnessServiceProvider)
          .myReports(ids);
      final told = await store.told();
      final fresh = [
        for (final r in reports)
          if (r.answered && !told.contains(r.tellKey)) r,
      ];
      final message = freshnessReportBackMessage(fresh);
      if (message == null || !mounted) return;
      await store.markTold(fresh.map((r) => r.tellKey));
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          key: const Key('freshness-report-back'),
          duration: const Duration(seconds: 10),
          content: Text(message),
          action: SnackBarAction(
            label: 'See',
            onPressed: () => context.push(freshnessReportsRoute),
          ),
        ),
      );
    } catch (_) {
      // Best effort: the list in Settings still shows every answer.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// In the details sheet: "You reported this on 7 Dec 2026. Checked: still
/// correct, …". Nothing when the learner has not reported this item.
class FreshnessYourReportLine extends ConsumerWidget {
  const FreshnessYourReportLine({super.key, required this.target});

  final FreshnessReportTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports =
        ref.watch(myFreshnessReportsProvider).valueOrNull ?? const [];
    final mine = reports.where((r) => r.isAbout(target)).firstOrNull;
    if (mine == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      key: const Key('freshness-your-report'),
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'You reported this on ${freshnessReportDay(mine.reportedAt)}. ${freshnessReportAnswer(mine)}',
        style: theme.textTheme.bodyMedium,
      ),
    );
  }
}
