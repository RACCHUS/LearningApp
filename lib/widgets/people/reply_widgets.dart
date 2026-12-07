import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/people_reply_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

/// Manager mode Phase 4 (`people.note_replies`): a short reply to a note,
/// report and block. Replies are not chat: one note, up to three replies.

void _snack(BuildContext context, String text) => ScaffoldMessenger.maybeOf(
  context,
)?.showSnackBar(SnackBar(content: Text(text)));

/// Everything that shows notes, suggestions, replies or blocks reloads.
void refreshPeopleMessages(WidgetRef ref) {
  ref.invalidate(peopleOverviewProvider);
  ref.invalidate(myNoteThreadsProvider);
  ref.invalidate(unseenRepliesProvider);
  ref.invalidate(myBlocksProvider);
  ref.invalidate(repliesForPersonProvider);
}

/// A short reply to someone's note.
class ReplyDialog extends ConsumerStatefulWidget {
  const ReplyDialog({
    super.key,
    required this.noteId,
    required this.toName,
    this.isTeen = false,
  });

  final String noteId;
  final String toName;

  /// A teenager is told their parent or guardian sees their replies.
  final bool isTeen;

  static const quickReplies = [
    'Thanks!',
    'Got it',
    'Can you help me with this?',
  ];

  @override
  ConsumerState<ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends ConsumerState<ReplyDialog> {
  final _body = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Write a few words first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(peopleServiceProvider).replyToNote(widget.noteId, text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = peopleProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Reply to ${widget.toName}'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: DesignTokens.space2,
          runSpacing: DesignTokens.space2,
          children: [
            for (final q in ReplyDialog.quickReplies)
              ActionChip(
                label: Text(q),
                onPressed: _busy ? null : () => setState(() => _body.text = q),
              ),
          ],
        ),
        const SizedBox(height: DesignTokens.space2),
        TextField(
          key: const ValueKey('people-reply-body'),
          controller: _body,
          maxLength: 280,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'A short reply'),
        ),
        if (widget.isTeen)
          Text(
            'Your parent or guardian can see your replies.',
            key: const ValueKey('people-reply-teen-line'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('people-reply-send'),
        onPressed: _busy ? null : _send,
        child: const Text('Send'),
      ),
    ],
  );
}

/// Report a note, a suggestion's note or a reply to the app's moderation
/// queue, optionally blocking its writer.
class ReportDialog extends ConsumerStatefulWidget {
  const ReportDialog({
    super.key,
    required PeopleMessageKind this.kind,
    required String this.messageId,
    required this.writerName,
    this.canBlock = true,
    this.offerUnsafe = false,
  }) : title = null,
       explainer = null,
       submit = null,
       problemText = null;

  /// Any other report (a study partner): [submit] sends it.
  const ReportDialog.custom({
    super.key,
    required String this.title,
    required String this.explainer,
    required this.writerName,
    required ReportSubmit this.submit,
    this.problemText,
    this.canBlock = true,
  }) : kind = null,
       messageId = null,
       offerUnsafe = false;

  final PeopleMessageKind? kind;
  final String? messageId;
  final String writerName;
  final bool canBlock;
  final String? title;
  final String? explainer;
  final ReportSubmit? submit;
  final String Function(Object error)? problemText;

  /// "Makes me feel unsafe" is offered only where a teenager is involved.
  final bool offerUnsafe;

  @override
  ConsumerState<ReportDialog> createState() => _ReportDialogState();
}

/// Sends a report: the reason, optional details, and whether to block too.
typedef ReportSubmit =
    Future<void> Function(
      PeopleReportReason reason,
      String? details,
      bool alsoBlock,
    );

String _reasonText(PeopleReportReason r) => switch (r) {
  PeopleReportReason.unkind => 'Unkind or upsetting',
  PeopleReportReason.inappropriate => 'Not appropriate',
  PeopleReportReason.spam => 'Spam',
  PeopleReportReason.unsafe => 'Makes me feel unsafe',
  PeopleReportReason.other => 'Something else',
};

