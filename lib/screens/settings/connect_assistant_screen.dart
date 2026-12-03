import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/outside_assistant_provider.dart';
import 'package:learning_pwa/services/account/outside_assistant_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// What the three tools and Supabase Auth hand over, in plain words. The exact
/// lists are in `docs/implementation/MKT_205_SIGNED_IN_MCP_PILOT.md`; change
/// them together. The owner approves this text before the switch goes on.
const assistantCanRead = [
  'The names of your goals, when you started and last used them, and which '
      'published goal each one follows.',
  'Counts of your study: active days and minutes, lessons finished, and how '
      'many concepts are at each practice level.',
  'How many reviews are due, and when.',
  'Your email address, and the name and picture from your Google sign-in.',
];

const assistantCannot = [
  'See questions, your answers, your notes or your cards.',
  'See a readiness result or anything about other people.',
  'Change or delete anything in LearningApp.',
];

/// Where Supabase sends someone who is connecting an outside assistant
/// (MKT-205), through `web/connect-assistant.html`.
///
/// Nothing is asked of the sign-in server until the switches are on and a
/// registered person is signed in: reading the request ties it to the account
/// that reads it.
class ConnectAssistantScreen extends ConsumerWidget {
  const ConnectAssistantScreen({super.key, required this.requestId});

  final String? requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(outsideAssistantsEnabledProvider);
    final auth = ref.watch(authProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect an assistant'),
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
              child: _body(context, enabled, auth),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, bool? enabled, AuthState auth) {
    if (enabled == null) return const _Waiting();
    if (!enabled) {
      return const _Message(
        key: ValueKey('connect-assistant-off'),
        text:
            'Connecting an outside assistant is switched off. Nothing was '
            'shared and nothing was changed.',
      );
    }
    final id = requestId;
    if (!OutsideAssistantService.isRequestId(id)) {
      return const _Message(
        key: ValueKey('connect-assistant-bad-link'),
        text:
            'This link is not complete. Go back to your assistant and start '
            'connecting again. Nothing was shared.',
      );
    }
    if (auth is AuthInitial || auth is AuthLoading) return const _Waiting();
    if (auth is! AuthSuccess) {
      return const _Message(
        key: ValueKey('connect-assistant-signed-out'),
        text:
            'Sign in to LearningApp first. Then go back to your assistant and '
            'start connecting again. Nothing was shared.',
        signIn: true,
      );
    }
    if (auth.user.isAnonymous) {
      return const _Message(
        key: ValueKey('connect-assistant-guest'),
        text:
            'A guest account cannot be connected to an assistant. Sign in with '
            'Google first, then start connecting again from your assistant. '
            'Nothing was shared.',
        signIn: true,
      );
    }
    return _Request(
      key: ValueKey('${auth.user.id}/$id'),
      requestId: id!,
      email: auth.user.email ?? '',
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(DesignTokens.space6),
    child: Center(
      child: CircularProgressIndicator(semanticsLabel: 'Loading'),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text, this.signIn = false});

  final String text;
  final bool signIn;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(text)),
      const SizedBox(height: DesignTokens.space4),
      Wrap(
        spacing: DesignTokens.space2,
        runSpacing: DesignTokens.space2,
        children: [
          if (signIn)
            FilledButton(
              onPressed: () => context.push('/login'),
              child: const Text('Sign in'),
            ),
          TextButton(
            onPressed: () => context.go('/learn'),
            child: const Text('Go to LearningApp'),
          ),
        ],
      ),
    ],
  );
}

class _Request extends ConsumerStatefulWidget {
  const _Request({super.key, required this.requestId, required this.email});

  final String requestId;
  final String email;

  @override
  ConsumerState<_Request> createState() => _RequestState();
}

class _RequestState extends ConsumerState<_Request> {
  AssistantRequest? _request;
  OutsideAssistantProblem? _problem;
  bool _busy = false;

