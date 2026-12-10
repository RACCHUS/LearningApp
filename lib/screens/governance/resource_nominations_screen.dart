import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/lesson_contribution_provider.dart';
import 'package:learning_pwa/services/companion/resource_nominations.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/companion/suggest_for_catalog.dart';

/// Moderator queue of learners' suggestions for the outside-resource catalog
/// (companion plan v1.0 §3.3). Accepting publishes nothing: it records that a
/// maintainer intends to write and review a catalog record. The queue never
/// shows who sent a suggestion. The server re-checks the moderator role.
class ResourceNominationsScreen extends ConsumerStatefulWidget {
  const ResourceNominationsScreen({super.key});

  @override
  ConsumerState<ResourceNominationsScreen> createState() => _ResourceNominationsScreenState();
}

class _ResourceNominationsScreenState extends ConsumerState<ResourceNominationsScreen> {
  List<ResourceNomination>? _items;
  String? _error;
  bool _busy = false;

  ResourceNominationApi get _api => ref.read(resourceNominationApiProvider);

  @override
  void initState() {
    super.initState();
    _loadIfModerator();
  }

  /// Loads the queue only after the server says the caller is a moderator,
  /// so a guest never requests it.
  Future<void> _loadIfModerator() async {
    try {
      final roles = await ref.read(contributionRolesProvider.future);
      if (roles.moderator && mounted) await _load();
    } catch (_) {
      // The build shows "Only moderators can review suggestions."
    }
  }

  Future<void> _load() async {
    setState(() {
      _items = null;
      _error = null;
    });
    try {
      final items = await _api.queue(NominationStatus.pending);
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load the queue. Moderators only.');
    }
  }

  Future<void> _decide(ResourceNomination n, bool accept) async {
    // The dialog returns the note (possibly empty) to go ahead, or null.
    final note = await showDialog<String>(context: context, builder: (_) => _DecisionDialog(accept: accept));
    if (note == null || !mounted) return;
    final text = note.trim();
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.review(n.id, accept: accept, note: text.isEmpty ? null : text);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't save the decision. Try again.")));
    }
    if (mounted) setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _items;
    final roles = ref.watch(contributionRolesProvider);
    final allowed = roles.valueOrNull?.moderator == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Suggested outside resources')),
      body: !allowed
          ? roles.isLoading
                ? const Center(child: CircularProgressIndicator())
                : const Center(
                    child: Text(
                      'Only moderators can review suggestions.',
                      key: Key('nominations_denied'),
                    ),
                  )
          : _error != null
          ? Center(child: Text(_error!, key: const Key('nominations_error')))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(DesignTokens.space4),
              children: [
                Text(
                  items.isEmpty
                      ? 'No suggestions are waiting.'
                      : 'Learners suggested these for the catalog. Accepting publishes nothing: the catalog is '
                            'still built only from reviewed records. Who sent a suggestion is not shown.',
                  key: const Key('nominations_intro'),
                  style: theme.textTheme.bodyMedium,
                ),
                for (final n in items)
                  Card(
                    key: Key('nomination_${n.id}'),
                    margin: const EdgeInsets.only(top: DesignTokens.space3),
                    child: Padding(
                      padding: const EdgeInsets.all(DesignTokens.space3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                          Text(
                            [
                              'For: ${n.targetTitle ?? n.targetId}',
                              n.kind.label,
                              if (n.access != null) n.access!.label,
                              if ((n.sameLinkCount ?? 1) > 1) 'sent by ${n.sameLinkCount} learners',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: DesignTokens.space1),
                          // Shown as text, never opened by LearningApp. Check it in your own browser.
                          Text(n.url, style: theme.textTheme.bodySmall),
                          Wrap(
                            spacing: DesignTokens.space2,
                            children: [
                              TextButton.icon(
                                key: Key('nomination_copy_${n.id}'),
                                onPressed: () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  await Clipboard.setData(ClipboardData(text: n.url));
                                  messenger.showSnackBar(const SnackBar(content: Text('Link copied.')));
                                },
                                icon: const Icon(Icons.copy, size: 18),
                                label: const Text('Copy link'),
                              ),
                              FilledButton.tonal(
                                key: Key('nomination_accept_${n.id}'),
                                onPressed: _busy ? null : () => _decide(n, true),
                                child: const Text('Accept'),
                              ),
                              OutlinedButton(
                                key: Key('nomination_decline_${n.id}'),
                                onPressed: _busy ? null : () => _decide(n, false),
                                child: const Text('Decline'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Asks for the decision and an optional note. It owns its text controller,
/// so the field stays valid while the dialog closes.
class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.accept});
  final bool accept;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accept = widget.accept;
    return AlertDialog(
      title: Text(accept ? 'Accept this suggestion?' : 'Decline this suggestion?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              accept
                  ? 'Accepting publishes nothing. It records that a catalog entry will be written and '
                        'reviewed in data/external_resources/.'
                  : 'The learner sees that it was not taken up, with your note if you add one.',
            ),
            TextField(
              key: const Key('nomination_note'),
              controller: _note,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Note for the learner (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          key: const Key('nomination_decide'),
          onPressed: () => Navigator.of(context).pop(_note.text),
          child: Text(accept ? 'Accept' : 'Decline'),
        ),
      ],
    );
  }
}
