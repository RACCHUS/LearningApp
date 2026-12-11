import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/put_to_use/learned_item.dart';
import '../../models/put_to_use/put_to_use_texts.dart';
import '../../models/resume/resume.dart';
import '../../models/reminders/date_tools_texts.dart';
import '../../providers/date_tools_provider.dart';
import '../../providers/deadline_reminders_provider.dart';
import '../../providers/put_it_to_use_provider.dart';
import '../../providers/resume_provider.dart';
import '../../theme/design_tokens.dart';
import '../reminders/deadline_reminders_section.dart';

/// "What I've learned" (`learning.learned_items`, next steps plan NS-10):
/// what the learner says they learned, here or elsewhere. Kept in the
/// account when signed in, in this browser for guests. Self-report only:
/// it never counts toward readiness. Shows nothing while the switch is off.
class LearnedItemsCard extends ConsumerWidget {
  const LearnedItemsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(learnedItemsEnabledProvider)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final async = ref.watch(learnedItemsProvider);
    final account = ref.watch(learnedItemsUseAccountProvider);
    final leftInBrowser =
        ref.watch(learnedItemsLeftInBrowserProvider).valueOrNull ?? 0;
    final items = async.valueOrNull ?? const <LearnedItem>[];
    final resumeOn = ref.watch(resumeBuilderEnabledProvider);

