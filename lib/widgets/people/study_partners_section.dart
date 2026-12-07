import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/study_partner_models.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/study_partners_provider.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';
import 'package:learning_pwa/widgets/people/reply_widgets.dart';

/// Plain words for a refusal from the study-partner functions.
String studyPartnerProblemText(Object error) {
  final code = error is PeopleProblem ? error.code : '';
  return switch (code) {
    'invalid_first_name' => 'Use letters only for your first name, up to 20.',
    'invalid_course' =>
      'Study partners are only for published goals and courses.',
    'too_many_requests' =>
      'You can look for partners on up to 3 courses at a time.',
    'too_many_declines' =>
      "You've said no thanks to several suggestions this month. Try again later.",
    'too_many_cheers' => "You've sent 3 cheers today. Try again tomorrow.",
    'not_found' || 'no_request' => 'This has ended. Refresh to see the latest.',
    'adults_only' => 'Study partners are for people 18 and over.',
    'feature_disabled' || 'not_available' =>
      "Study partners aren't available right now.",
    _ => peopleProblemText(error),
  };
}

/// Study partners in People (`people.study_partners`, Manager mode Phase 8):
/// another adult learning the same goal or course, suggested by the server.
/// Partners see each other's first name, the course and how many of the last
/// 7 days the other studied it; the only contact is four fixed cheers. Shown
/// only when the server says the person may take part.
class StudyPartnersSection extends ConsumerStatefulWidget {
  const StudyPartnersSection({super.key});

  @override
  ConsumerState<StudyPartnersSection> createState() =>
      _StudyPartnersSectionState();
}

class _StudyPartnersSectionState extends ConsumerState<StudyPartnersSection> {
  final Set<String> _markedSeen = {};

