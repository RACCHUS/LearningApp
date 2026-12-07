import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/widgets/content/freshness_report_back.dart';
import 'package:learning_pwa/theme/semantic_colors.dart';
import 'package:url_launcher/url_launcher.dart';

/// One quiet line saying when a fact was last checked, by whom and against
/// what; tap for the details. Content freshness plan FR-3
/// (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md, Part 2).
///
/// Overdue and could-not-confirm items keep their content and get a note in
/// a calm colour, never a red error. Nothing here hides the fact itself.
class FreshnessLabel extends StatelessWidget {
  const FreshnessLabel({super.key, required this.freshness, this.reportTarget});

  final ContentFreshness freshness;

  /// What "This looks out of date" reports in the details (FR-5), if anything.
  final FreshnessReportTarget? reportTarget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = theme.extension<SemanticColors>();
    final (IconData icon, Color color) = switch (freshness.status) {
      FreshnessStatus.current => (Icons.event_available_outlined, theme.colorScheme.onSurfaceVariant),
      FreshnessStatus.notChecked => (Icons.help_outline, theme.colorScheme.onSurfaceVariant),
      FreshnessStatus.overdue => (Icons.update, semantic?.info ?? theme.colorScheme.primary),
      FreshnessStatus.couldNotConfirm => (Icons.report_gmailerrorred_outlined, semantic?.warning ?? theme.colorScheme.tertiary),
    };
    final text = freshnessSummary(freshness);
    return Semantics(
      button: true,
      label: '$text Opens how this was checked.',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('freshness-label'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => showFreshnessDetails(context, freshness, reportTarget: reportTarget),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: freshness.status == FreshnessStatus.current ||
                              freshness.status == FreshnessStatus.notChecked
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// True when a ProviderScope is above [context]. Isolated widget tests pump
/// some cards without one; the label then shows nothing instead of throwing.
bool _hasProviderScope(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false);
    return true;
  } catch (_) {
    return false;
  }
}

/// A server-dated item (course version, official link, licence pathway,
/// exam reference list). Shows nothing while the switch is off, while
/// loading, or when the item has no public dates.
class ContentFreshnessLabel extends StatelessWidget {
  const ContentFreshnessLabel({super.key, required this.kind, required this.itemKey});

  final FreshnessItemKind kind;
  final String itemKey;

  @override
  Widget build(BuildContext context) {
    if (!_hasProviderScope(context)) return const SizedBox.shrink();
    return Consumer(builder: (context, ref, _) {
      final freshness = ref.watch(contentFreshnessProvider((kind: kind, key: itemKey))).valueOrNull;
      return freshness == null
          ? const SizedBox.shrink()
          : FreshnessLabel(freshness: freshness, reportTarget: FreshnessReportTarget(kind.wireName, itemKey));
    });
  }
}

/// A built-in FAQ answer, dated in the catalog shipped with the app.
class SeedFaqFreshnessLabel extends StatelessWidget {
  const SeedFaqFreshnessLabel({super.key, required this.seedKey});

  final String seedKey;

