import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/theme/semantic_colors.dart';
import 'package:url_launcher/url_launcher.dart';

/// One quiet line saying when a fact was last checked, by whom and against
/// what; tap for the details. Content freshness plan FR-3
/// (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md, Part 2).
///
/// Overdue and could-not-confirm items keep their content and get a note in
/// a calm colour, never a red error. Nothing here hides the fact itself.
class FreshnessLabel extends StatelessWidget {
  const FreshnessLabel({super.key, required this.freshness});

  final ContentFreshness freshness;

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
        onTap: () => showFreshnessDetails(context, freshness),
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
      return freshness == null ? const SizedBox.shrink() : FreshnessLabel(freshness: freshness);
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
      return freshness == null ? const SizedBox.shrink() : FreshnessLabel(freshness: freshness);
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
Future<void> showFreshnessDetails(BuildContext context, ContentFreshness f) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _FreshnessDetails(freshness: f),
  );
}

class _FreshnessDetails extends StatelessWidget {
  const _FreshnessDetails({required this.freshness});

  final ContentFreshness freshness;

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
          ],
        ),
      ),
    );
  }
}

String _capitalise(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
