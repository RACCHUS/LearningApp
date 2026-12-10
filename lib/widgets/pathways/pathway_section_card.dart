import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/content/content_freshness.dart';
import '../../models/pathways/pathway_directory.dart';
import '../../models/pathways/pathway_texts.dart';
import '../../theme/design_tokens.dart';
import '../content/freshness_label.dart';
import '../reminders/content_date_actions.dart';

/// One directory section: its entries with their official links and the
/// section's freshness label (with the report button). The FTC scam rules
/// are set apart.
class PathwaySectionCard extends StatelessWidget {
  const PathwaySectionCard({super.key, required this.section});

  final PathwaySection section;

  Future<void> _open(BuildContext context, String link) async {
    try {
      if (await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(PathwayTexts.linkCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scam = section.isScamRules;
    return Card(
      key: Key('pathway-section-${section.key}'),
      color: scam ? theme.colorScheme.errorContainer : null,
      margin: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              if (scam) ...[
                Icon(Icons.warning_amber_rounded, color: theme.colorScheme.onErrorContainer),
                const SizedBox(width: DesignTokens.space2),
              ],
              Expanded(
                child: Text(section.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold, color: scam ? theme.colorScheme.onErrorContainer : null)),
              ),
            ]),
            const SizedBox(height: DesignTokens.space1),
            Text(section.summary,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scam ? theme.colorScheme.onErrorContainer : null)),
            for (final e in section.entries)
              Padding(
                key: Key('pathway-entry-${section.key}-${e.id}'),
                padding: const EdgeInsets.only(top: DesignTokens.space3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600, color: scam ? theme.colorScheme.onErrorContainer : null)),
                    Text(e.text,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scam ? theme.colorScheme.onErrorContainer : null)),
                    if (e.linkUrl != null)
                      TextButton.icon(
                        key: Key('pathway-link-${section.key}-${e.id}'),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: Text(e.linkTitle ?? PathwayTexts.officialPage),
                        onPressed: () => _open(context, e.linkUrl!),
                      ),
                    if (e.fallback != null)
                      Text(e.fallback!,
                          key: Key('pathway-fallback-${section.key}-${e.id}'),
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: scam ? theme.colorScheme.onErrorContainer : theme.colorScheme.onSurfaceVariant)),
                    if (e.dates.isNotEmpty)
                      ContentDateActions(dates: e.dates, keyPrefix: 'pathway-${section.key}-${e.id}'),
                  ],
                ),
              ),
            const SizedBox(height: DesignTokens.space2),
            ContentFreshnessLabel(kind: FreshnessItemKind.pathwaySection, itemKey: section.id),
          ],
        ),
      ),
    );
  }
}