  @override
  Widget build(BuildContext context) {
    if (!_hasProviderScope(context)) return const SizedBox.shrink();
    return Consumer(builder: (context, ref, _) {
      final freshness = ref.watch(seedFaqFreshnessProvider(seedKey));
      return freshness == null
          ? const SizedBox.shrink()
          : FreshnessLabel(freshness: freshness, reportTarget: FreshnessReportTarget('seed_faq', seedKey));
    });
  }
}

/// Check dates are calendar dates (a check-by day, the day of a check), so
/// they are shown as stored. Converting to local time would show a UTC
/// midnight as the day before in the Americas.
String _day(DateTime d) => DateFormat('d MMM y').format(d);

/// Who checked it, in the wording of the guides site (`review_note()` in
/// tool/build_public_site.py). An AI check is never presented as a person's.
String freshnessChecker(FreshnessCheck check) {
  switch (check.checkerKind) {
    case 'ai':
      return 'an AI assistant';
    case 'automatic':
      return 'an automatic comparison';
    case 'person':
      final label = check.checkerLabel.trim();
      return label.isEmpty ? 'a person' : 'a person (${label[0].toLowerCase()}${label.substring(1)})';
    default:
      return 'an unnamed checker';
  }
}

/// The one-line text for [f].
String freshnessSummary(ContentFreshness f) {
  final check = f.lastCheck;
  switch (f.status) {
    case FreshnessStatus.overdue:
      final why = f.sourceChanged
          ? 'The official source has changed since this was checked.'
          : f.checkBy != null
              ? 'Due for a re-check since ${_day(f.checkBy!)}.'
              : 'Due for a re-check.';
      return '$why Shown so you still have it; confirm with the official source.';
    case FreshnessStatus.couldNotConfirm:
      final on = check == null ? '' : ' on ${_day(check.checkedAt)}';
      return 'We could not confirm this$on. Check the official source.';
    case FreshnessStatus.notChecked:
      return f.checkBy == null
          ? 'Not checked against its source yet.'
          : 'Not checked against its source yet. A check is due by ${_day(f.checkBy!)}.';
    case FreshnessStatus.current:
      if (check == null) return 'Not checked against its source yet.';
      final who = freshnessChecker(check);
      if (!check.comparisonRecorded) {
        return 'Marked as checked ${_day(check.checkedAt)} by $who. '
            'What it was compared with was not recorded.';
      }
      final against = check.sources.isEmpty ? '' : ' against ${check.sources.first.title}';
      return 'Checked ${_day(check.checkedAt)} by $who$against.';
  }
}

Future<void> _open(BuildContext context, Uri url) async {
  try {
    if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await Clipboard.setData(ClipboardData(text: url.toString()));
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(const SnackBar(content: Text('Link could not open; it was copied')));
}

/// The details sheet: what was checked, how, against what, and when next.
Future<void> showFreshnessDetails(BuildContext context, ContentFreshness f, {FreshnessReportTarget? reportTarget}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _FreshnessDetails(freshness: f, reportTarget: reportTarget),
  );
}

class _FreshnessDetails extends StatelessWidget {
  const _FreshnessDetails({required this.freshness, this.reportTarget});

  final ContentFreshness freshness;
  final FreshnessReportTarget? reportTarget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = freshness;
    final check = f.lastCheck;
    Widget row(String label, String value, {Key? key}) => Padding(
          key: key,
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyMedium),
            ],
          ),
        );
    final status = switch (f.status) {
      FreshnessStatus.current => 'Checked and within its check-by date',
      FreshnessStatus.overdue => f.sourceChanged
          ? 'The official source has changed since the last check'
          : 'Due for a re-check',
      FreshnessStatus.couldNotConfirm => 'Could not be confirmed at the last check',
      FreshnessStatus.notChecked => 'Not checked against its source yet',
    };
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('freshness-details'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How this was checked', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            row('Status', status),
            if (check != null) ...[
              row('Last checked', _day(check.checkedAt)),
              row('Checked by', _capitalise(freshnessChecker(check))),
              if (!check.comparisonRecorded)
                row('How', 'Marked as checked when it was written. The record does not say what it was compared with.')
              else if (check.method != null && check.method!.trim().isNotEmpty)
                row('How', check.method!.trim()),
              if (check.sources.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Checked against',
                          style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                      for (final s in check.sources)
                        s.url == null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(s.title, style: theme.textTheme.bodyMedium),
                              )
                            : Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                                  onPressed: () => _open(context, s.url!),
                                  icon: const Icon(Icons.open_in_new, size: 16),
                                  label: Text(s.title, textAlign: TextAlign.start),
                                ),
                              ),
                    ],
                  ),
                ),
            ],
            if (f.sourceEdition != null && f.sourceEdition!.trim().isNotEmpty)
              row('Source edition', f.sourceEdition!.trim()),
            if (f.lastChangedAt != null) row('Last changed', _day(f.lastChangedAt!)),
            if (f.checkBy != null) row('Next check due', _day(f.checkBy!), key: const Key('freshness-check-by')),
            const SizedBox(height: 4),
            Text(
              'A check is not a guarantee. Rules change, so the official source has the final word. '
              'Items past their check-by date stay here so you still have them.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (reportTarget != null && _hasProviderScope(context)) ...[
              FreshnessYourReportLine(target: reportTarget!),
              _ReportButton(target: reportTarget!),
            ],
          ],
        ),
      ),
    );
  }
}

/// "This looks out of date" (FR-5). Shown only while
/// `content.freshness_reports` is on.
class _ReportButton extends ConsumerWidget {
  const _ReportButton({required this.target});