class _ReportDialogState extends ConsumerState<ReportDialog> {
  PeopleReportReason? _reason;
  final _details = TextEditingController();
  bool _alsoBlock = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) {
      setState(() => _error = 'Choose what is wrong.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final details = _details.text.trim().isEmpty ? null : _details.text.trim();
    final alsoBlock = widget.canBlock && _alsoBlock;
    try {
      final submit = widget.submit;
      if (submit != null) {
        await submit(reason, details, alsoBlock);
      } else {
        await ref
            .read(peopleServiceProvider)
            .reportMessage(
              kind: widget.kind!,
              id: widget.messageId!,
              reason: reason,
              details: details,
              alsoBlock: alsoBlock,
            );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = (widget.problemText ?? peopleProblemText)(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reasons = [
      for (final r in PeopleReportReason.values)
        if (r != PeopleReportReason.unsafe || widget.offerUnsafe) r,
    ];
    final what = switch (widget.kind) {
      PeopleMessageKind.note => 'note',
      PeopleMessageKind.assignment => 'suggestion',
      PeopleMessageKind.reply || null => 'reply',
    };
    return AlertDialog(
      title: Text(widget.title ?? 'Report this $what'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.explainer ??
                  "It's removed from your list at once, and the app's owner "
                      'will look at it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            RadioGroup<PeopleReportReason>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in reasons)
                    RadioListTile<PeopleReportReason>(
                      key: ValueKey('people-report-reason-${r.wire}'),
                      value: r,
                      title: Text(_reasonText(r)),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            TextField(
              controller: _details,
              maxLength: 500,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Anything else we should know (optional)',
              ),
            ),
            if (widget.canBlock)
              CheckboxListTile(
                key: const ValueKey('people-report-also-block'),
                value: _alsoBlock,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _alsoBlock = v ?? false),
                title: Text('Also block ${widget.writerName}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('people-report-send'),
          onPressed: _busy ? null : _send,
          child: const Text('Report'),
        ),
      ],
    );
  }
}

/// Asks first, then blocks. [block] does the call; returns whether it did.
Future<bool> confirmBlock(
  BuildContext context,
  WidgetRef ref, {
  required String name,
  required Future<void> Function() block,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Block $name?'),
      content: const Text(
        "You won't get notes, suggestions or replies from each other in any "
        'group, and the notes between you are deleted. To stop them seeing '
        'your progress, stop sharing as well.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('people-block-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Block'),
        ),
      ],
    ),
  );
  if (yes != true) return false;
  try {
    await block();
    refreshPeopleMessages(ref);
    if (context.mounted) _snack(context, 'Blocked $name.');
    return true;
  } catch (e) {
    if (context.mounted) _snack(context, peopleProblemText(e));
    return false;
  }
}

/// The ⋮ menu on a note, suggestion or reply someone sent me: Report, and
/// Block when allowed.
class MessageMenu extends ConsumerWidget {
  const MessageMenu({
    super.key,
    required this.kind,
    required this.messageId,
    required this.writerName,
    this.canBlock = true,
    this.offerUnsafe = false,
    this.onChanged,
  });

  final PeopleMessageKind kind;
  final String messageId;
  final String writerName;
  final bool canBlock;
  final bool offerUnsafe;

  /// After a report or block, for lists this widget does not know about.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      key: ValueKey('people-message-menu-$messageId'),
      tooltip: 'More',
      onSelected: (choice) async {
        if (choice == 'report') {
          final done = await showDialog<bool>(
            context: context,
            builder: (_) => ReportDialog(
              kind: kind,
              messageId: messageId,
              writerName: writerName,
              canBlock: canBlock,
              offerUnsafe: offerUnsafe,
            ),
          );
          if (done == true) {
            refreshPeopleMessages(ref);
            onChanged?.call();
            if (context.mounted) {
              _snack(
                context,
                "Thanks. It's been removed and the app's owner will look at it.",
              );
            }
          }
        } else if (choice == 'block') {
          final done = await confirmBlock(
            context,
            ref,
            name: writerName,
            block: () => ref
                .read(peopleServiceProvider)
                .blockFromMessage(kind, messageId),
          );
          if (done) onChanged?.call();
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'report', child: Text('Report')),
        if (canBlock)
          PopupMenuItem(value: 'block', child: Text('Block $writerName')),
      ],
    );
  }
}

/// People you blocked, each with Unblock. Nothing when the list is empty.
class BlockedPeopleCard extends ConsumerWidget {
  const BlockedPeopleCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocks = ref.watch(myBlocksProvider).valueOrNull ?? const [];
    if (blocks.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('People you blocked', style: theme.textTheme.titleMedium),
        Card(
          key: const ValueKey('people-blocked-list'),
          child: Column(
            children: [
              for (final b in blocks)
                ListTile(
                  title: Text(b.displayName ?? 'Someone you blocked'),
                  trailing: TextButton(
                    key: ValueKey('people-unblock-${b.userId}'),
                    onPressed: () async {
                      try {
                        await ref
                            .read(peopleServiceProvider)
                            .unblockPerson(b.userId);
                        refreshPeopleMessages(ref);
                        if (context.mounted) {
                          _snack(
                            context,
                            'Unblocked ${b.displayName ?? 'them'}.',
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          _snack(context, peopleProblemText(e));
                        }
                      }
                    },
                    child: const Text('Unblock'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
      ],
    );
  }
}
