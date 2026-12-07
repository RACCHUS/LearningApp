import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/widgets/content/freshness_report_back.dart';

/// Settings → Things you reported.
class FreshnessReportsScreen extends ConsumerStatefulWidget {
  const FreshnessReportsScreen({super.key});

  @override
  ConsumerState<FreshnessReportsScreen> createState() =>
      _FreshnessReportsScreenState();
}

class _FreshnessReportsScreenState
    extends ConsumerState<FreshnessReportsScreen> {
  final _marked = <String>{};

  /// Answers seen here are not announced again.
  void _markTold(List<MyFreshnessReport> list) {
    final keys = [
      for (final r in list)
        if (r.answered && _marked.add(r.tellKey)) r.tellKey,
    ];
    if (keys.isNotEmpty) ref.read(freshnessReportStoreProvider).markTold(keys);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reports = ref.watch(myFreshnessReportsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Things you reported')),
      body: reports.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Your reports could not be loaded. Please try again later.',
          ),
        ),
        data: (list) {
          _markTold(list);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'When you say a fact looks out of date, it goes on a list to be checked against the official source. '
                'Here is what happened. Without an account, this shows reports sent from this browser.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (list.isEmpty)
                const Text(
                  'You have not reported anything yet.',
                  key: Key('freshness-reports-empty'),
                )
              else
                for (final r in list)
                  Card(
                    key: Key('freshness-report-${r.id}'),
                    child: ListTile(
                      title: Text(r.label),
                      subtitle: Text(
                        [
                          'Reported ${freshnessReportDay(r.reportedAt)}${r.reason == null ? '' : ': ${r.reason!.label.toLowerCase()}'}',
                          freshnessReportAnswer(r),
                        ].join('\n'),
                      ),
                      isThreeLine: true,
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
