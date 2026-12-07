import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

/// What people suggested to me, open ones and ones done in the last 30 days.
final myAssignmentsProvider =
    FutureProvider.autoDispose<List<PeopleAssignment>>((ref) async {
  if (!ref.watch(peopleFeatureEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return const [];
  }
  return ref.read(peopleServiceProvider).loadMyAssignments();
});

String _itemRoute(PeopleItem i) => switch (i.kind) {
      'target' => '/target/${i.id}',
      'course' => '/course/${i.id}/outline',
      _ => '/lesson/${i.id}',
    };

/// The learner's side (MM-5): suggestions and notes from the people they
/// share with, named by those people. Never the word "manager".
class ForMeSection extends ConsumerStatefulWidget {
  const ForMeSection({super.key, required this.notes});

  final List<PeopleNote> notes;

  @override
  ConsumerState<ForMeSection> createState() => _ForMeSectionState();
}

class _ForMeSectionState extends ConsumerState<ForMeSection> {
  final _markedSeen = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
  }

  @override
  void didUpdateWidget(ForMeSection old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
  }

  /// Notes shown here count as seen, so the writer knows they arrived.
  Future<void> _markSeen() async {
    final ids = [
      for (final n in widget.notes)
        if (!n.seen && !_markedSeen.contains(n.id)) n.id,
    ];
    if (ids.isEmpty || !mounted) return;
    _markedSeen.addAll(ids);
    try {
      await ref.read(peopleServiceProvider).markNotesSeen(ids);
    } catch (_) {
      // Seen marks are a courtesy; the note is still shown.
    }
  }

  Future<void> _setDone(PeopleAssignment a, bool done) async {
    try {
      await ref
          .read(peopleServiceProvider)
          .markAssignmentDone(a.id, done: done);
      ref.invalidate(myAssignmentsProvider);
      ref.invalidate(learnSuggestionsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(peopleProblemText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final assignments =
        ref.watch(myAssignmentsProvider).valueOrNull ?? const [];
    final notes = widget.notes;
    if (assignments.isEmpty && notes.isEmpty) return const SizedBox.shrink();
    final date = MaterialLocalizations.of(context).formatMediumDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (assignments.isNotEmpty) ...[
          Text('Suggestions for you', style: theme.textTheme.titleMedium),
          const SizedBox(height: DesignTokens.space1),
          Text(
            'Ideas from people you share with. You choose what to study.',
            style: theme.textTheme.bodySmall,
          ),
          Card(
            key: const ValueKey('people-suggestions-for-me'),
            child: Column(
              children: [
                for (final a in assignments)
                  ListTile(
                    key: ValueKey('people-suggestion-${a.id}'),
                    title: Text(a.item.title),
                    subtitle: Text([
                      'From ${a.fromName}',
                      if (a.dueOn != null) 'for ${date(a.dueOn!)}',
                      if (a.note != null && a.note!.isNotEmpty) a.note!,
                    ].join(' · ')),
                    onTap: () => context.push(_itemRoute(a.item)),
                    trailing: a.isDone
                        ? TextButton(
                            onPressed: () => _setDone(a, false),
                            child: const Text('Not done'),
                          )
                        : TextButton(
                            key: ValueKey('people-suggestion-done-${a.id}'),
                            onPressed: () => _setDone(a, true),
                            child: const Text('Mark done'),
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DesignTokens.space4),
        ],
        if (notes.isNotEmpty) ...[
          Text('Notes for you', style: theme.textTheme.titleMedium),
          Card(
            key: const ValueKey('people-notes-for-me'),
            child: Column(
              children: [
                for (final n in notes)
                  ListTile(
                    title: Text(n.body),
                    subtitle: Text([
                      'From ${n.fromName}',
                      if (n.createdAt != null) date(n.createdAt!.toLocal()),
                    ].join(' · ')),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DesignTokens.space4),
        ],
      ],
    );
  }
}
