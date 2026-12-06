import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_center_sheet.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:learning_pwa/widgets/targets/create_target_dialog.dart';

/// The Learn zero state, which is also the first-run experience
/// (docs/ui/learn.md §5.1A, v1.8).
///
/// "What do you want to learn?" with two equal choices: **I know what I
/// want** (the one filled button, → Library) and **Help me figure it out**
/// (tonal, → an optional guided start). Two quiet links follow, then the
/// reading path card. There is no wizard or tour before this.
///
/// [minHeight] is the height of the space Learn gives it on tablets and
/// desktops; the content sits a little above the middle of that space
/// instead of hugging the top with an empty screen below. Phones pass 0 and
/// keep it at the top.
class LearnZeroState extends StatelessWidget {
  final bool catalogEmpty;
  final double minHeight;

  const LearnZeroState({
    super.key,
    this.catalogEmpty = false,
    this.minHeight = 0,
  });

  /// Help topic the "How learning works here" link opens.
  static const String howLearningWorksTopicId = 'how-learning-works';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Widget heading(String title, String body) => Column(
      children: [
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: DesignTokens.space2),
        Text(
          body,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );

    final howItWorksLink = TextButton(
      key: const Key('zero-how-learning-works-link'),
      onPressed: () =>
          showHelpCenter(context, initialTopicId: howLearningWorksTopicId),
      child: const Text('How learning works here →'),
    );

    final List<Widget> children;
    if (catalogEmpty) {
      // Nothing to browse or suggest, so Create leads (C2) and "Help me
      // figure it out" is hidden.
      children = [
        heading(
          'Set your first learning goal',
          'Create your own exam, course, certification, or subject to start learning.',
        ),
        const SizedBox(height: DesignTokens.space5),
        FilledButton.icon(
          key: const Key('zero-create-goal-btn'),
          onPressed: () => CreateTargetDialog.show(context),
          icon: const Icon(Icons.add),
          label: const Text('Create a goal'),
        ),
        const SizedBox(height: DesignTokens.space2),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              key: const Key('zero-explore-library-link'),
              onPressed: () => context.go('/library'),
              child: const Text('Explore library →'),
            ),
            howItWorksLink,
          ],
        ),
      ];
    } else {
      children = [
        heading(
          'What do you want to learn?',
          'Exams, certifications, courses and careers. '
              'Pick one, or let us help you find it.',
        ),
        const SizedBox(height: DesignTokens.space5),
        _MainChoices(
          primary: FilledButton.icon(
            key: const Key('zero-explore-learning-btn'),
            onPressed: () => context.go('/library'),
            icon: const Icon(Icons.search_rounded),
            label: const Text('I know what I want'),
            style: _mainChoiceStyle,
          ),
          secondary: FilledButton.tonalIcon(
            key: const Key('zero-figure-it-out-btn'),
            onPressed: () => context.push('/figure-it-out'),
            icon: const Icon(Icons.lightbulb_outline_rounded),
            label: const Text('Help me figure it out'),
            style: _mainChoiceStyle,
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              key: const Key('zero-create-own-link'),
              onPressed: () => CreateTargetDialog.show(context),
              child: const Text('Create your own →'),
            ),
            howItWorksLink,
          ],
        ),
      ];
    }

    return ConstrainedBox(
      key: const Key('learn-zero-state'),
      constraints: BoxConstraints(minHeight: minHeight),
      // Slightly above centre reads as centred; exact centre looks low.
      child: Align(
        alignment: const Alignment(0, -0.25),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.space4,
            vertical: DesignTokens.space6,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...children,
                const SizedBox(height: DesignTokens.space6),
                // The reading path is its own path, with its own look; no
                // divider label (people who can't read can't read a label).
                const PreReaderEntryBanner(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static final ButtonStyle _mainChoiceStyle = FilledButton.styleFrom(
    minimumSize: const Size.fromHeight(52),
  );
}

/// Two equal-size choices: side by side when there's room, stacked on
/// phones.
class _MainChoices extends StatelessWidget {
  final Widget primary;
  final Widget secondary;

  const _MainChoices({required this.primary, required this.secondary});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 440) {
          return Row(
            children: [
              Expanded(child: primary),
              const SizedBox(width: DesignTokens.space3),
              Expanded(child: secondary),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            primary,
            const SizedBox(height: DesignTokens.space2),
            secondary,
          ],
        );
      },
    );
  }
}