  /// Set once the server has answered and the person is being sent back.
  Uri? _returnTo;
  String _outcome = '';
  bool _couldNotLeave = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final answer = await ref
          .read(outsideAssistantServiceProvider)
          .readRequest(widget.requestId);
      if (!mounted) return;
      if (answer is Uri) {
        await _leave(answer, 'You connected this assistant before.');
      } else {
        setState(() => _request = answer as AssistantRequest);
      }
    } on OutsideAssistantException catch (error) {
      if (mounted) setState(() => _problem = error.problem);
    }
  }

  Future<void> _decide(bool approve) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final uri = await ref
          .read(outsideAssistantServiceProvider)
          .decide(widget.requestId, approve: approve);
      if (!mounted) return;
      await _leave(
        uri,
        approve
            ? 'Connected. You can disconnect at any time in Settings, under '
                  'Connected assistants.'
            : 'Not connected. Nothing was shared.',
      );
    } on OutsideAssistantException catch (error) {
      if (mounted) setState(() => _problem = error.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave(Uri uri, String outcome) async {
    setState(() {
      _returnTo = uri;
      _outcome = outcome;
      _couldNotLeave = false;
    });
    final left = await ref.read(outsideAssistantReturnProvider)(uri);
    if (mounted && !left) setState(() => _couldNotLeave = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_returnTo case final uri?) return _done(uri);
    final request = _request;
    if (request == null) {
      return _problem == null
          ? const _Waiting()
          : _Message(
              key: const ValueKey('connect-assistant-problem'),
              text: _problemText(_problem!, deciding: false),
            );
    }

    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('connect-assistant-request'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'An assistant that calls itself “${request.name}” asks to read a '
          'summary of your study.',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: DesignTokens.space2),
        Text(
          'LearningApp has not checked who runs it. Connect it only if you '
          'just started this yourself. Afterwards you go back to: '
          '${describeReturn(request.returnTo)}.',
        ),
        if (widget.email.isNotEmpty) ...[
          const SizedBox(height: DesignTokens.space2),
          Text('Your LearningApp account: ${widget.email}'),
        ],
        ..._section(theme, 'It could read', assistantCanRead),
        ..._section(theme, 'It could not', assistantCannot),
        const SizedBox(height: DesignTokens.space4),
        const Text(
          'This is optional, and nothing in LearningApp needs it. What the '
          'assistant does with what it reads is up to the company that runs '
          'it. You can disconnect it in Settings at any time; that stops new '
          'reading but does not take back what it already has.',
        ),
        if (_problem case final problem?) ...[
          const SizedBox(height: DesignTokens.space4),
          Semantics(
            liveRegion: true,
            child: Text(
              _problemText(problem, deciding: true),
              key: const ValueKey('connect-assistant-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.space5),
        // The same kind of button twice: refusing is as easy as approving.
        Wrap(
          spacing: DesignTokens.space3,
          runSpacing: DesignTokens.space2,
          children: [
            OutlinedButton(
              key: const ValueKey('connect-assistant-deny'),
              onPressed: _busy ? null : () => _decide(false),
              child: const Text('Do not connect'),
            ),
            OutlinedButton(
              key: const ValueKey('connect-assistant-approve'),
              onPressed: _busy ? null : () => _decide(true),
              child: const Text('Connect'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _done(Uri uri) => Column(
    key: const ValueKey('connect-assistant-done'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          _couldNotLeave
              ? '$_outcome This page could not take you back to your '
                    'assistant.'
              : '$_outcome Taking you back to your assistant. If nothing '
                    'happens, use the button.',
        ),
      ),
      const SizedBox(height: DesignTokens.space4),
      OutlinedButton(
        key: const ValueKey('connect-assistant-return'),
        onPressed: () => _leave(uri, _outcome),
        child: Text('Go back to ${describeReturn(uri)}'),
      ),
    ],
  );

  List<Widget> _section(ThemeData theme, String title, List<String> lines) => [
    const SizedBox(height: DesignTokens.space4),
    Text(title, style: theme.textTheme.titleSmall),
    for (final line in lines)
      Padding(
        padding: const EdgeInsets.only(top: DesignTokens.space1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('•  '),
            Expanded(child: Text(line)),
          ],
        ),
      ),
  ];

  static String _problemText(
    OutsideAssistantProblem problem, {
    required bool deciding,
  }) => switch (problem) {
    OutsideAssistantProblem.sessionEnded =>
      'Your sign-in has ended. Sign in again, then start connecting again from '
          'your assistant. Nothing was shared.',
    OutsideAssistantProblem.gone =>
      'This request was already used, has run out, or belongs to another '
          'account. Go back to your assistant and start again.',
    OutsideAssistantProblem.unavailable =>
      'Connecting an assistant is not available right now. Nothing was shared.',
    OutsideAssistantProblem.failed =>
      'The server could not do it. Nothing was shared. Try again later.',
    OutsideAssistantProblem.unconfirmed when deciding =>
      'No answer arrived, so we do not know whether it was connected. Look in '
          'Settings, under Connected assistants, before you try again.',
    OutsideAssistantProblem.unconfirmed =>
      'No answer arrived. Nothing was shared. Check your connection, then '
          'start again from your assistant.',
  };
}
