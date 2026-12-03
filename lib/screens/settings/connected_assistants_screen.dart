import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/outside_assistant_provider.dart';
import 'package:learning_pwa/services/account/outside_assistant_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// Settings › Connected assistants (MKT-205): what this person approved, and
/// how to end it.
///
/// Unlike the Settings entry and the approval screen, this does not look at
/// the feature switches. Taking an approval back must not depend on one.
class ConnectedAssistantsScreen extends ConsumerWidget {
  const ConnectedAssistantsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connected assistants'),
        actions: const [HelpAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: DesignTokens.maxCardWidth,
              ),
              child: auth is AuthSuccess && !auth.user.isAnonymous
                  ? _Connected(key: ValueKey(auth.user.id))
                  : const Text(
                      'Only an account you sign in to can have connected '
                      'assistants. You are not signed in to one.',
                      key: ValueKey('connected-assistants-no-account'),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Connected extends ConsumerStatefulWidget {
  const _Connected({super.key});

  @override
  ConsumerState<_Connected> createState() => _ConnectedState();
}

class _ConnectedState extends ConsumerState<_Connected> {
  List<ConnectedAssistant>? _assistants;
  OutsideAssistantProblem? _problem;
  bool _busy = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final found = await ref
          .read(outsideAssistantServiceProvider)
          .listConnected();
      if (mounted) setState(() => _assistants = found);
    } on OutsideAssistantException catch (error) {
      if (mounted) setState(() => _problem = error.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect(ConnectedAssistant assistant) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Disconnect “${assistant.name}”?'),
        content: const Text(
          'It will not be able to read anything new. What it already read stays '
          'with the company that runs it. You can connect it again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('connected-assistants-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await ref
          .read(outsideAssistantServiceProvider)
          .disconnect(assistant.clientId);
      if (!mounted) return;
      setState(() => _notice = '“${assistant.name}” is disconnected.');
    } on OutsideAssistantException {
      if (!mounted) return;
      setState(
        () => _notice =
            'We could not confirm that “${assistant.name}” is disconnected. '
            'The list below is what the server says now.',
      );
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final assistants = _assistants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Outside AI assistants you allowed to read a summary of your study. '
          'They cannot change anything.',
        ),
        if (_notice case final notice?) ...[
          const SizedBox(height: DesignTokens.space4),
          Semantics(
            liveRegion: true,
            child: Text(
              notice,
              key: const ValueKey('connected-assistants-notice'),
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.space4),
        if (_problem case final problem?) ...[
          Text(
            problem == OutsideAssistantProblem.unavailable
                ? 'Connecting assistants is not available right now, so there '
                      'is no list to show.'
                : 'We could not load the list, so we do not know what is '
                      'connected.',
            key: const ValueKey('connected-assistants-problem'),
          ),
          const SizedBox(height: DesignTokens.space2),
          OutlinedButton(
            onPressed: _busy ? null : _load,
            child: const Text('Try again'),
          ),
        ] else if (assistants == null)
          const Center(
            child: CircularProgressIndicator(semanticsLabel: 'Loading'),
          )
        else if (assistants.isEmpty)
          const Text(
            'No assistant is connected.',
            key: ValueKey('connected-assistants-none'),
          )
        else
          for (final assistant in assistants)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.space4),
                // Stacked, so a long name and large text still fit a phone.
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(assistant.name, style: theme.textTheme.titleSmall),
                    if (assistant.connectedAt case final at?)
                      Text(
                        'Connected on ${MaterialLocalizations.of(context).formatMediumDate(at.toLocal())}',
                      ),
                    const SizedBox(height: DesignTokens.space2),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton(
                        key: ValueKey('disconnect-${assistant.clientId}'),
                        onPressed: _busy ? null : () => _disconnect(assistant),
                        child: const Text('Disconnect'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
