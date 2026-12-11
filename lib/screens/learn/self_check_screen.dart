import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/self_check.dart';
import 'package:learning_pwa/providers/diagnostic_assessment_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/goal_finder/our_check_frame.dart';

/// "Can you do this?" for one goal (figure-it-out plan §10.2, FIO-11), at
/// `/figure-it-out/self-check/:targetId`: the goal's outline as a list to
/// tick, then where to start. When the goal has a short check, it is
/// offered first, since that checks for you. The ticks stay in memory on
/// this device.
class SelfCheckScreen extends ConsumerStatefulWidget {
  const SelfCheckScreen({super.key, required this.targetId});

  final String targetId;

  static const title = 'Can you do this?';

  static String route(String targetId) =>
      '/figure-it-out/self-check/${Uri.encodeComponent(targetId)}';

  @override
  ConsumerState<SelfCheckScreen> createState() => _SelfCheckScreenState();
}

class _SelfCheckScreenState extends ConsumerState<SelfCheckScreen> {
  final Map<String, CanDo> _answers = {};
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final goal = ref.watch(targetDetailProvider(widget.targetId));
    final version = ref.watch(targetVersionProvider(widget.targetId));
    final versionId = version.valueOrNull?.id;
    final nodes = versionId == null
        ? null
        : ref.watch(targetCurriculumNodesProvider(versionId));
    final Widget body;
    if (goal.isLoading || version.isLoading || (nodes?.isLoading ?? false)) {
      body = const Padding(
        padding: EdgeInsets.all(DesignTokens.space5),
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      final list = SelfCheckList.fromNodes(nodes?.valueOrNull ?? const []);
      final title = goal.valueOrNull?.title;
      if (list.isEmpty) {
        body = _Empty(targetId: widget.targetId);
      } else if (_done) {
        body = _ResultView(
          targetId: widget.targetId,
          goalTitle: title,
          result: SelfCheckResult(list, Map.of(_answers)),
          onChange: () => setState(() => _done = false),
        );
      } else {
        body = _ListView(
          targetId: widget.targetId,
          versionId: versionId,
          goalTitle: title,
          list: list,
          answers: _answers,
          onAnswer: (id, v) => setState(() => _answers[id] = v),
          onDone: () => setState(() => _done = true),
        );
      }
    }
    return OurCheckFrame(
      title: SelfCheckScreen.title,
      onBack: _done ? () => setState(() => _done = false) : null,
      child: body,
    );
  }
}

class _ListView extends ConsumerWidget {
  const _ListView({
    required this.targetId,
    required this.versionId,
    required this.goalTitle,
    required this.list,
    required this.answers,
    required this.onAnswer,
    required this.onDone,
  });

  final String targetId;
  final String? versionId;
  final String? goalTitle;
  final SelfCheckList list;
  final Map<String, CanDo> answers;
  final void Function(String id, CanDo value) onAnswer;
  final VoidCallback onDone;

  static const _choices = [
    (CanDo.yes, 'Yes'),
    (CanDo.notYet, 'Not yet'),
    (CanDo.notSure, 'Not sure'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final diagnostic = versionId == null
        ? null
        : ref
              .watch(
                diagnosticAvailabilityProvider((
                  targetId: targetId,
                  targetVersionId: versionId!,
                )),
              )
              .valueOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (goalTitle != null)
          Text(
            goalTitle!,
            key: const Key('self-check-goal'),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: DesignTokens.space2),
        const Text(
          'For each one, tap Yes if you can do it now. Your own answer is '
          'enough: this is not a test, and it stays on this device.',
        ),
        if (diagnostic?.isAvailable ?? false) ...[
          const SizedBox(height: DesignTokens.space3),
          Card(
            key: const Key('self-check-diagnostic'),
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.speed_rounded),
              title: const Text('This goal has a short check'),
              subtitle: const Text(
                'It asks a few questions and finds your gaps for you.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  context.push('/target/$targetId/diagnostic/$versionId'),
            ),
          ),
        ],
        for (final topic in list.topics) ...[
          const SizedBox(height: DesignTokens.space4),
          if (topic.items.length > 1 || topic.items.first.id != topic.id)
            Text(
              topic.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          for (final item in topic.items)
            Padding(
              padding: const EdgeInsets.only(top: DesignTokens.space2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: DesignTokens.space1),
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      for (final (value, label) in _choices)
                        ChoiceChip(
                          key: Key('self-check-${item.id}-${value.name}'),
                          label: Text(label),
                          selected: answers[item.id] == value,
                          onSelected: (_) => onAnswer(item.id, value),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: DesignTokens.space4),
        FilledButton(
          key: const Key('self-check-done'),
          onPressed: onDone,
          child: const Text('See where to start'),
        ),
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.targetId,
    required this.goalTitle,
    required this.result,
    required this.onChange,
  });

  final String targetId;
  final String? goalTitle;
  final SelfCheckResult result;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final start = result.startWith;
    final known = result.known;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          start == null ? 'You said you can do all of it' : 'Start with',
          key: const Key('self-check-result-heading'),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (start != null)
          Text(
            start.title,
            key: const Key('self-check-start'),
            style: theme.textTheme.titleLarge,
          ),
        const SizedBox(height: DesignTokens.space2),
        Text(
          'You said you can do ${result.canDo} of ${result.total}.',
          key: const Key('self-check-count'),
        ),
        if (start == null)
          const Text(
            'Review keeps it fresh, and the goal page shows what it can lead '
            'to.',
          ),
        if (known.isNotEmpty && start != null) ...[
          const SizedBox(height: DesignTokens.space3),
          Text(
            'You can skip ahead past',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final t in known.take(8)) Text('• ${t.title}'),
        ],
        const OurCheckNote(
          'This is your own word, not a test: the lessons and checks show how '
          "it's really going.",
        ),
        const SizedBox(height: DesignTokens.space4),
        FilledButton(
          key: const Key('self-check-open-goal'),
          onPressed: () => context.push('/target/$targetId'),
          child: Text(goalTitle == null ? 'Open the goal' : 'Open $goalTitle'),
        ),
        const SizedBox(height: DesignTokens.space2),
        OutlinedButton(
          key: const Key('self-check-change'),
          onPressed: onChange,
          child: const Text('Change my answers'),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.targetId});

  final String targetId;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'This goal has no outline to tick yet. Its page shows what there is.',
        key: Key('self-check-empty'),
      ),
      TextButton(
        onPressed: () => context.push('/target/$targetId'),
        child: const Text('Open the goal →'),
      ),
    ],
  );
}
