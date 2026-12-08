import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/school_models.dart';
import 'package:learning_pwa/providers/school_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/schools_card.dart';

final _schoolAdminProvider = FutureProvider.autoDispose<SchoolAdminOverview>(
  (ref) => ref.read(schoolServiceProvider).loadAdmin(),
);

/// Admin → Schools (`people.schools`, plan §5 and §9). Administrators only:
/// the server refuses everyone else. Records the lawyer's review (which marks
/// the switch release-ready; turning it on is still the owner's step in
/// Features), each school's signed agreement, and ends agreements.
class SchoolAgreementsScreen extends ConsumerWidget {
  const SchoolAgreementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(_schoolAdminProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Schools'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(_schoolAdminProvider),
          ),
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
              child: overview.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(schoolProblemText(e),
                    key: const ValueKey('admin-schools-refused')),
                data: (o) => _AdminBody(overview: o),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminBody extends ConsumerWidget {
  const _AdminBody({required this.overview});

  final SchoolAdminOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final o = overview;
    String day(DateTime? d) => d == null
        ? ''
        : MaterialLocalizations.of(context).formatMediumDate(d.toLocal());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          key: const ValueKey('admin-schools-review'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Legal review', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space1),
                Text(o.reviewRecorded
                    ? 'Recorded ${day(o.reviewRecordedAt)} · ${o.reviewer} · '
                        '${o.reviewReference}'
                    : "Not recorded. Schools can't be turned on, and no "
                        "school's agreement can be recorded, until it is."),
                Text(o.switchOn ? 'Schools are on.' : 'Schools are off.'),
                if (!o.reviewRecorded)
                  TextButton(
                    key: const ValueKey('admin-schools-record-review'),
                    onPressed: () => _recordReview(context, ref),
                    child: const Text('Record the review'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        Text('Requests', style: theme.textTheme.titleMedium),
        if (o.requests.isEmpty) const Text('No schools have asked yet.'),
        for (final r in o.requests)
          Card(
            key: ValueKey('admin-school-${r.id}'),
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.schoolName, style: theme.textTheme.titleSmall),
                  Text(r.schoolLegalName),
                  Text([
                    if (r.requestedByName.isNotEmpty) 'Asked by ${r.requestedByName}',
                    if (r.requestedAt != null) day(r.requestedAt),
                  ].join(' · ')),
                  Text(switch (r.status) {
                    'active' => 'Agreement recorded ${day(r.recordedAt)}: '
                        '${r.signatoryName}, ${r.signatoryTitle}, version '
                        '${r.agreementVersion}, ${r.reference}'
                        '${r.endsOn == null ? '' : ', ends ${day(r.endsOn)}'}'
                        ' · ${r.classCount} classes',
                    'ended' => 'Ended ${day(r.endedAt)}'
                        '${r.endReason == null ? '' : ' (${r.endReason})'}',
                    _ => 'Waiting for the signed agreement',
                  }),
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      if (r.status == 'waiting' && o.reviewRecorded)
                        TextButton(
                          key: ValueKey('admin-school-record-${r.id}'),
                          onPressed: () => _recordAgreement(context, ref, r),
                          child: const Text('Record the signed agreement'),
                        ),
                      if (r.status != 'ended' && r.organisationId != null)
                        TextButton(
                          key: ValueKey('admin-school-end-${r.id}'),
                          onPressed: () => _end(context, ref, r),
                          child: const Text('End agreement'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _recordReview(BuildContext context, WidgetRef ref) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _FormDialog(
        title: 'Record the legal review',
        intro: 'Who reviewed it, a short summary of the answers to the '
            "plan's questions, and a reference (the date of the letter or email).",
        fields: const ['Reviewer', 'Summary', 'Reference'],
        submit: (v) => ref.read(schoolServiceProvider).recordLegalReview(
              reviewer: v[0],
              summary: v[1],
              reference: v[2],
            ),
      ),
    );
    if (done == true) ref.invalidate(_schoolAdminProvider);
  }

  Future<void> _recordAgreement(
      BuildContext context, WidgetRef ref, SchoolRequest r) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _FormDialog(
        title: 'Signed agreement for ${r.schoolName}',
        intro: 'From the agreement the school signed. Leave the end date '
            'empty for none (YYYY-MM-DD).',
        fields: const [
          'Signatory',
          'Their title',
          'Agreement version',
          'Reference',
          'Ends on (optional)',
        ],
        optional: const {4},
        submit: (v) => ref.read(schoolServiceProvider).recordAgreement(
              agreementId: r.id,
              signatoryName: v[0],
              signatoryTitle: v[1],
              version: v[2],
              reference: v[3],
              endsOn: v[4].isEmpty ? null : DateTime.tryParse(v[4]),
            ),
      ),
    );
    if (done == true) ref.invalidate(_schoolAdminProvider);
  }

  Future<void> _end(
      BuildContext context, WidgetRef ref, SchoolRequest r) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _FormDialog(
        title: "End ${r.schoolName}'s agreement?",
        intro: 'This deletes every class at ${r.schoolName} and everything '
            "teachers can see. Students keep their own progress. It can't be "
            'undone. Type END to confirm.',
        fields: const ['Confirm'],
        submit: (v) async {
          if (v[0] != 'END') {
            throw Exception('Type END to confirm.');
          }
          await ref.read(schoolServiceProvider).endAgreement(r.organisationId!);
        },
      ),
    );
    if (done == true) ref.invalidate(_schoolAdminProvider);
  }
}

class _FormDialog extends StatefulWidget {
  const _FormDialog({
    required this.title,
    required this.intro,
    required this.fields,
    required this.submit,
    this.optional = const {},
  });

  final String title;
  final String intro;
  final List<String> fields;
  final Set<int> optional;
  final Future<void> Function(List<String> values) submit;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final List<TextEditingController> _c = [
    for (final _ in widget.fields) TextEditingController(),
  ];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.submit([for (final c in _c) c.text.trim()]);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is Exception && e.toString().startsWith('Exception: ')
              ? e.toString().substring(11)
              : schoolProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.intro),
              for (var i = 0; i < widget.fields.length; i++)
                TextField(
                  key: ValueKey('admin-schools-field-$i'),
                  controller: _c[i],
                  maxLines: widget.fields[i] == 'Summary' ? 4 : 1,
                  decoration: InputDecoration(labelText: widget.fields[i]),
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
            key: const ValueKey('admin-schools-submit'),
            onPressed: _busy ? null : _go,
            child: const Text('Record'),
          ),
        ],
      );
}
