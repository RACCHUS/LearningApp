import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/models/people/people_reply_models.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';
import 'package:learning_pwa/widgets/people/reply_widgets.dart';
import 'package:learning_pwa/widgets/people/suggest_dialogs.dart';

typedef SummaryKey = ({String groupId, String learnerId});

final learnerSummaryProvider =
    FutureProvider.autoDispose.family<LearnerSummary, SummaryKey>((ref, k) {
  return ref.read(peopleServiceProvider).loadSummary(k.groupId, k.learnerId);
});

/// Manager mode for one person (owner decision 10): activity, their
/// suggestions and where each stands, and the concepts they keep missing,
/// with the questions on tap. Never answers, never live.
class PersonSummaryScreen extends ConsumerWidget {
  const PersonSummaryScreen({
    super.key,
    required this.groupId,
    required this.learnerId,
  });

  final String groupId;
  final String learnerId;

  SummaryKey get _key => (groupId: groupId, learnerId: learnerId);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(peopleFeatureEnabledProvider);
    final hasAccount = ref.watch(peopleAccountReadyProvider);
    final switchesPending = ref.watch(siteFeatureSnapshotPendingProvider);
    final summary =
        enabled && hasAccount ? ref.watch(learnerSummaryProvider(_key)) : null;
    final name = summary?.valueOrNull?.displayName;
    return Scaffold(
      appBar: AppBar(
        title: Text(name == null ? 'Manager mode' : 'Manager mode: $name'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(learnerSummaryProvider(_key)),
          ),
          const HelpAction(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: DesignTokens.maxCardWidth),
              child: summary == null
                  ? (enabled
                      ? const PeopleSignInNote()
                      : switchesPending
                          ? const Center(child: CircularProgressIndicator())
                          : const Text("People isn't available right now."))
                  : summary.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Text(peopleProblemText(e),
                          key: const ValueKey('person-summary-refused')),
                      data: (s) => PersonSummaryBody(
                        summary: s,
                        groupId: groupId,
                        learnerId: learnerId,
                        actions: _SuggestAndNote(
                          summaryKey: _key,
                          name: s.displayName,
                          shared: s.courses,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

String _ago(BuildContext context, DateTime? at) {
  if (at == null) return 'Not yet';
  final days = DateTime.now().difference(at.toLocal()).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 14) return '$days days ago';
  return MaterialLocalizations.of(context).formatMediumDate(at.toLocal());
}

String statusText(PeopleAssignment a) => switch (a.status) {
      'done' => 'Done',
      'started' => 'Started',
      'not_shared' => 'Not shared with you',
      _ => 'Not started',
    };

String _missedText(int n) => n == 1
    ? 'Missed once in the last 30 days'
    : 'Missed $n times in the last 30 days';

class PersonSummaryBody extends ConsumerWidget {
  const PersonSummaryBody({
    super.key,
    required this.summary,
    required this.groupId,
    required this.learnerId,
    this.actions,
  });

  final LearnerSummary summary;
  final String groupId;
  final String learnerId;

  /// Suggest and note buttons, added by the assignments slice.
  final Widget? actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = summary;
    // In a team of an organisation, the questions behind a topic stay hidden
    // (the server returns none either) and the figures say what they are for.
    final team = ref.watch(groupDetailsProvider).valueOrNull?[groupId]?.isTeam ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (team) ...[
          Text(
            'These figures are to help ${s.displayName} learn, not for grading, '
            'hiring or discipline.',
            key: const ValueKey('person-team-purpose'),
          ),
          const SizedBox(height: DesignTokens.space2),
        ],
        Text(
          s.everything
              ? '${s.displayName} shares everything with you here.'
              : '${s.displayName} shares: ${s.courses.map((c) => c.title).join(', ')}.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: DesignTokens.space3),
        Card(
          key: const ValueKey('person-activity'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Activity', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space2),
                Text('Last studied: ${_ago(context, s.lastStudiedAt)}'),
                Text(s.daysLast7 == 1
                    ? 'Studied on 1 day in the last 7'
                    : 'Studied on ${s.daysLast7} days in the last 7'),
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('person-assignments'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Suggestions', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space2),
                if (s.assignments.isEmpty)
                  const Text('Nothing suggested yet.'),
                for (final a in s.assignments)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(a.item.title),
                    subtitle: Text([
                      statusText(a),
                      'from ${a.mine ? 'you' : a.fromName}',
                      if (a.dueOn != null)
                        'for ${MaterialLocalizations.of(context).formatMediumDate(a.dueOn!)}',
                      if (a.note != null) a.note!,
                    ].join(' · ')),
                    trailing: a.mine && !a.isDone
                        ? IconButton(
                            key: ValueKey('person-withdraw-${a.id}'),
                            tooltip: 'Withdraw this suggestion',
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              try {
                                await ref
                                    .read(peopleServiceProvider)
                                    .withdrawAssignment(a.id);
                                ref.invalidate(learnerSummaryProvider(
                                    (groupId: groupId, learnerId: learnerId)));
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                      SnackBar(content: Text(peopleProblemText(e))));
                                }
                              }
                            },
                          )
                        : null,
                  ),
                if (actions != null) actions!,
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('person-missed-concepts'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Keeps missing', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space1),
                if (!team)
                  Text(
                    'Tap a topic to see the questions behind it, to help with them together.',
                    style: theme.textTheme.bodySmall,
                  ),
                const SizedBox(height: DesignTokens.space2),
                if (s.missedConcepts.isEmpty)
                  const Text('Nothing stands out right now.'),
                for (final c in s.missedConcepts)
                  team
                      ? ListTile(
                          key: ValueKey('person-concept-${c.conceptId}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(c.name),
                          subtitle: Text(_missedText(c.missedLast30Days)),
                        )
                      : _MissedConceptTile(
                          concept: c,
                          groupId: groupId,
                          learnerId: learnerId,
                        ),
              ],
            ),
          ),
        ),
        if (s.notes.isNotEmpty)
          _NotesCard(
            notes: s.notes,
            learnerName: s.displayName,
            groupId: groupId,
            learnerId: learnerId,
          ),
      ],
    );
  }
}

