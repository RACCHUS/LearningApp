import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_group_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/people/group_tools.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

final _invitePreviewProvider =
    FutureProvider.autoDispose.family<InvitePreview?, String>((ref, code) async {
  if (!ref.watch(peopleFeatureEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return null;
  }
  return ref.read(peopleServiceProvider).previewInvite(code);
});

/// Whether the group is a team in an organisation (its courses are then the
/// only ones that can be shared) or a study group. Asked whatever the Phase 3
/// switches say, so the person always sees a team's limits before joining; a
/// failure leaves the Phase 2 screen, and the server still enforces them.
final _inviteLimitsProvider =
    FutureProvider.autoDispose.family<InviteLimits?, String>((ref, code) async {
  if (!ref.watch(peopleFeatureEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return null;
  }
  try {
    return await ref.read(peopleServiceProvider).loadInviteLimits(code);
  } catch (_) {
    return null;
  }
});

/// `/progress/people/join?code=…`: who invites you, what joining means, and
/// your yes. Nothing is shared until the person chooses to.
class JoinGroupScreen extends ConsumerWidget {
  const JoinGroupScreen({super.key, required this.code});

  final String? code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(peopleFeatureEnabledProvider);
    final hasAccount = ref.watch(peopleAccountReadyProvider);
    final c = code?.trim() ?? '';
    Widget body;
    if (!enabled && ref.watch(siteFeatureSnapshotPendingProvider)) {
      body = const Center(child: CircularProgressIndicator());
    } else if (!enabled) {
      body = const Text("People isn't available right now.",
          key: ValueKey('people-off'));
    } else if (!hasAccount) {
      body = const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PeopleSignInNote(),
          SizedBox(height: DesignTokens.space3),
          Text('After signing in, open the invitation link again.'),
        ],
      );
    } else if (c.isEmpty) {
      body = Text(peopleProblemText(const _Invalid()));
    } else {
      body = ref.watch(_invitePreviewProvider(c)).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(peopleProblemText(e)),
            data: (p) => p == null ? const SizedBox.shrink() : _JoinBody(code: c, preview: p),
          );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Join a group'),
        actions: const [HelpAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: DesignTokens.maxCardWidth),
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}

class _Invalid implements Exception {
  const _Invalid();
}

class _JoinBody extends ConsumerStatefulWidget {
  const _JoinBody({required this.code, required this.preview});

  final String code;
  final InvitePreview preview;

  @override
  ConsumerState<_JoinBody> createState() => _JoinBodyState();
}

class _JoinBodyState extends ConsumerState<_JoinBody> {
  final _name = TextEditingController();
  ShareChoiceValue _share = const ShareChoiceValue(share: false);