    return Card(
      key: const Key('learned-items-card'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: DesignTokens.space3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.workspace_premium_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: DesignTokens.space2),
                Expanded(
                  child: Text(
                    PutToUseTexts.learnedTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DesignTokens.space1),
            Text(
              PutToUseTexts.learnedIntro,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: DesignTokens.space1),
            Text(
              account
                  ? PutToUseTexts.learnedSavedAccount
                  : PutToUseTexts.learnedSavedBrowser,
              key: const Key('learned-items-where'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (leftInBrowser > 0)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(PutToUseTexts.learnedMoveBody(leftInBrowser)),
                    ),
                    TextButton(
                      key: const Key('learned-items-move'),
                      onPressed: () => _run(
                        context,
                        () => ref
                            .read(learnedItemsProvider.notifier)
                            .moveFromBrowser(),
                      ),
                      child: const Text(PutToUseTexts.learnedMove),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: DesignTokens.space2),
            if (async.isLoading && items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(DesignTokens.space2),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items.isEmpty)
              Text(
                PutToUseTexts.learnedEmpty,
                key: const Key('learned-items-empty'),
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final item in items)
                ListTile(
                  key: Key('learned-item-${item.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.title),
                  subtitle: Text(item.summary),
                  trailing: _ItemMenu(item: item, resumeOn: resumeOn),
                ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('learned-items-add'),
                onPressed: () => showLearnedItemSheet(context, ref),
                icon: const Icon(Icons.add),
                label: const Text(PutToUseTexts.learnedAdd),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line on Progress (docs/ui/progress.md): "What I've learned" and how
/// many, opening Put it to use. Hidden while the switch is off.
class LearnedItemsProgressLine extends ConsumerWidget {
  const LearnedItemsProgressLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(learnedItemsEnabledProvider)) return const SizedBox.shrink();
    final n = ref.watch(learnedItemsProvider).valueOrNull?.length ?? 0;
    return Card(
      key: const Key('progress-learned-items'),
      margin: const EdgeInsets.only(bottom: DesignTokens.space3),
      child: ListTile(
        leading: const Icon(Icons.workspace_premium_outlined),
        title: const Text(PutToUseTexts.learnedTitle),
        subtitle: Text(PutToUseTexts.progressLine(n)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/put-it-to-use'),
      ),
    );
  }
}

Future<void> _run(
  BuildContext context,
  Future<Object?> Function() action, {
  String? done,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
  } catch (e) {
    final limit = '$e'.contains('item_limit');
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          limit ? PutToUseTexts.learnedLimit : PutToUseTexts.learnedFailed,
        ),
      ),
    );
  }
}

class _ItemMenu extends ConsumerWidget {
  const _ItemMenu({required this.item, required this.resumeOn});

  final LearnedItem item;
  final bool resumeOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final renew = (item.kind == LearnedKind.licence || item.kind == LearnedKind.certificate) &&
        ref.watch(dateToolsEnabledProvider) &&
        ref.watch(deadlineRemindersEnabledProvider);
    return MenuAnchor(
      builder: (context, controller, _) => IconButton(
        key: Key('learned-item-menu-${item.id}'),
        tooltip: 'Options for ${item.title}',
        icon: const Icon(Icons.more_vert),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: [
        MenuItemButton(
          key: Key('learned-item-edit-${item.id}'),
          onPressed: () => showLearnedItemSheet(context, ref, existing: item),
          child: const Text(PutToUseTexts.learnedEdit),
        ),
        if (resumeOn)
          MenuItemButton(
            key: Key('learned-item-resume-${item.id}'),
            onPressed: () => _addToResume(context, ref, item),
            child: const Text(PutToUseTexts.learnedAddToResume),
          ),
        if (renew)
          MenuItemButton(
            key: Key('learned-item-renew-${item.id}'),
            onPressed: () => showDeadlineReminderDialog(
              context,
              ref,
              title: DateToolsTexts.renewPrefill(item.title),
              dueOn: renewalGuess(item.finishedOn, DateTime.now()),
              days: const [90, 30],
              repeatMonths: 24,
            ),
            child: const Text(DateToolsTexts.renewTitle),
          ),
        MenuItemButton(
          key: Key('learned-item-delete-${item.id}'),
          onPressed: () => _confirmDelete(context, ref, item),
          child: const Text(PutToUseTexts.learnedDelete),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    LearnedItem item,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(PutToUseTexts.learnedDeleteAsk),
        content: Text(item.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text(PutToUseTexts.learnedCancel),
          ),
          FilledButton(
            key: const Key('learned-item-delete-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text(PutToUseTexts.learnedDelete),
          ),
        ],
      ),
    );
    if (yes == true && context.mounted) {
      await _run(
        context,
        () => ref.read(learnedItemsProvider.notifier).delete(item.id),
      );
    }
  }
}

/// Puts [item] on the résumé kept in this browser: a degree or course under
/// Education, anything else under Certifications and licences. The learner
/// edits it there. Nothing is added twice.
Future<void> _addToResume(
  BuildContext context,
  WidgetRef ref,
  LearnedItem item,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final store = ref.read(resumeStoreProvider);
  final owner = ref.read(resumeOwnerProvider);
  final date = item.finishedOn == null
      ? ''
      : '${item.finishedOn!.year}-${item.finishedOn!.month.toString().padLeft(2, '0')}';
  try {
    final resume = await store.load(owner) ?? const Resume();
    Resume? next;
    if (item.kind.isEducation) {
      final entry = ResumeEducation(
        institution: item.place,
        credential: item.title,
        endDate: date,
      );
      if (!resume.education.contains(entry)) {
        next = resume.copyWith(
          education: [...resume.education.where((e) => !e.isEmpty), entry],
        );
      }
    } else {
      final entry = ResumeCertification(
        name: item.title,
        issuer: item.place,
        date: date,
      );
      if (!resume.certifications.contains(entry)) {
        next = resume.copyWith(
          certifications: [
            ...resume.certifications.where((c) => !c.isEmpty),
            entry,
          ],
        );
      }
    }
    if (next == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text(PutToUseTexts.learnedAlreadyOnResume)),
      );
      return;
    }
    await store.save(owner, next);
    ref.read(resumeRevisionProvider.notifier).state++;
    messenger.showSnackBar(
      const SnackBar(content: Text(PutToUseTexts.learnedAddedToResume)),
    );
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text(PutToUseTexts.learnedFailed)),
    );
  }
}

/// Add (no [existing]) or edit an item.
Future<void> showLearnedItemSheet(
  BuildContext context,
  WidgetRef ref, {
  LearnedItem? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: _LearnedItemForm(existing: existing),
    ),
  );
}

class _LearnedItemForm extends ConsumerStatefulWidget {
  const _LearnedItemForm({this.existing});

  final LearnedItem? existing;

  @override
  ConsumerState<_LearnedItemForm> createState() => _LearnedItemFormState();
}