class _MissedConceptTile extends ConsumerStatefulWidget {
  const _MissedConceptTile({
    required this.concept,
    required this.groupId,
    required this.learnerId,
  });

  final MissedConcept concept;
  final String groupId;
  final String learnerId;

  @override
  ConsumerState<_MissedConceptTile> createState() => _MissedConceptTileState();
}

class _MissedConceptTileState extends ConsumerState<_MissedConceptTile> {
  Future<List<ConceptQuestion>>? _questions;

  @override
  Widget build(BuildContext context) {
    final c = widget.concept;
    return ExpansionTile(
      key: ValueKey('person-concept-${c.conceptId}'),
      tilePadding: EdgeInsets.zero,
      title: Text(c.name),
      subtitle: Text(_missedText(c.missedLast30Days)),
      onExpansionChanged: (open) {
        if (open && _questions == null) {
          final questions = ref
              .read(peopleServiceProvider)
              .loadConceptQuestions(widget.groupId, widget.learnerId, c.conceptId);
          setState(() {
            _questions = questions;
          });
        }
      },
      children: [
        FutureBuilder<List<ConceptQuestion>>(
          future: _questions,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(DesignTokens.space2),
                child: LinearProgressIndicator(),
              );
            }
            if (snap.hasError) return Text(peopleProblemText(snap.error!));
            final qs = snap.data ?? const [];
            if (qs.isEmpty) {
              return const Text('No questions to show for this topic.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final q in qs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DesignTokens.space2),
                    child: Text('• ${q.prompt}'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Suggest something and leave a note (MM-4). The server checks again that
/// this person shares with the caller here.
class _SuggestAndNote extends ConsumerWidget {
  const _SuggestAndNote({
    required this.summaryKey,
    required this.name,
    required this.shared,
  });

  final SummaryKey summaryKey;
  final String name;
  final List<PeopleItem> shared;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> open(Widget dialog) async {
      final sent = await showDialog<bool>(context: context, builder: (_) => dialog);
      if (sent == true) ref.invalidate(learnerSummaryProvider(summaryKey));
    }

    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space2),
      child: Wrap(
        spacing: DesignTokens.space2,
        runSpacing: DesignTokens.space2,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('person-suggest'),
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('Suggest something'),
            onPressed: () => open(SuggestDialog(
              groupId: summaryKey.groupId,
              learnerId: summaryKey.learnerId,
              learnerName: name,
              sharedItems: shared,
            )),
          ),
          TextButton.icon(
            key: const ValueKey('person-note'),
            icon: const Icon(Icons.edit_note),
            label: const Text('Leave a note'),
            onPressed: () => open(NoteDialog(
              groupId: summaryKey.groupId,
              learnerId: summaryKey.learnerId,
              learnerName: name,
            )),
          ),
        ],
      ),
    );
  }
}

/// Notes left for this person, and, while replies are on, their replies to
/// mine (a parent also sees their teenager's replies to others). Replies to me
/// count as seen once shown here.
class _NotesCard extends ConsumerStatefulWidget {
  const _NotesCard({
    required this.notes,
    required this.learnerName,
    required this.groupId,
    required this.learnerId,
  });

