import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/account_deletion_provider.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/services/account/account_deletion_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// What the server does, in plain words. The full list and the reasons are in
/// `docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md`; change both together.
const deletedWithAccount = [
  'Your profile, sign-in and sessions on every device.',
  'Your progress, review schedule, XP, achievements, reminders and analytics '
      'choices.',
  'Private goals, lessons, cards, questions, courses, study sets and word '
      'lists you made, including ones you made public yourself.',
  'Your outside resources, community questions, answers and votes, and '
      'contributions that were not published.',
];

const keptWithoutAccount = [
  'Goals that were approved or published for everyone, with their content.',
  'Lessons you contributed that were published under a Creative Commons '
      'licence.',
  'Reviewed exam questions, and concepts that other content or other '
      'learners use.',
  'Reports, corrections and suggestions you sent to staff. Their text stays '
      'as you wrote it.',
  'Usage totals and staff records, without your account.',
  'If you were verified as an educator or reviewed one: an audit record with '
      'your account ID, but no name or email.',
];

/// Settings › Delete my account (`account.self_service_deletion`).
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _confirmation = TextEditingController();
  bool _busy = false;
  AccountDeletionProblem? _problem;

  /// Set once the account is gone.
  String? _deletedUserId;
  bool _deviceCleared = false;

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  bool get _confirmed =>
      _confirmation.text.trim() == AccountDeletionService.confirmationWord;

  Future<void> _delete(String userId) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final cleared = await ref
          .read(accountDeletionServiceProvider)
          .deleteMyAccount(confirmation: _confirmation.text.trim());
      if (!mounted) return;
      setState(() {
        _deletedUserId = userId;
        _deviceCleared = cleared;
      });
    } on AccountDeletionException catch (error) {
      if (mounted) setState(() => _problem = error.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutToSignIn() async {
    await ref.read(authProvider.notifier).signOut();
    if (mounted) context.go('/login');
  }

  Future<void> _finish() async {
    // Parts of the app still running may have saved something again.
    await ref.read(accountDeletionServiceProvider).clearDevice(_deletedUserId!);
    if (!mounted) return;
    if (!ref.read(appRestartProvider)()) context.go('/learn');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    return PopScope(
      canPop: !_busy && _deletedUserId == null,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Delete my account'),
          automaticallyImplyLeading: _deletedUserId == null,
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
                child: _deletedUserId != null
                    ? _done()
                    : !ref.watch(accountDeletionEnabledProvider)
                    ? const Text(
                        'Deleting your account here is planned and not yet '
                        'connected.',
                        key: ValueKey('delete-account-planned'),
                      )
                    : auth is AuthSuccess
                    ? _form(auth)
                    : const Text(
                        'You are not signed in, so there is no account to '
                        'delete. To remove what LearningApp saved in this '
                        'browser, clear its site data in your browser '
                        'settings.',
                        key: ValueKey('delete-account-signed-out'),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(AuthSuccess auth) {
    final theme = Theme.of(context);
    final email = auth.user.email;
    final isGuest = auth.user.isAnonymous;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isGuest || email == null || email.isEmpty
              ? 'This permanently deletes your guest account. It cannot be '
                    'undone.'
              : 'This permanently deletes the account $email. It cannot be '
                    'undone.',
          key: const ValueKey('delete-account-which'),
          style: theme.textTheme.titleMedium,
        ),
        ..._section('Deleted', deletedWithAccount),
        ..._section('Kept, without your name or email', keptWithoutAccount),
        ..._section('On this device', const [
          'Removed: everything LearningApp saved here for you, including work '
              'you did here without signing in.',
          'Stays: how the app looks and sounds, and data of another account '
              'that was used here.',
          'On other devices, clear the site data for LearningApp yourself.',
        ]),
        const SizedBox(height: DesignTokens.space3),
        const Text(
          'Backups made before the deletion still contain your account until '
          'those backups are deleted.',
        ),
        const SizedBox(height: DesignTokens.space5),
        TextField(
          key: const ValueKey('delete-account-confirmation'),
          controller: _confirmation,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText:
                'Type ${AccountDeletionService.confirmationWord} to confirm',
            border: OutlineInputBorder(),
          ),
        ),
        if (_problem case final problem?) ...[
          const SizedBox(height: DesignTokens.space4),
          Semantics(
            liveRegion: true,
            child: Text(
              _problemText(problem),
              key: const ValueKey('delete-account-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          if (problem == AccountDeletionProblem.recentSignInRequired ||
              problem == AccountDeletionProblem.sessionEnded && !isGuest) ...[
            const SizedBox(height: DesignTokens.space2),
            OutlinedButton(
              key: const ValueKey('delete-account-sign-in-again'),
              onPressed: _signOutToSignIn,
              child: const Text('Sign out and sign in again'),
            ),
          ],
        ],
        const SizedBox(height: DesignTokens.space4),
        Wrap(
          spacing: DesignTokens.space2,
          runSpacing: DesignTokens.space2,
          children: [
            FilledButton(
              key: const ValueKey('delete-account-submit'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: _confirmed && !_busy
                  ? () => _delete(auth.user.id)
                  : null,
              child: Text(_busy ? 'Deleting…' : 'Delete my account'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => context.canPop()
                        ? context.pop()
                        : context.go('/settings'),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _done() => Column(
    key: const ValueKey('delete-account-done'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          'Your account was deleted.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      const SizedBox(height: DesignTokens.space3),
      Text(
        _deviceCleared
            ? 'You are signed out, and what LearningApp saved here for you was '
                  'removed.'
            : 'You are signed out, but some data could not be removed from '
                  'this device. Clear the site data for LearningApp in your '
                  'browser settings.',
      ),
      const SizedBox(height: DesignTokens.space4),
      FilledButton(
        key: const ValueKey('delete-account-finish'),
        onPressed: _finish,
        child: const Text('Continue without an account'),
      ),
    ],
  );

  List<Widget> _section(String title, List<String> lines) => [
    const SizedBox(height: DesignTokens.space4),
    Text(title, style: Theme.of(context).textTheme.titleSmall),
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

  static String _problemText(AccountDeletionProblem problem) =>
      switch (problem) {
        AccountDeletionProblem.recentSignInRequired =>
          'Nothing was deleted. For your security, sign in again, then come '
              'back here within 15 minutes.',
        AccountDeletionProblem.sessionEnded =>
          'Nothing was deleted. Your session has ended.',
        AccountDeletionProblem.storedFilesRemain =>
          'Nothing was deleted. Your account still has Excel practice files '
              'in storage, and only the operator of LearningApp can remove '
              'them. Ask the operator to delete your account.',
        AccountDeletionProblem.unavailable =>
          'Nothing was deleted. Deleting your account here is switched off '
              'right now.',
        AccountDeletionProblem.failed =>
          'Nothing was deleted. The server could not do it. Try again later.',
        AccountDeletionProblem.unconfirmed =>
          'No answer arrived, so we do not know whether your account was '
              'deleted. Check your connection and try again. That is safe even '
              'if the account is already gone.',
      };
}
