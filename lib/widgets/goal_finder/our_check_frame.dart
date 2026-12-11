import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// The page around our own checks (figure-it-out plan §10, FIO-11): the
/// quick interest quiz and the "Can you do this?" list. Back, Help in the
/// top-right chrome, one readable column. While `learning.goal_finder` is
/// off it only offers Library, so nothing new is reachable by address.
class OurCheckFrame extends ConsumerWidget {
  const OurCheckFrame({
    super.key,
    required this.title,
    required this.child,
    this.onBack,
  });

  final String title;
  final Widget child;

  /// Back inside the check (a previous question); null leaves the page.
  final VoidCallback? onBack;

  static const offText = 'This is not available right now.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(goalFinderEnabledProvider);
    void leave() => context.canPop()
        ? context.pop()
        : context.go(on ? '/learn' : '/library');
    final body = on
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(offText, key: Key('our-check-off')),
              TextButton(
                onPressed: () => context.go('/library'),
                child: const Text('Browse Library →'),
              ),
            ],
          );
    return PopScope(
      canPop: onBack == null || !on,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack?.call();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            key: const Key('our-check-back'),
            onPressed: on && onBack != null ? onBack : leave,
          ),
          title: Text(title),
          actions: const [HelpAction()],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(DesignTokens.space4),
                children: [body],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small grey credit or note line.
class OurCheckNote extends StatelessWidget {
  const OurCheckNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space3),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