  /// Until the person picks, the share starts from the group's kind: a
  /// team's courses all ticked, a study group sharing everything.
  bool _picked = false;
  bool _isParent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The account name may still be loading; fill it in if nothing is typed.
    ref.listenManual<AsyncValue<String?>>(displayNameProvider, (_, next) {
      final name = next.valueOrNull;
      if (name != null && _name.text.isEmpty) _name.text = name;
    }, fireImmediately: true);
  }

  InvitePreview get p => widget.preview;

  /// A teenager joining their parent's group shares everything with it.
  bool get _teenWithParent => p.age == AgeBand.teen && p.offersLearns;

  InviteLimits? get _limits =>
      ref.watch(_inviteLimitsProvider(widget.code)).valueOrNull;

  bool get _isTeam => _limits?.limited ?? false;

  bool get _studyGroup =>
      (_limits?.studyGroup ?? false) && ref.watch(peopleGroupToolsEnabledProvider);

  ShareChoiceValue get _shareNow {
    if (_picked) return _share;
    if (_isTeam) {
      return ShareChoiceValue(
          share: true, everything: false, courses: {..._limits!.courses});
    }
    if (_studyGroup) return const ShareChoiceValue(share: true);
    return _share;
  }

  void _pick(ShareChoiceValue v) => setState(() {
        _picked = true;
        _share = v;
      });

  Future<void> _join() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Say what to call you in this group.');
      return;
    }
    if (p.fromGuardian && !_isParent) {
      setState(() => _error = 'Confirm that ${p.inviterName} is your parent or guardian.');
      return;
    }
    final share = _teenWithParent ? const ShareChoiceValue(share: true) : _shareNow;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(peopleServiceProvider).acceptInvite(
            code: widget.code,
            displayName: _name.text.trim(),
            share: share.share,
            everything: share.everything,
            courses: share.courses.toList(),
            confirmGuardian: p.fromGuardian && _isParent,
          );
      ref.invalidate(peopleOverviewProvider);
      if (mounted) context.go('/progress/people');
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = peopleProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    switch (p.status) {
      case 'invalid':
        return const Text(
            'This invitation has ended or was already used. Ask for a new link.',
            key: ValueKey('people-join-invalid'));
      case 'own_invite':
        return const Text(
            'This is your own invitation. Send the link to the person you want to invite.');
      case 'already_member':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("You're already in this group."),
            const SizedBox(height: DesignTokens.space3),
            FilledButton(
              onPressed: () => context.go('/progress/people'),
              child: const Text('Open People'),
            ),
          ],
        );
    }
    if (p.needs == 'age') {
      // Saying your age changes what the invitation needs. Refresh once,
      // keeping this form on screen, so nothing typed later is rebuilt away.
      return AgeQuestionCard(
        onSaved: (_) => ref.invalidate(_invitePreviewProvider(widget.code)),
      );
    }
    // The server sets fromGuardian only for a teenager opening a parent's
    // invitation; joining it links them once they confirm.
    final parentLink = p.fromGuardian;
    if (p.needs == 'parent') {
      return const Text(
          'To join, a parent or guardian of yours needs to be in this group '
          'first. Ask them to invite you.',
          key: ValueKey('people-join-needs-parent'));
    }
    return Column(
      key: const ValueKey('people-join-form'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${p.inviterName} invites you to ${p.groupName}.',
            style: theme.textTheme.titleMedium),
        if (_isTeam) ...[
          const SizedBox(height: DesignTokens.space2),
          Text(
            '${p.groupName} is a team of ${_limits!.organisationName} '
            '(${organisationKindLabel(_limits!.organisationKind)}).',
            key: const ValueKey('people-join-team'),
          ),
        ],
        const SizedBox(height: DesignTokens.space2),
        Text(p.offersLearns && p.offersManages
            ? 'Everyone here can share their progress and help each other.'
            : p.offersLearns
                ? '${p.inviterName} will see the progress you share and can suggest what to study.'
                : "You'll see the progress people here share with you, and can suggest what to study."),
        const SizedBox(height: DesignTokens.space3),
        TextField(
          key: const ValueKey('people-join-name'),
          controller: _name,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Your name in this group'),
        ),
        if (parentLink)
          CheckboxListTile(
            key: const ValueKey('people-join-is-parent'),
            contentPadding: EdgeInsets.zero,
            value: _isParent,
            onChanged: (v) => setState(() => _isParent = v ?? false),
            title: Text('${p.inviterName} is my parent or guardian'),
          ),
        if (p.offersLearns) ...[
          const SizedBox(height: DesignTokens.space2),
          Text('What to share', style: theme.textTheme.titleSmall),
          if (_isTeam) ...[
            Text(
              '${_limits!.organisationName} sees only the courses you tick, and '
              "only what helps you learn. It isn't for grading, hiring or discipline.",
            ),
            TeamShareChoice(
              courses: _limits!.courses,
              value: _shareNow,
              onChanged: _pick,
            ),
          ] else ...[
            if (_studyGroup && !_teenWithParent)
              const Text(
                'Everyone in a study group shares their progress with each other. '
                'You can change this at any time.',
                key: ValueKey('people-join-study-group'),
              ),
            ShareChoice(
              value: _shareNow,
              onlyEverything: _teenWithParent,
              onChanged: _pick,
            ),
          ],
        ],
        const SizedBox(height: DesignTokens.space2),
        Text(_teenWithParent
            ? 'To leave the group later, ask your parent or guardian.'
            : 'You can stop sharing or leave the group at any time.'),
        if (_error != null) ...[
          const SizedBox(height: DesignTokens.space2),
          Semantics(liveRegion: true, child: Text(_error!)),
        ],
        const SizedBox(height: DesignTokens.space3),
        FilledButton(
          key: const ValueKey('people-join-button'),
          onPressed: _busy || !_shareNow.isComplete ? null : _join,
          child: const Text('Join'),
        ),
      ],
    );
  }
}