class _LearnedItemFormState extends ConsumerState<_LearnedItemForm> {
  late final TextEditingController _title = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _place = TextEditingController(
    text: widget.existing?.place ?? '',
  );
  late LearnedKind _kind = widget.existing?.kind ?? LearnedKind.certificate;
  late LearnedStatus _status =
      widget.existing?.status ?? LearnedStatus.finished;
  late int? _year = widget.existing?.finishedOn?.year;
  late int? _month = widget.existing?.finishedOn?.month;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().length >= 2;

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    final item = LearnedItem(
      id: widget.existing?.id ?? '',
      title: _title.text.trim(),
      kind: _kind,
      place: _place.text.trim(),
      finishedOn: _year == null ? null : DateTime(_year!, _month ?? 1),
      status: _status,
    );
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(learnedItemsProvider.notifier).save(item);
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '$e'.contains('item_limit')
                ? PutToUseTexts.learnedLimit
                : PutToUseTexts.learnedFailed,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thisYear = DateTime.now().year;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          DesignTokens.space4,
          0,
          DesignTokens.space4,
          DesignTokens.space4,
        ),
        child: Column(
          key: const Key('learned-item-form'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              PutToUseTexts.learnedTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: DesignTokens.space3),
            TextField(
              key: const Key('learned-item-title'),
              controller: _title,
              maxLength: LearnedItem.maxTitleLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: PutToUseTexts.learnedTitleLabel,
                hintText: PutToUseTexts.learnedTitleHint,
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: DesignTokens.space2),
            Text(
              PutToUseTexts.learnedKindLabel,
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: DesignTokens.space1),
            Wrap(
              spacing: DesignTokens.space2,
              runSpacing: DesignTokens.space1,
              children: [
                for (final k in LearnedKind.values)
                  // One of a group: announced as a radio button, not a checkbox.
                  Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: _kind == k,
                    label: k.label,
                    onTap: () => setState(() => _kind = k),
                    excludeSemantics: true,
                    child: ChoiceChip(
                      key: Key('learned-item-kind-${k.wire}'),
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: DesignTokens.space3),
            TextField(
              key: const Key('learned-item-place'),
              controller: _place,
              maxLength: LearnedItem.maxPlaceLength,
              decoration: const InputDecoration(
                labelText: PutToUseTexts.learnedPlaceLabel,
                hintText: PutToUseTexts.learnedPlaceHint,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: DesignTokens.space2),
            Text(
              PutToUseTexts.learnedStatusLabel,
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: DesignTokens.space1),
            Wrap(
              spacing: DesignTokens.space2,
              children: [
                for (final s in LearnedStatus.values)
                  // One of a group: announced as a radio button, not a checkbox.
                  Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: _status == s,
                    label: s.label,
                    onTap: () => setState(() => _status = s),
                    excludeSemantics: true,
                    child: ChoiceChip(
                      key: Key('learned-item-status-${s.wire}'),
                      label: Text(s.label),
                      selected: _status == s,
                      onSelected: (_) => setState(() => _status = s),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: DesignTokens.space3),
            Text(
              PutToUseTexts.learnedWhenLabel,
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: DesignTokens.space1),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const Key('learned-item-month'),
                    initialValue: _month,
                    decoration: const InputDecoration(
                      labelText: 'Month',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('—'),
                      ),
                      for (var m = 1; m <= 12; m++)
                        DropdownMenuItem<int?>(
                          value: m,
                          child: Text(months[m - 1]),
                        ),
                    ],
                    onChanged: (v) => setState(() => _month = v),
                  ),
                ),
                const SizedBox(width: DesignTokens.space2),
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const Key('learned-item-year'),
                    initialValue: _year,
                    decoration: const InputDecoration(
                      labelText: 'Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('—'),
                      ),
                      for (var y = thisYear + 1; y >= 1950; y--)
                        DropdownMenuItem<int?>(value: y, child: Text('$y')),
                    ],
                    onChanged: (v) => setState(() => _year = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DesignTokens.space4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(PutToUseTexts.learnedCancel),
                ),
                const SizedBox(width: DesignTokens.space2),
                FilledButton(
                  key: const Key('learned-item-save'),
                  onPressed: _valid && !_saving ? _save : null,
                  child: const Text(PutToUseTexts.learnedSave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A first guess at the next renewal: two years after it was earned, moved on
/// in two-year steps until it is ahead. Null when unknown; the learner picks.
DateTime? renewalGuess(DateTime? earned, DateTime now) {
  if (earned == null) return null;
  final today = DateTime(now.year, now.month, now.day);
  var next = DateTime(earned.year + 2, earned.month, earned.day);
  while (next.isBefore(today)) {
    next = DateTime(next.year + 2, next.month, next.day);
  }
  return next.difference(today).inDays > 1095 ? null : next;
}