  final FreshnessReportTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(contentFreshnessReportsEnabledProvider)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OutlinedButton.icon(
        key: const Key('freshness-report'),
        icon: const Icon(Icons.flag_outlined),
        label: const Text('This looks out of date'),
        onPressed: () async {
          final canAddNote = ref.read(freshnessReportCanAddNoteProvider);
          final service = ref.read(contentFreshnessServiceProvider);
          final container = ProviderScope.containerOf(context, listen: false);
          final messenger = ScaffoldMessenger.maybeOf(context);
          final navigator = Navigator.of(context);
          final choice = await showFreshnessReportDialog(context, canAddNote: canAddNote);
          if (choice == null) return;
          final outcome = await service.report(target, choice.reason, note: choice.note, link: choice.link);
          if (outcome == FreshnessReportOutcome.sent) container.invalidate(myFreshnessReportsProvider);
          // Close the details so the answer is not hidden behind them.
          if (navigator.mounted && navigator.canPop()) navigator.pop();
          messenger?.showSnackBar(SnackBar(content: Text(freshnessReportMessage(outcome))));
        },
      ),
    );
  }
}

/// What the learner is told after sending a report.
String freshnessReportMessage(FreshnessReportOutcome outcome) => switch (outcome) {
      FreshnessReportOutcome.sent => 'Thanks. It is on the list to be checked.',
      FreshnessReportOutcome.alreadySent => 'Thanks. You already reported this today.',
      FreshnessReportOutcome.rateLimited => 'You have sent a lot of reports today. Please try again tomorrow.',
      FreshnessReportOutcome.failed => 'The report could not be sent. Please try again later.',
    };

/// What the learner chose to send.
class FreshnessReportChoice {
  const FreshnessReportChoice(this.reason, {this.note, this.link});

  final FreshnessReportReason reason;
  final String? note;
  final String? link;
}

/// Asks why it looks out of date. Guests pick a reason only; signed-in
/// learners may add a short note and an https link.
Future<FreshnessReportChoice?> showFreshnessReportDialog(BuildContext context, {required bool canAddNote}) {
  return showDialog<FreshnessReportChoice>(
    context: context,
    builder: (_) => _FreshnessReportDialog(canAddNote: canAddNote),
  );
}

class _FreshnessReportDialog extends StatefulWidget {
  const _FreshnessReportDialog({required this.canAddNote});

  final bool canAddNote;

  @override
  State<_FreshnessReportDialog> createState() => _FreshnessReportDialogState();
}

class _FreshnessReportDialogState extends State<_FreshnessReportDialog> {
  FreshnessReportReason? _reason;
  final _note = TextEditingController();
  final _link = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    _link.dispose();
    super.dispose();
  }

  String? get _linkError {
    final link = _link.text.trim();
    if (link.isEmpty) return null;
    final uri = Uri.tryParse(link);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? null : 'Use a link that starts with https://';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('What looks out of date?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('It goes on the list of things to check against the official source.'),
            const SizedBox(height: 8),
            RadioGroup<FreshnessReportReason>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in FreshnessReportReason.values)
                    RadioListTile<FreshnessReportReason>(
                      key: Key('freshness-report-reason-${r.wireName}'),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: r,
                      title: Text(r.label),
                    ),
                ],
              ),
            ),
            if (widget.canAddNote) ...[
              TextField(
                key: const Key('freshness-report-note'),
                controller: _note,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'What is different? (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('freshness-report-link'),
                controller: _link,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Link to the official source (optional)',
                  border: const OutlineInputBorder(),
                  errorText: _linkError,
                ),
              ),
            ] else
              Text(
                'Guests send a reason only. Sign in to add a note or a link.',
                key: const Key('freshness-report-guest-note'),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Not now')),
        FilledButton(
          key: const Key('freshness-report-send'),
          onPressed: _reason == null || _linkError != null
              ? null
              : () => Navigator.of(context).pop(FreshnessReportChoice(
                    _reason!,
                    note: widget.canAddNote && _note.text.trim().isNotEmpty ? _note.text.trim() : null,
                    link: widget.canAddNote && _link.text.trim().isNotEmpty ? _link.text.trim() : null,
                  )),
          child: const Text('Send'),
        ),
      ],
    );
  }
}

String _capitalise(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