  final List<PeopleNote> notes;
  final String learnerName;
  final String groupId;
  final String learnerId;

  @override
  ConsumerState<_NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends ConsumerState<_NotesCard> {
  final _markedSeen = <String>{};

  Future<void> _markSeen(List<NoteReply> replies) async {
    final ids = [
      for (final r in replies)
        if (r.toMe && !r.seen && !_markedSeen.contains(r.id)) r.id,
    ];
    if (ids.isEmpty) return;
    _markedSeen.addAll(ids);
    try {
      await ref.read(peopleServiceProvider).markRepliesSeen(ids);
      ref.invalidate(unseenRepliesProvider);
    } catch (_) {
      // A courtesy only; the reply is still shown.
    }
  }

  /// This person as People knows them: whether they are a teenager, and
  /// whether one of us is the other's parent (no block then).
  PeopleMember? _member() {
    final groups = ref.watch(peopleOverviewProvider).valueOrNull?.groups;
    for (final g in groups ?? const <PeopleGroup>[]) {
      if (g.id != widget.groupId) continue;
      for (final m in g.members) {
        if (m.userId == widget.learnerId) return m;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repliesOn = ref.watch(peopleRepliesEnabledProvider);
    final replies = repliesOn
        ? (ref
                .watch(repliesForPersonProvider((widget.groupId, widget.learnerId)))
                .valueOrNull ??
            const <NoteReply>[])
        : const <NoteReply>[];
    if (replies.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _markSeen(replies);
      });
    }
    final member = _member();
    final canBlock =
        !(member?.isMyTeen ?? false) && !(member?.isMyGuardian ?? false);
    final name = widget.learnerName;
    return Card(
      key: const ValueKey('person-notes'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Notes', style: theme.textTheme.titleMedium),
            for (final n in widget.notes) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(n.body),
                subtitle: Text([
                  'from ${n.mine ? 'you' : n.fromName}',
                  n.seen ? 'seen' : 'not seen yet',
                ].join(' · ')),
              ),
              for (final r in replies.where((r) => r.noteId == n.id))
                Padding(
                  key: ValueKey('person-reply-${r.id}'),
                  padding: const EdgeInsets.only(left: DesignTokens.space4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.toMe
                              ? '$name replied: ${r.body}'
                              : '$name replied to ${r.toName}: ${r.body}',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      if (r.toMe)
                        MessageMenu(
                          kind: PeopleMessageKind.reply,
                          messageId: r.id,
                          writerName: name,
                          canBlock: canBlock,
                          offerUnsafe: member?.isTeen ?? false,
                          onChanged: () => ref.invalidate(learnerSummaryProvider(
                              (groupId: widget.groupId, learnerId: widget.learnerId))),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
