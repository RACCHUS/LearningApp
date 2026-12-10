import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/pathways/federal_jobs.dart';
import '../../models/pathways/pathway_texts.dart';
import '../../providers/federal_jobs_provider.dart';
import '../../theme/design_tokens.dart';

/// Occupation page → **Federal jobs** (next steps NS-8, `content.federal_jobs`).
/// Up to five open USAJOBS postings for this career, each opening on
/// usajobs.gov, and always a link to the full search there. Hidden while off.
class FederalJobsSection extends ConsumerWidget {
  const FederalJobsSection({super.key, required this.keyword});

  /// The career name sent to USAJOBS (the occupation's title).
  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(federalJobsEnabledProvider)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final answer = ref.watch(federalJobsProvider(keyword));

    Future<void> open(String link) async {
      try {
        if (await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
      await Clipboard.setData(ClipboardData(text: link));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(PathwayTexts.linkCopied)));
      }
    }

    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final value = answer.valueOrNull;
    final searchUrl = value?.searchUrl ?? FederalJobsAnswer.searchUrlFor(keyword);
    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.space5),
      child: Column(
        key: const Key('federal-jobs'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(FederalJobsTexts.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: DesignTokens.space1),
          Text(FederalJobsTexts.note, style: theme.textTheme.bodySmall),
          const SizedBox(height: DesignTokens.space2),
          if (answer.isLoading)
            const Padding(
              padding: EdgeInsets.all(DesignTokens.space2),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (value == null || value.problem != null)
            Text(FederalJobsTexts.unavailable, key: const Key('federal-jobs-unavailable'), style: muted)
          else if (value.jobs.isEmpty)
            Text(FederalJobsTexts.none, key: const Key('federal-jobs-none'), style: muted)
          else ...[
            for (final (i, job) in value.jobs.indexed)
              Card(
                child: ListTile(
                  key: Key('federal-job-$i'),
                  title: Text(job.title),
                  subtitle: Text([
                    if (job.organization.isNotEmpty) job.organization,
                    if (job.location.isNotEmpty) job.location,
                    if (job.closesOn != null) FederalJobsTexts.closes(job.closesOn!),
                  ].join('\n')),
                  isThreeLine: true,
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => open(job.url),
                ),
              ),
            if (FederalJobsTexts.count(value.jobs.length, value.total).isNotEmpty)
              Text(FederalJobsTexts.count(value.jobs.length, value.total), style: muted),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('federal-jobs-see-all'),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text(FederalJobsTexts.seeAll),
              onPressed: () => open(searchUrl),
            ),
          ),
        ],
      ),
    );
  }
}
