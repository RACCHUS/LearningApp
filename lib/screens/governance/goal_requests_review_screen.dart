import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/models/goal_finder/plan_card.dart';
import 'package:learning_pwa/models/goal_finder/topic_directory.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/providers/goal_finder/topic_directory_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// The owner's review list for Ask us to add this (figure-it-out plan
/// §5.3, §5.4; FIO-6). One card per need, most asked first, with the counts
/// that feed the demand-driven ingestion plan's priority score as internal
/// demand (plan v1.2 §4.1): **Copy for a research file** gives an
/// observation for `data/research/opportunities/`. Never shows who asked.
/// Linking what was made marks the need made and shows it on the page the
/// need came from. The server re-checks the admin role; this works with
/// the switch off too, so nothing is stranded. Below the requests, the
/// topic directory's gaps (FIO-10): topics with nothing to learn from yet,
/// each with how often it was asked for by name.
class GoalRequestsReviewScreen extends ConsumerStatefulWidget {
  const GoalRequestsReviewScreen({super.key});

  @override
  ConsumerState<GoalRequestsReviewScreen> createState() =>
      _GoalRequestsReviewScreenState();
}

class _GoalRequestsReviewScreenState
    extends ConsumerState<GoalRequestsReviewScreen> {
  List<GoalNeedReview>? _items;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await ref.read(goalRequestServiceProvider).review();
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load the requests. Admins only.');
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't save that. Check the id.")),
      );
    }
    if (mounted) setState(() => _busy = false);
    await _load();
  }

  Future<void> _link(GoalNeedReview n) async {
    final result = await showDialog<({String kind, String ref})>(
      context: context,
      builder: (_) => const _LinkDialog(),
    );
    if (result == null || !mounted) return;
    await _run(
      () => ref
          .read(goalRequestServiceProvider)
          .link(n.id, result.kind, result.ref),
    );
  }

  Future<void> _copy(GoalNeedReview n) async {
    final messenger = ScaffoldMessenger.of(context);
    final origin = Uri.base.hasScheme && Uri.base.scheme == 'https'
        ? Uri.base.origin
        : 'https://learningapp.org';
    await Clipboard.setData(
      ClipboardData(
        text: goalNeedResearchObservation(
          n,
          today: DateTime.now(),
          sourceLocator: '$origin/admin/goal-requests',
        ),
      ),
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('Observation copied.')),
    );
  }

  static String _day(DateTime d) => DateFormat('d MMM y').format(d);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask us to add this: requests'),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!, key: const Key('goal-review-error')))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(DesignTokens.space4),
              children: [
                Text(
                  items.isEmpty
                      ? 'Nobody has asked for anything yet.'
                      : 'Most asked first. Who asked is never shown: accounts '
                            'are counted once each, visitors with no account '
                            'cannot be told apart. Linking what you made marks '
                            'it Added and shows it where people asked.',
                  key: const Key('goal-review-intro'),
                  style: theme.textTheme.bodyMedium,
                ),
                for (final n in items) _card(theme, n),
                ..._gaps(theme, items),
              ],
            ),
    );
  }

  /// The directory's gaps, most asked first. A topic page asks by the
  /// topic's name (a search need), so the counts match on that.
  List<Widget> _gaps(ThemeData theme, List<GoalNeedReview> items) {
    final directory = ref.watch(topicDirectoryProvider).valueOrNull;
    if (directory == null) return const [];
    final asked = <String, int>{
      for (final n in items)
        if (n.kind == GoalNeedKind.search.wire) n.key: n.requestCount,
    };
    int count(DirectoryEntry e) => asked[e.name.toLowerCase()] ?? 0;
    final gaps = [...directory.gaps]
      ..sort((a, b) => count(b).compareTo(count(a)));
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return [
      const SizedBox(height: DesignTokens.space5),
      Text(
        'Topics with nothing to learn from yet',
        key: const Key('goal-review-gaps'),
        style: theme.textTheme.titleMedium,
      ),
      Text(
        gaps.isEmpty
            ? 'None: every topic in the directory has a free way or a page '
                  'of ours.'
            : 'From the topic directory (data/directory). Add a free way '
                  'there, or make something and link it on its request.',
        style: muted,
      ),
      for (final e in gaps)
        ListTile(
          key: Key('goal-review-gap-${e.id}'),
          contentPadding: EdgeInsets.zero,
          title: Text(e.name),
          subtitle: Text(
            [
              e.kindLabel,
              '${count(e)} request${count(e) == 1 ? '' : 's'}',
            ].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push(topicRoute(e.id)),
        ),
    ];
  }

  Widget _card(ThemeData theme, GoalNeedReview n) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Card(
      key: Key('goal-need-${n.id}'),
      margin: const EdgeInsets.only(top: DesignTokens.space3),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n.label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              [
                '${n.kind} ${n.key}',
                n.status.label,
                '${n.requestCount} request${n.requestCount == 1 ? '' : 's'}',
                '${n.accounts} account${n.accounts == 1 ? '' : 's'}',
                '${n.visitorRequests} from visitors',
                '${n.last30Days} in 30 days',
              ].join(' · '),
              key: Key('goal-need-counts-${n.id}'),
              style: muted,
            ),
            Text(
              'First ${_day(n.firstAskedAt)} · last ${_day(n.lastAskedAt)}',
              style: muted,
            ),
            const SizedBox(height: DesignTokens.space1),
            for (final p in n.paths) Text('From: $p', style: muted),
            for (final l in n.links)
              Row(
                children: [
                  Expanded(child: Text('Linked ${l.kind}: ${l.ref}')),
                  IconButton(
                    tooltip: 'Remove this link',
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => ref
                                .read(goalRequestServiceProvider)
                                .unlink(l.id),
                          ),
                    icon: const Icon(Icons.link_off, size: 18),
                  ),
                ],
              ),
            Wrap(
              spacing: DesignTokens.space2,
              children: [
                FilledButton.tonal(
                  key: Key('goal-need-link-${n.id}'),
                  onPressed: _busy ? null : () => _link(n),
                  child: const Text('Link what was made'),
                ),
                if (n.status != GoalRequestStatus.planned &&
                    n.status != GoalRequestStatus.made)
                  OutlinedButton(
                    key: Key('goal-need-plan-${n.id}'),
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => ref
                                .read(goalRequestServiceProvider)
                                .decide(n.id, GoalRequestStatus.planned),
                          ),
                    child: const Text('Planned'),
                  ),
                if (n.status != GoalRequestStatus.declined)
                  OutlinedButton(
                    key: Key('goal-need-decline-${n.id}'),
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => ref
                                .read(goalRequestServiceProvider)
                                .decide(n.id, GoalRequestStatus.declined),
                          ),
                    child: const Text('Not for now'),
                  ),
                if (n.status == GoalRequestStatus.declined ||
                    n.status == GoalRequestStatus.planned)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => ref
                                .read(goalRequestServiceProvider)
                                .decide(n.id, GoalRequestStatus.open),
                          ),
                    child: const Text('Reopen'),
                  ),
                TextButton.icon(
                  key: Key('goal-need-copy-${n.id}'),
                  onPressed: () => _copy(n),
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy for a research file'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Picks what was made: a goal or lesson id, or a catalog record id from
/// data/external_resources/. The server checks it is public.
class _LinkDialog extends StatefulWidget {
  const _LinkDialog();

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _ref = TextEditingController();
  String _kind = 'goal';

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Link what was made'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'goal', label: Text('Goal')),
              ButtonSegment(value: 'lesson', label: Text('Lesson')),
              ButtonSegment(value: 'resource', label: Text('Outside')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          TextField(
            key: const Key('goal-link-ref'),
            controller: _ref,
            decoration: InputDecoration(
              labelText: _kind == 'resource'
                  ? 'Catalog record id (data/external_resources/)'
                  : '${_kind == 'goal' ? 'Goal' : 'Lesson'} id',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('goal-link-save'),
          onPressed: () {
            final ref = _ref.text.trim();
            if (ref.isEmpty) return;
            Navigator.of(context).pop((kind: _kind, ref: ref));
          },
          child: const Text('Link'),
        ),
      ],
    );
  }
}