  void _markSeen(StudyPartnersOverview o) {
    final ids = [
      for (final r in o.requests)
        for (final c in r.pairing?.cheers ?? const <ReceivedCheer>[])
          if (!c.seen && !_markedSeen.contains(c.id)) c.id,
    ];
    if (ids.isEmpty) return;
    _markedSeen.addAll(ids);
    ref
        .read(studyPartnerServiceProvider)
        .markCheersSeen(ids)
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(studyPartnersFeatureEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final state = ref.watch(studyPartnersProvider);
    return state.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(top: DesignTokens.space4),
        child: Row(
          children: [
            Expanded(child: Text(studyPartnerProblemText(e))),
            TextButton(
              onPressed: () => ref.invalidate(studyPartnersProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (o) {
        if (o == null || !o.available) return const SizedBox.shrink();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _markSeen(o);
        });
        return _Body(overview: o);
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.overview});

  final StudyPartnersOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('study-partners'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: DesignTokens.space4),
        Row(
          children: [
            Expanded(
              child: Text('Study partners', style: theme.textTheme.titleMedium),
            ),
            if (overview.canAskForMore)
              OutlinedButton.icon(
                key: const ValueKey('study-partners-find'),
                onPressed: () => _find(context, ref),
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('Find a study partner'),
              ),
          ],
        ),
        const SizedBox(height: DesignTokens.space1),
        Text(
          "Learn alongside another adult taking the same course. You'll see each "
          "other's first name and how many of the last 7 days each of you studied it. "
          'No messages and no contact details.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: DesignTokens.space2),
        for (final r in overview.requests) _RequestCard(request: r),
      ],
    );
  }

  Future<void> _find(BuildContext context, WidgetRef ref) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => FindStudyPartnerDialog(
        firstName: overview.firstName,
        alreadyAsked: {for (final r in overview.requests) r.item},
      ),
    );
    if (done == true) ref.invalidate(studyPartnersProvider);
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.request});

  final PartnerRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = request.pairing;
    final name = p?.partnerName ?? '';
    final lines = <Widget>[];
    final buttons = <Widget>[];
    switch (request.state) {
      case PartnerRequestState.looking:
        lines.add(
          const Text(
            "Looking for a partner. They'll appear here when someone else on "
            'this course is looking too.',
          ),
        );
        buttons.add(
          OutlinedButton(
            key: ValueKey('study-partner-look-${request.item.id}'),
            onPressed: () => _run(context, ref, () async {
              await ref
                  .read(studyPartnerServiceProvider)
                  .lookAgain(request.item);
            }),
            child: const Text('Look again'),
          ),
        );
      case PartnerRequestState.suggested:
        lines.add(Text('Suggested partner: $name'));
        if (p != null && p.iSaidYes) {
          lines.add(Text('Waiting for $name to say yes.'));
        } else if (p != null) {
          buttons.add(
            FilledButton(
              key: ValueKey('study-partner-yes-${request.item.id}'),
              onPressed: () => _run(
                context,
                ref,
                () => ref
                    .read(studyPartnerServiceProvider)
                    .answer(p.id, accept: true),
              ),
              child: const Text('Say yes'),
            ),
          );
        }
        if (p != null) {
          buttons.add(
            TextButton(
              key: ValueKey('study-partner-no-${request.item.id}'),
              onPressed: () => _run(
                context,
                ref,
                () => ref
                    .read(studyPartnerServiceProvider)
                    .answer(p.id, accept: false),
              ),
              child: const Text('No thanks'),
            ),
          );
        }
      case PartnerRequestState.partnered:
        final days = p?.daysLast7 ?? 0;
        lines.add(
          Text(
            '$name · studied $days of the last 7 days',
            key: ValueKey('study-partner-week-${request.item.id}'),
          ),
        );
        for (final c in (p?.cheers ?? const <ReceivedCheer>[]).take(3)) {
          lines.add(
            Text(
              '$name sent: ${c.cheer.label}',
              style: theme.textTheme.bodySmall,
            ),
          );
        }
        if (p != null) {
          buttons.add(
            MenuAnchor(
              builder: (context, menu, _) => TextButton(
                key: ValueKey('study-partner-cheer-${request.item.id}'),
                onPressed: p.canCheer
                    ? () => menu.isOpen ? menu.close() : menu.open()
                    : null,
                child: const Text('Send a cheer'),
              ),
              menuChildren: [
                for (final c in PartnerCheer.values)
                  MenuItemButton(
                    onPressed: () => _run(
                      context,
                      ref,
                      () =>
                          ref.read(studyPartnerServiceProvider).cheer(p.id, c),
                      done: 'Sent to $name.',
                    ),
                    child: Text(c.label),
                  ),
              ],
            ),
          );
          buttons.add(
            TextButton(
              key: ValueKey('study-partner-leave-${request.item.id}'),
              onPressed: () => _leave(context, ref, p),
              child: const Text('Leave'),
            ),
          );
        }
    }
    if (p != null && request.state != PartnerRequestState.looking) {
      buttons.add(
        TextButton(
          key: ValueKey('study-partner-report-${request.item.id}'),
          onPressed: () => _report(context, ref, p),
          child: const Text('Report'),
        ),
      );
      buttons.add(
        TextButton(
          key: ValueKey('study-partner-block-${request.item.id}'),
          onPressed: () => _block(context, ref, p),
          child: const Text('Block'),
        ),
      );
    }
    buttons.add(
      TextButton(
        key: ValueKey('study-partner-stop-${request.item.id}'),
        onPressed: () => _run(
          context,
          ref,
          () => ref.read(studyPartnerServiceProvider).stop(request.item),
        ),
        child: const Text('Stop looking'),
      ),
    );
    return Card(
      key: ValueKey('study-partner-${request.item.id}'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(request.item.title, style: theme.textTheme.titleSmall),
            const SizedBox(height: DesignTokens.space1),
            ...lines,
            const SizedBox(height: DesignTokens.space2),
            Wrap(
              spacing: DesignTokens.space2,
              runSpacing: DesignTokens.space2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: buttons,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() f, {
    String? done,
  }) async {
    try {
      await f();
      if (done != null && context.mounted) _snack(context, done);
    } catch (e) {
      if (context.mounted) _snack(context, studyPartnerProblemText(e));
    }
    ref.invalidate(studyPartnersProvider);
  }

  Future<void> _leave(
    BuildContext context,
    WidgetRef ref,
    PartnerPairing p,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave this partnership?'),
        content: Text(
          "${p.partnerName} will stop seeing how many days you study, and you won't be suggested "
          'to each other again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _run(
        context,
        ref,
        () => ref.read(studyPartnerServiceProvider).leave(p.id),
      );
    }
  }

  Future<void> _report(
    BuildContext context,
    WidgetRef ref,
    PartnerPairing p,
  ) async {
    var blocked = false;
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => ReportDialog.custom(
        title: 'Report ${p.partnerName}',
        explainer:
            "You stop being partners at once and won't be suggested to "
            "each other again. The app's owner will look at it.",
        writerName: p.partnerName,
        problemText: studyPartnerProblemText,
        submit: (reason, details, alsoBlock) async {
          blocked = await ref
              .read(studyPartnerServiceProvider)
              .report(
                p.id,
                reason: reason,
                details: details,
                alsoBlock: alsoBlock,
              );
        },
      ),
    );
    if (sent == true && context.mounted) {
      _snack(
        context,
        blocked
            ? 'Reported and blocked ${p.partnerName}.'
            : 'Reported ${p.partnerName}.',
      );
    }
    ref.invalidate(studyPartnersProvider);
  }

  Future<void> _block(
    BuildContext context,
    WidgetRef ref,
    PartnerPairing p,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Block ${p.partnerName}?'),
        content: const Text(
          "You stop being partners at once and won't be suggested to each "
          "other again, on any course.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('study-partner-block-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _run(
        context,
        ref,
        () => ref.read(studyPartnerServiceProvider).block(p.id),
        done: 'Blocked ${p.partnerName}.',
      );
    }
  }
}

