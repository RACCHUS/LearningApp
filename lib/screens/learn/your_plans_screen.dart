import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/saved_plan.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/goal_finder/pending_hand_off_note.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// Your plans (figure-it-out plan §14, FIO-3): the plans saved from Help me
/// figure it out, kept on this device only. Open one to see it and tick its
/// steps, rename it, or delete it. Library while `learning.goal_finder` is
/// off.
class YourPlansScreen extends ConsumerWidget {
  const YourPlansScreen({super.key});

  static const deviceNote =
      'Kept on this device only. Anyone who uses this browser can see them.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(goalFinderEnabledProvider);
    final plansAsync = ref.watch(savedPlansProvider);
    final theme = Theme.of(context);

    final Widget body;
    if (!on) {
      body = _Empty(
        text: 'Your plans are not available right now.',
        action: TextButton(
          onPressed: () => context.go('/library'),
          child: const Text('Browse Library →'),
        ),
      );
    } else if (plansAsync.isLoading) {
      body = const Padding(
        padding: EdgeInsets.all(DesignTokens.space5),
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      final plans = plansAsync.valueOrNull ?? const <SavedPlan>[];
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            deviceNote,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: DesignTokens.space3),
          if (plans.isEmpty)
            _Empty(
              text: 'No plans yet. Answer a few questions and save the plan.',
              action: FilledButton(
                key: const Key('your-plans-start'),
                onPressed: () => context.push('/figure-it-out'),
                child: const Text('Help me figure it out'),
              ),
            )
          else ...[
            for (final plan in plans) _PlanRow(plan: plan),
            const SizedBox(height: DesignTokens.space3),
            OutlinedButton.icon(
              key: const Key('your-plans-new'),
              onPressed: () => context.push('/figure-it-out'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Help me choose something else'),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        // Opened from a link or after a reload there is nothing to pop:
        // Back goes to Library, where Your plans lives.
        leading: BackButton(
          key: const Key('your-plans-back'),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/library'),
        ),
        title: const Text('Your plans'),
        actions: const [HelpAction()],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(DesignTokens.space4),
              children: [body],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanRow extends ConsumerWidget {
  const _PlanRow({required this.plan});

  final SavedPlan plan;

  String get _progress {
    final total = plan.steps.length;
    if (total == 0) return 'No steps yet';
    return '${plan.doneCount} of $total steps done';
  }

  void _changed(WidgetRef ref) =>
      ref.read(savedPlansRevisionProvider.notifier).state++;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: plan.name),
    );
    final trimmed = name?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed == plan.name) return;
    await ref.read(savedPlanStoreProvider).save(plan.copyWith(name: trimmed));
    _changed(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this plan?'),
        content: Text('"${plan.name}" will be removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('your-plans-delete-yes'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await ref.read(savedPlanStoreProvider).delete(plan.id);
    _changed(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = MaterialLocalizations.of(context);
    return Card(
      key: Key('your-plans-row-${plan.id}'),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: Text(plan.name.isEmpty ? plan.aim : plan.name),
            subtitle: Text(
              '$_progress · Last changed ${l.formatMediumDate(plan.savedAt)}',
            ),
            onTap: () => context.push(
              Uri(
                path: '/figure-it-out',
                queryParameters: {'plan': plan.id},
              ).toString(),
            ),
            trailing: PopupMenuButton<String>(
              key: Key('your-plans-menu-${plan.id}'),
              tooltip: 'Plan options',
              onSelected: (v) =>
                  v == 'rename' ? _rename(context, ref) : _delete(context, ref),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ),
          // A trip out from this plan, not yet back (plan §4.3, FIO-4).
          PendingHandOffNote(planId: plan.id, compact: true),
        ],
      ),
    );
  }
}

/// Owns its text box, which lives until the dialog has closed.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename this plan'),
    content: TextField(
      key: const Key('your-plans-rename-field'),
      controller: _controller,
      autofocus: true,
      maxLength: 80,
      decoration: const InputDecoration(labelText: 'Name'),
      onSubmitted: (v) => Navigator.of(context).pop(v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('your-plans-rename-save'),
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.action});

  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: DesignTokens.space4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, textAlign: TextAlign.center),
        const SizedBox(height: DesignTokens.space3),
        Center(child: action),
      ],
    ),
  );
}
