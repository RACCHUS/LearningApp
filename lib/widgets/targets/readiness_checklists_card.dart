import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/content/content_freshness.dart';
import '../../models/learning_target.dart';
import '../../models/readiness/readiness_checklist.dart';
import '../../providers/readiness_checklist_provider.dart';
import '../../theme/design_tokens.dart';
import '../content/freshness_label.dart';
import '../reminders/content_date_actions.dart';

/// Checklists for the step after studying, on the goal page (next-steps plan
/// NS-1, docs/ui/library.md). Suggested by goal type; the learner adds or
/// removes any. Ticks are saved on this device only and never count toward
/// readiness. Shows nothing while `learning.readiness_checklists` is off or
/// on a child's profile.
class ReadinessChecklistsCard extends ConsumerWidget {
  const ReadinessChecklistsCard({super.key, required this.targetId, required this.targetType});

  final String targetId;
  final TargetType targetType;

  static const title = 'Checklists for your next step';
  static const intro = 'What people usually need to have ready, checked against official pages. '
      'Your ticks are saved on this device only. They are for your own planning and '
      "don't change your readiness.";

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(readinessChecklistsEnabledProvider)) return const SizedBox.shrink();
    final all = ref.watch(readinessChecklistsProvider).valueOrNull ?? const [];
    final state = ref.watch(goalChecklistProvider(targetId)).valueOrNull;
    if (all.isEmpty || state == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final shown = state.shown(all, targetType);
    final shownKeys = {for (final c in shown) c.key};
    final more = [for (final c in all) if (!shownKeys.contains(c.key)) c];

    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.space3),
      child: Card(
        key: const Key('readiness-checklists-card'),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.checklist_outlined, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: DesignTokens.space2),
                  Expanded(
                    child: Text(title,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: DesignTokens.space1),
              Text(intro,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: DesignTokens.space2),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
                  child: Text('No checklists on this goal yet.',
                      key: const Key('readiness-checklists-none'), style: theme.textTheme.bodyMedium),
                ),
              for (final checklist in shown)
                _ChecklistTile(targetId: targetId, checklist: checklist, state: state),
              if (more.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('readiness-checklists-add'),
                    onPressed: () => _showAddSheet(context, ref, more),
                    icon: const Icon(Icons.add),
                    label: const Text('Add a checklist'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddSheet(BuildContext context, WidgetRef ref, List<ReadinessChecklist> more) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  DesignTokens.space4, 0, DesignTokens.space4, DesignTokens.space2),
              child: Text('Add a checklist', style: Theme.of(sheetContext).textTheme.titleMedium),
            ),
            for (final c in more)
              ListTile(
                key: Key('readiness-checklists-add-${c.key}'),
                title: Text(c.title),
                subtitle: Text(c.summary),
                onTap: () {
                  ref.read(goalChecklistProvider(targetId).notifier).add(c.key);
                  Navigator.of(sheetContext).pop();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistTile extends ConsumerWidget {
  const _ChecklistTile({required this.targetId, required this.checklist, required this.state});

  final String targetId;
  final ReadinessChecklist checklist;
  final GoalChecklistState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final done = state.tickedCount(checklist);
    final notifier = ref.read(goalChecklistProvider(targetId).notifier);
    return ExpansionTile(
      key: Key('readiness-checklist-${checklist.key}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: DesignTokens.space2),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(checklist.title, style: theme.textTheme.bodyLarge),
      subtitle: Text('$done of ${checklist.items.length} ticked',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      children: [
        Text(checklist.summary, style: theme.textTheme.bodySmall),
        ContentFreshnessLabel(kind: FreshnessItemKind.readinessChecklist, itemKey: checklist.id),
        const SizedBox(height: DesignTokens.space1),
        for (final item in checklist.items)
          CheckboxListTile(
            key: Key('readiness-item-${checklist.key}-${item.id}'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: state.isTicked(checklist.key, item.id),
            onChanged: (_) => notifier.toggle(checklist.key, item.id),
            title: Text(item.text),
            subtitle: _ItemDetails(item: item),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: Key('readiness-checklist-remove-${checklist.key}'),
            onPressed: () => notifier.remove(checklist.key),
            child: const Text('Remove from this goal'),
          ),
        ),
      ],
    );
  }
}

class _ItemDetails extends StatelessWidget {
  const _ItemDetails({required this.item});

  final ReadinessChecklistItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.onlyIf case final condition?)
          Text(condition.label, style: muted?.copyWith(fontWeight: FontWeight.w600)),
        if (item.why case final why?) Text(why, style: muted),
        if (item.dates.isNotEmpty) ContentDateActions(dates: item.dates, keyPrefix: 'checklist-item-${item.id}'),
        if (item.sources.isEmpty)
          Text('General advice', style: muted)
        else
          Wrap(
            spacing: DesignTokens.space2,
            children: [
              for (final source in item.sources)
                InkWell(
                  onTap: () => _open(context, source.url),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('Source: ${source.title}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          decoration: TextDecoration.underline,
                        )),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  static Future<void> _open(BuildContext context, String url) async {
    try {
      if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text("Couldn't open the page. The link is copied.")));
  }
}