void _snack(BuildContext context, String text) => ScaffoldMessenger.maybeOf(
  context,
)?.showSnackBar(SnackBar(content: Text(text)));

/// Choose a goal or course and a first name. Nothing is created until
/// **Start looking**.
class FindStudyPartnerDialog extends ConsumerStatefulWidget {
  const FindStudyPartnerDialog({
    super.key,
    this.firstName = '',
    this.alreadyAsked = const {},
  });

  final String firstName;
  final Set<PeopleItem> alreadyAsked;

  @override
  ConsumerState<FindStudyPartnerDialog> createState() =>
      _FindStudyPartnerDialogState();
}

class _FindStudyPartnerDialogState
    extends ConsumerState<FindStudyPartnerDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.firstName,
  );
  PeopleItem? _item;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final item = _item;
    if (item == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(studyPartnerServiceProvider)
          .request(item: item, firstName: _name.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = studyPartnerProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = shareableItems(ref.watch(learningContextsProvider).contexts)
        .where((i) => i.kind == 'target' || i.kind == 'course')
        .where((i) => !widget.alreadyAsked.contains(i))
        .toList();
    final name = _name.text.trim();
    final nameOk = isValidPartnerFirstName(name);
    return AlertDialog(
      title: const Text('Find a study partner'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Course'),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: DesignTokens.space2),
                child: Text(
                  'Start a goal or course first, then come back here.',
                ),
              ),
            for (final i in items)
              RadioListTile<PeopleItem>(
                key: ValueKey('study-partner-course-${i.id}'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: i,
                groupValue: _item,
                title: Text(i.title),
                onChanged: _busy ? null : (v) => setState(() => _item = v),
              ),
            const SizedBox(height: DesignTokens.space2),
            TextField(
              key: const ValueKey('study-partner-first-name'),
              controller: _name,
              enabled: !_busy,
              maxLength: 20,
              decoration: InputDecoration(
                labelText: 'Your first name for study partners',
                helperText: 'Letters only, up to 20.',
                errorText: name.isNotEmpty && !nameOk
                    ? 'Letters only, up to 20.'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: DesignTokens.space2),
            const Text(
              'Your partner will see your first name, this course, and how many of '
              'the last 7 days you studied it. Nothing else.',
            ),
            if (_error != null) ...[
              const SizedBox(height: DesignTokens.space2),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('study-partner-start'),
          onPressed: _busy || _item == null || !nameOk ? null : _submit,
          child: const Text('Start looking'),
        ),
      ],
    );
  }
}
