import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/config/brand_config.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/models/put_to_use/put_to_use_texts.dart';
import 'package:learning_pwa/providers/put_it_to_use_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_center_sheet.dart';
import 'package:learning_pwa/widgets/learn/example_goals.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:learning_pwa/widgets/targets/create_target_dialog.dart';

/// The Learn zero state, which is also the first-run experience
/// (docs/ui/learn.md §5.1A, v1.8).
///
/// "What do you want to learn?" with two equal choices: **I know what I
/// want** (the one filled button, → Library) and **Help me figure it out**
/// (tonal, → an optional guided start). Above them, one line says how
/// learning works here; below them, a few real goals as examples, two quiet
/// links and, for guests, where progress is kept. Then the reading path
/// card. There is no wizard or tour before this.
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

  /// What makes learning here different, in one line. Every part is true for
  /// every goal (a short check is not: not every goal has one).
  static const String valueLine =
      "Practice by answering from memory, see what's sticking, "
      'and review before you forget.';

  /// Shown to guests only. Guest progress reaches an account when the
  /// learner logs in and says yes (`GuestAdoptionPrompt`), so this says they
  /// *can* keep it, not that logging in keeps it by itself. "Log in" matches
  /// the button at the top right ([AccountActions]).
  static const String guestNote =
      'No account needed, but we suggest you log in so you can keep your work.';

  /// [guestNote] as speech, for people who can't read it. It also says where
  /// the button is.
  static const String guestNoteSpoken =
      "You don't need an account. But we suggest you log in, so you can "
      'keep your work. The log in button is at the top of the screen.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // Phones are short on height, and the reading card must stay above the
    // fold for people who can't read (they can't read "scroll down").
    final phone =
        MediaQuery.sizeOf(context).width < DesignTokens.breakpointMobile;

    Widget heading(String title, String body, {String? lead}) => Column(
      children: [
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        if (lead != null) ...[
          const SizedBox(height: DesignTokens.space2),
          Text(
            lead,
            key: const Key('zero-value-line'),
            style:
                (phone ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge)
                    ?.copyWith(color: colorScheme.onSurface),
            textAlign: TextAlign.center,
          ),
        ],
        _OfferLine(
          body,
          // On phones the example goals say the same thing, in less room.
          hideWhenExamples: phone && lead != null,
        ),
      ],
    );

    final howItWorksLink = TextButton(
      key: const Key('zero-how-learning-works-link'),
      onPressed: () =>
          showHelpCenter(context, initialTopicId: howLearningWorksTopicId),
      child: const Text('How learning works here →'),
    );

    // The ways in (title and main choices), then the extras (examples and
    // links).
    final List<Widget> children;
    final List<Widget> extras;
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
      ];
      extras = [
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
          lead: valueLine,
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
        // For people who already finished something, here or elsewhere
        // (learning.put_it_to_use). Right under the two choices, and small,
        // so the reading card stays on a phone's first screen.
        const _PutItToUseLink(),
      ];
      extras = [
        const ExampleGoals(),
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
          padding: EdgeInsets.symmetric(
            horizontal: DesignTokens.space4,
            vertical: phone ? DesignTokens.space3 : DesignTokens.space6,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Without the side rail (narrow screens) nothing else on
                // the page names the app.
                if (MediaQuery.sizeOf(context).width <
                    DesignTokens.breakpointTablet) ...[
                  Text(
                    BrandConfig.appName,
                    key: const Key('zero-app-name'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: DesignTokens.space2),
                ],
                ...children,
                // The reading path is its own path, with its own look; no
                // divider label (people who can't read can't read a label).
                // On phones it comes straight after the main choices, so it
                // is on screen without scrolling (people who can't read can't
                // read "scroll down"); the extras follow it.
                if (phone) ...[
                  const SizedBox(height: DesignTokens.space5),
                  const PreReaderEntryBanner(),
                  const SizedBox(height: DesignTokens.space3),
                  ...extras,
                ] else ...[
                  ...extras,
                  const SizedBox(height: DesignTokens.space6),
                  const PreReaderEntryBanner(),
                ],
                // A footer, so it never pushes the reading card down.
                const _GuestNote(),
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

/// "Already learned something? Put it to use →" (NS-9). Hidden while the
/// switch is off and on a child's profile.
class _PutItToUseLink extends ConsumerWidget {
  const _PutItToUseLink();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(putItToUseEnabledProvider)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space1),
      child: Center(
        child: TextButton(
          key: const Key('zero-put-it-to-use-link'),
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          onPressed: () => context.push('/put-it-to-use'),
          child: const Text(PutToUseTexts.learnLink, textAlign: TextAlign.center),
        ),
      ),
    );
  }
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

/// Where a guest's progress is kept ([LearnZeroState.guestNote]). Hidden once
/// signed in to a real account.
class _GuestNote extends ConsumerWidget {
  const _GuestNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is AuthSuccess && !auth.user.isAnonymous) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space3),
      child: Row(
        key: const Key('zero-guest-note'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // People who can't read hear it instead (docs/ui/learn.md §5.1A).
          IconButton(
            key: const Key('zero-guest-note-listen'),
            tooltip: 'Hear this',
            color: color,
            icon: const Icon(Icons.volume_up_rounded),
            onPressed: () => ref
                .read(preReaderProvider.notifier)
                .speak(LearnZeroState.guestNoteSpoken),
          ),
          Flexible(
            child: Text(
              LearnZeroState.guestNote,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

/// The line under the title that names what's on offer. With
/// [hideWhenExamples], it gives way to the example goals when there are any.
class _OfferLine extends ConsumerWidget {
  final String text;
  final bool hideWhenExamples;

  const _OfferLine(this.text, {required this.hideWhenExamples});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (hideWhenExamples) {
      final goals = ref.watch(goalsWithContentProvider).valueOrNull;
      if (goals != null && pickExampleGoals(goals).isNotEmpty) {
        return const SizedBox.shrink();
      }
    }
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space2),
      child: Text(
        text,
        key: const Key('zero-offer-line'),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
