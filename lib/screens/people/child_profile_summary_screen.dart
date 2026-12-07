import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/child_profile_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/people/child_profiles_card.dart';

final childProfileSummaryProvider = FutureProvider.autoDispose
    .family<ChildProfileSummary, String>((ref, profileId) =>
        ref.read(childProfileServiceProvider).loadSummary(profileId));

/// What a parent sees about one child (plan CP-1 §7): activity, lessons
/// finished and the concepts the child keeps missing, with the questions
/// behind each on tap. Never live answers. The server checks that the caller
/// is this profile's parent.
class ChildProfileSummaryScreen extends ConsumerWidget {
  const ChildProfileSummaryScreen({super.key, required this.profileId});

  final String profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(childProfileSummaryProvider(profileId));
    return Scaffold(
      appBar: AppBar(
        title: Text(summary.valueOrNull == null
            ? 'Progress'
            : "${summary.value!.displayName}'s progress"),
        actions: const [HelpAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: DesignTokens.maxCardWidth),
              child: summary.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(childProfileProblemText(e)),
                data: (s) => _Body(summary: s),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.summary});

  final ChildProfileSummary summary;

  String _ago(BuildContext context, DateTime? at) {
    if (at == null) return 'not yet';
    final days = DateTime.now().difference(at).inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
    if (days < 14) return '$days days ago';
    return MaterialLocalizations.of(context).formatMediumDate(at);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!s.started)
          Padding(
            padding: const EdgeInsets.only(bottom: DesignTokens.space3),
            child: Text("${s.displayName}'s profile isn't set up on a device yet."),
          ),
        Card(
          key: const ValueKey('child-summary-activity'),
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
                Text(s.lessonsFinished == 1
                    ? 'Lessons finished: 1'
                    : 'Lessons finished: ${s.lessonsFinished}'
                        ' (${s.lessonsFinishedLast30Days} in the last 30 days)'),
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('child-summary-concepts'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Topics to help with', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space1),
                Text(
                  "Notice effort and help with what's hard. Checking every "
                  'answer tends to backfire.',
                  style: theme.textTheme.bodySmall,
                ),
                if (s.missedConcepts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: DesignTokens.space2),
                    child: Text('Nothing keeps coming back as missed.'),
                  ),
                for (final c in s.missedConcepts)
                  _ConceptTile(profileId: s.id, concept: c),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ConceptTile extends ConsumerStatefulWidget {
  const _ConceptTile({required this.profileId, required this.concept});

  final String profileId;
  final MissedConcept concept;

  @override
  ConsumerState<_ConceptTile> createState() => _ConceptTileState();
}

class _ConceptTileState extends ConsumerState<_ConceptTile> {
  Future<List<ConceptQuestion>>? _questions;

  @override
  Widget build(BuildContext context) {
    final c = widget.concept;
    return ExpansionTile(
      key: ValueKey('child-concept-${c.conceptId}'),
      tilePadding: EdgeInsets.zero,
      title: Text(c.name),
      subtitle: Text(c.missedLast30Days == 1
          ? 'Missed once in the last 30 days'
          : 'Missed ${c.missedLast30Days} times in the last 30 days'),
      onExpansionChanged: (open) {
        if (open && _questions == null) {
          setState(() {
            _questions = ref
                .read(childProfileServiceProvider)
                .loadConceptQuestions(widget.profileId, c.conceptId);
          });
        }
      },
      children: [
        FutureBuilder<List<ConceptQuestion>>(
          future: _questions,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snap.hasError) return Text(childProfileProblemText(snap.error!));
            final qs = snap.data ?? const [];
            if (qs.isEmpty) return const Text('No questions to show for this topic.');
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
