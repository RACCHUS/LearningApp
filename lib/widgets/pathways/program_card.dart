import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/content/content_freshness.dart';
import '../../models/pathways/pathway_texts.dart';
import '../../models/pathways/scorecard_program.dart';
import '../../providers/schools_programs_provider.dart';
import '../../theme/design_tokens.dart';
import '../content/freshness_label.dart';

/// One College Scorecard program: school, place, credential, cost, finish
/// rate, debt and, unless the learner is under 18, pay after. Null values say
/// "not published". Every card carries the release and the credit line.
class ProgramCard extends StatelessWidget {
  const ProgramCard({super.key, required this.program, required this.release, required this.earningsHidden});

  final ScorecardProgram program;
  final ScorecardRelease? release;
  final bool earningsHidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final p = program;
    final place = [
      if (p.city != null && p.city!.isNotEmpty) p.city!,
      PathwayTexts.states[p.state] ?? p.state,
    ].join(', ');
    final kind = PathwayTexts.control[p.control];
    Widget fact(String label, String value, String key) => Padding(
          key: Key('program-${p.unitid}-${p.cip4}-${p.credentialLevel}-$key'),
          padding: const EdgeInsets.only(top: 2),
          child: Text('$label: $value', style: theme.textTheme.bodyMedium),
        );
    return Card(
      key: Key('program-${p.unitid}-${p.cip4}-${p.credentialLevel}'),
      margin: const EdgeInsets.symmetric(vertical: DesignTokens.space1),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.school, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            Text([place, if (kind != null) kind].join(' · '), style: small),
            const SizedBox(height: DesignTokens.space2),
            Text('${PathwayTexts.credentials[p.credentialLevel] ?? ''} · ${p.field}',
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (p.onlineOnly == true)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space1),
                child: Chip(label: const Text(PathwayTexts.onlineOnly), visualDensity: VisualDensity.compact),
              ),
            const SizedBox(height: DesignTokens.space1),
            fact(PathwayTexts.cost, PathwayTexts.money(p.costPerYear), 'cost'),
            fact(PathwayTexts.netPrice, PathwayTexts.money(p.netPrice), 'net'),
            fact(PathwayTexts.finishRate, PathwayTexts.percent(p.completionRate), 'finish'),
            fact(PathwayTexts.debt, PathwayTexts.money(p.medianDebt), 'debt'),
            if (!earningsHidden) ...[
              fact(PathwayTexts.earnings1, PathwayTexts.money(p.earnings1yr), 'pay1'),
              fact(PathwayTexts.earnings5, PathwayTexts.money(p.earnings5yr), 'pay5'),
            ],
            const SizedBox(height: DesignTokens.space1),
            Text(PathwayTexts.wholeSchool, style: small),
            if (p.website != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: Key('program-${p.unitid}-${p.cip4}-${p.credentialLevel}-website'),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text(PathwayTexts.website),
                  onPressed: () => _open(context, p.website!),
                ),
              ),
            if (release != null) Text(PathwayTexts.release(release!.label), style: small),
            Text(PathwayTexts.credit, style: small),
          ],
        ),
      ),
    );
  }
}

/// Opens a school's website, or copies it when it cannot open. Not recorded
/// anywhere.
Future<void> _open(BuildContext context, String link) async {
  try {
    if (await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await Clipboard.setData(ClipboardData(text: link));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(PathwayTexts.websiteCopied)));
}

/// A list of programs for [query] with state and credential filters, the
/// release's freshness label and "Show more". Used by the occupation page
/// and the Schools & programs screen.
class ProgramList extends ConsumerWidget {
  const ProgramList({super.key, required this.query, this.showFields = false, this.emptyText});

  final ScorecardQuery query;
  final bool showFields;
  final String? emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final async = ref.watch(scorecardPagesProvider(query));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(DesignTokens.space3),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => Padding(
        padding: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
        child: Text(PathwayTexts.loadFailed, key: const Key('programs-error'), style: TextStyle(color: theme.colorScheme.error)),
      ),
      data: (page) {
        final notifier = ref.read(scorecardPagesProvider(query).notifier);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showFields && page.fields.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: DesignTokens.space2),
                child: Text(
                  '${PathwayTexts.fieldsLabel}: ${page.fields.map((f) => f.title).join('; ')}',
                  key: const Key('programs-fields'),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (page.release != null)
              ContentFreshnessLabel(kind: FreshnessItemKind.scorecardRelease, itemKey: '${page.release!.id}'),
            if (page.programs.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
                child: Text(emptyText ?? PathwayTexts.noPrograms, key: const Key('programs-empty')),
              )
            else ...[
              Text(PathwayTexts.count(page.programs.length, page.total),
                  key: const Key('programs-count'), style: theme.textTheme.bodySmall),
              for (final p in page.programs)
                ProgramCard(program: p, release: page.release, earningsHidden: page.earningsHidden),
              Text(PathwayTexts.notPublishedNote, style: theme.textTheme.bodySmall),
              if (notifier.hasMore)
                Align(
                  child: OutlinedButton(
                    key: const Key('programs-more'),
                    onPressed: notifier.more,
                    child: const Text(PathwayTexts.showMore),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// State and credential pickers.
class ProgramFilters extends StatelessWidget {
  const ProgramFilters({super.key, required this.state, required this.credential, required this.onChanged});

  final String? state;
  final int? credential;
  final void Function(String? state, int? credential) onChanged;

  @override
  Widget build(BuildContext context) {
    final states = PathwayTexts.states.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    return Wrap(
      spacing: DesignTokens.space3,
      runSpacing: DesignTokens.space2,
      children: [
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<String?>(
            key: const Key('programs-state'),
            initialValue: state,
            isExpanded: true,
            decoration: const InputDecoration(labelText: PathwayTexts.stateLabel),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text(PathwayTexts.allStates)),
              for (final s in states) DropdownMenuItem<String?>(value: s.key, child: Text(s.value)),
            ],
            onChanged: (v) => onChanged(v, credential),
          ),
        ),
        SizedBox(
          width: 280,
          child: DropdownButtonFormField<int?>(
            key: const Key('programs-credential'),
            initialValue: credential,
            isExpanded: true,
            decoration: const InputDecoration(labelText: PathwayTexts.credentialLabel),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text(PathwayTexts.anyCredential)),
              for (final c in PathwayTexts.credentials.entries)
                DropdownMenuItem<int?>(value: c.key, child: Text(c.value)),
            ],
            onChanged: (v) => onChanged(state, v),
          ),
        ),
      ],
    );
  }
}

/// "Programs that lead here" on an occupation page. Hidden while the switch
/// is off.
class ProgramsLeadHereSection extends ConsumerStatefulWidget {
  const ProgramsLeadHereSection({super.key, required this.occupationCode});

  final String occupationCode;

  @override
  ConsumerState<ProgramsLeadHereSection> createState() => _ProgramsLeadHereSectionState();
}

class _ProgramsLeadHereSectionState extends ConsumerState<ProgramsLeadHereSection> {
  String? _state;
  int? _credential;

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(schoolsProgramsEnabledProvider)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      key: const Key('programs-lead-here'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(PathwayTexts.leadHereTitle,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: DesignTokens.space1),
        Text(PathwayTexts.leadHereNote, style: theme.textTheme.bodySmall),
        const SizedBox(height: DesignTokens.space2),
        ProgramFilters(
          state: _state,
          credential: _credential,
          onChanged: (s, c) => setState(() {
            _state = s;
            _credential = c;
          }),
        ),
        const SizedBox(height: DesignTokens.space2),
        ProgramList(
          query: ScorecardQuery(occupationCode: widget.occupationCode, state: _state, credential: _credential),
          showFields: true,
          emptyText: _state == null && _credential == null ? PathwayTexts.leadHereNone : PathwayTexts.noPrograms,
        ),
        const SizedBox(height: DesignTokens.space5),
      ],
    );
  }
}
