import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/child_profile_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/router_provider.dart';
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:learning_pwa/services/people/family_device.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// Words for refusals from the children's profile functions and the device.
String childProfileProblemText(Object error, {String name = 'this child'}) {
  final code = switch (error) {
    PeopleProblem(:final code) => code,
    FamilyDeviceProblem(:final code) => code,
    _ => '',
  };
  return switch (code) {
    'too_old' =>
      'Children 13 and over can have their own account. Invite them to a group in People instead.',
    'too_many' => "You have as many children's profiles as one account can have.",
    'consent_required' => 'Tick the box to agree first.',
    'bad_birth_month' => 'Check the month and year of birth.',
    'bad_name' => 'Enter a first name or nickname.',
    'age_needed' => 'Say when you were born first.',
    'adults_only' => 'Only people 18 and over can do this.',
    'recent_sign_in_required' || 'session_ended' =>
      'For safety, sign in again, then delete.',
    'feature_disabled' => "Children's profiles aren't available right now.",
    'already_started' => 'This profile is already on a device.',
    'invalid_code' || 'fresh_guest_required' || 'no_session' =>
      "Couldn't start the profile. Sign in again and choose Set up on this device.",
    'not_on_this_device' => "$name's profile is on another device.",
    'sign_in_lost' =>
      "This device no longer has $name's sign-in. To use it here, delete the profile and add $name again.",
    _ => "That didn't work. Check your connection and try again.",
  };
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December',
];

/// The notice the parent reads before consenting (plan §13). Its version is
/// the server's `child_profiles_notice_version()`; change both together and
/// only with the owner's approval of the words.
const childProfileNotice =
    "LearningApp keeps your child's learning progress (lessons finished, "
    'answers marked right or wrong, and when they studied) so they can pick up '
    'where they left off and you can see how they are doing. We keep the name '
    'you type and the month and year of birth. We don\'t show anything about '
    'your child to anyone but you, we don\'t use analytics on their profile, '
    "and we don't send it to any other company except the services that host "
    'the app. You can see their progress and delete their profile and '
    'everything in it at any time. If neither of you uses the profile for 12 '
    'months, we delete it.';

const childProfileConsent =
    "I am this child's parent or legal guardian, and I agree to LearningApp "
    "keeping this child's learning progress as described.";

/// Children's profiles in People (plan CP-1 §7), for adults. Shown while the
/// switch is on, and whenever the parent has profiles, so they can always see
/// and delete them.
class ChildProfilesCard extends ConsumerWidget {
  const ChildProfilesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(childProfilesOverviewProvider).valueOrNull;
    if (overview == null ||
        (!overview.enabled && overview.profiles.isEmpty)) {
      return const SizedBox.shrink();
    }
    final stored = {
      for (final c in ref.watch(storedChildrenProvider).valueOrNull ?? const <StoredChild>[])
        c.childId,
    };
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('child-profiles-card'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Children's profiles", style: theme.textTheme.titleMedium),
            const SizedBox(height: DesignTokens.space1),
            Text(
              "Children under 13 can learn on this device with a profile you "
              "create. They don't need an email or a password.",
              style: theme.textTheme.bodySmall,
            ),
            for (final p in overview.profiles)
              _ChildRow(
                profile: p,
                onThisDevice: p.childId != null && stored.contains(p.childId),
                canStart: overview.enabled,
              ),
            if (overview.enabled && overview.age == AgeBand.adult) ...[
              const SizedBox(height: DesignTokens.space3),
              FilledButton.icon(
                key: const ValueKey('child-profiles-add'),
                onPressed: () => _addChild(context, ref, overview.noticeVersion),
                icon: const Icon(Icons.child_care_outlined),
                label: const Text('Add a child'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _addChild(
      BuildContext context, WidgetRef ref, String noticeVersion) async {
    final created = await showDialog<(ChildProfileCode, String)>(
      context: context,
      builder: (_) => AddChildDialog(noticeVersion: noticeVersion),
    );
    if (created == null || !context.mounted) return;
    ref.invalidate(childProfilesOverviewProvider);
    await startChildOnThisDevice(context, ref, created.$1.code, created.$2);
  }
}

/// Asks, then signs the parent out and starts the child's profile here.
Future<void> startChildOnThisDevice(
    BuildContext context, WidgetRef ref, String code, String name) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('child-start-dialog'),
      title: Text("Start $name's profile on this device"),
      content: const Text(
          'You will be signed out. To come back to your account, sign in again.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now')),
        FilledButton(
            key: const ValueKey('child-start-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start')),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  // Signing out replaces this screen; keep what is needed afterwards.
  final messenger = ScaffoldMessenger.of(context);
  final router = ref.read(routerProvider);
  final device = ref.read(familyDeviceProvider);
  final revision = ref.read(childStatusRevisionProvider.notifier);
  try {
    await device.startProfile(code: code, name: name);
    revision.state++;
    router.go('/learn');
  } catch (e) {
    router.go('/login');
    messenger.showSnackBar(
        SnackBar(content: Text(childProfileProblemText(e, name: name))));
  }
}

class _ChildRow extends ConsumerWidget {
  const _ChildRow({
    required this.profile,
    required this.onThisDevice,
    required this.canStart,
  });

  final ChildProfile profile;
  final bool onThisDevice;
  final bool canStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final where = onThisDevice
        ? 'On this device'
        : p.started
            ? 'On another device'
            : 'Not set up yet';
    final studied = p.daysLast7 == 1
        ? 'studied on 1 day in the last 7'
        : 'studied on ${p.daysLast7} days in the last 7';
    return ListTile(
      key: ValueKey('child-profile-${p.id}'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.child_care_outlined),
      title: Text(p.displayName),
      subtitle: Text('Age ${p.ageYears} · $where${p.started ? ' · $studied' : ''}'),
      trailing: PopupMenuButton<String>(
        key: ValueKey('child-profile-menu-${p.id}'),
        tooltip: 'Options for ${p.displayName}',
        onSelected: (v) => _act(context, ref, v),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'see', child: Text("See ${p.displayName}'s progress")),
          if (onThisDevice)
            PopupMenuItem(value: 'open', child: Text("Open ${p.displayName}'s profile")),
          if (!p.started && canStart)
            const PopupMenuItem(value: 'setup', child: Text('Set up on this device')),
          if (canStart) const PopupMenuItem(value: 'rename', child: Text('Rename')),
          PopupMenuItem(value: 'delete', child: Text("Delete ${p.displayName}'s profile")),
        ],
      ),
      onTap: () => context.push('/progress/people/child/${p.id}'),
    );
  }

  Future<void> _act(BuildContext context, WidgetRef ref, String action) async {
    final p = profile;
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (action) {
        case 'see':
          await context.push('/progress/people/child/${p.id}');
        case 'open':
          final router = ref.read(routerProvider);
          final revision = ref.read(childStatusRevisionProvider.notifier);
          await ref.read(familyDeviceProvider).openProfile(p.childId!);
          revision.state++;
          router.go('/learn');
        case 'setup':
          final code = await ref.read(childProfileServiceProvider).renewCode(p.id);
          if (context.mounted) {
            await startChildOnThisDevice(context, ref, code.code, p.displayName);
          }
        case 'rename':
          final name = await showDialog<String>(
            context: context,
            builder: (_) => _RenameDialog(current: p.displayName),
          );
          if (name == null) return;
          await ref.read(childProfileServiceProvider).rename(p.id, name);
          ref.invalidate(childProfilesOverviewProvider);
        case 'delete':
          final yes = await showDialog<bool>(
            context: context,
            builder: (_) => DeleteChildDialog(name: p.displayName),
          );
          if (yes != true) return;
          final childId = await ref.read(childProfileServiceProvider).delete(p.id);
          if (childId != null) {
            await ref.read(familyDeviceProvider).forget(childId);
            await LocalAccountData(hive: ref.read(hiveServiceProvider))
                .clearOnly(childId);
          }
          ref.invalidate(childProfilesOverviewProvider);
          ref.invalidate(storedChildrenProvider);
          messenger.showSnackBar(
              SnackBar(content: Text("${p.displayName}'s profile was deleted.")));
      }
    } catch (e) {
      ref.invalidate(storedChildrenProvider);
      messenger.showSnackBar(
          SnackBar(content: Text(childProfileProblemText(e, name: p.displayName))));
    }
  }
}

/// Name, month and year of birth, the notice and the consent. Returns the new
/// profile's code and name.
class AddChildDialog extends ConsumerStatefulWidget {
  const AddChildDialog({super.key, required this.noticeVersion});

  final String noticeVersion;

  @override
  ConsumerState<AddChildDialog> createState() => _AddChildDialogState();
}

class _AddChildDialogState extends ConsumerState<AddChildDialog> {
  final _name = TextEditingController();
  final _year = TextEditingController();
  int? _month;
  bool _consent = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final year = int.tryParse(_year.text.trim());
    if (name.isEmpty) {
      setState(() => _message = 'Enter a first name or nickname.');
      return;
    }
    if (_month == null || year == null) {
      setState(() => _message = 'Check the month and year of birth.');
      return;
    }
    if (!_consent) {
      setState(() => _message = 'Tick the box to agree first.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final code = await ref.read(childProfileServiceProvider).create(
            displayName: name,
            birthYear: year,
            birthMonth: _month!,
            consent: _consent,
            noticeVersion: widget.noticeVersion,
          );
      if (mounted) Navigator.pop(context, (code, name));
    } catch (e) {
      if (mounted) setState(() => _message = childProfileProblemText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const ValueKey('child-add-dialog'),
      title: const Text('Add a child'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('child-add-name'),
              controller: _name,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'First name or nickname'),
            ),
            Text('Month and year of birth', style: theme.textTheme.bodySmall),
            const SizedBox(height: DesignTokens.space2),
            Wrap(
              spacing: DesignTokens.space3,
              children: [
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<int>(
                    key: const ValueKey('child-add-month'),
                    isExpanded: true,
                    initialValue: _month,
                    decoration: const InputDecoration(labelText: 'Month'),
                    items: [
                      for (var i = 0; i < 12; i++)
                        DropdownMenuItem(value: i + 1, child: Text(_months[i])),
                    ],
                    onChanged: (v) => setState(() => _month = v),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    key: const ValueKey('child-add-year'),
                    controller: _year,
                    decoration: const InputDecoration(labelText: 'Year'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: DesignTokens.space3),
            Text(childProfileNotice, style: theme.textTheme.bodySmall),
            CheckboxListTile(
              key: const ValueKey('child-add-consent'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _consent,
              onChanged: (v) => setState(() => _consent = v ?? false),
              title: const Text(childProfileConsent),
            ),
            if (_message != null)
              Semantics(liveRegion: true, child: Text(_message!)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('child-add-save'),
          onPressed: _busy ? null : _save,
          child: const Text('Add a child'),
        ),
      ],
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.current});

  final String current;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: _name,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'First name or nickname'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () {
                final v = _name.text.trim();
                if (v.isNotEmpty) Navigator.pop(context, v);
              },
              child: const Text('Save')),
        ],
      );
}

/// Asks for DELETE before a profile and everything in it is deleted.
class DeleteChildDialog extends StatefulWidget {
  const DeleteChildDialog({super.key, required this.name});

  final String name;

  @override
  State<DeleteChildDialog> createState() => _DeleteChildDialogState();
}

class _DeleteChildDialogState extends State<DeleteChildDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const ValueKey('child-delete-dialog'),
        title: Text("Delete ${widget.name}'s profile"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("This deletes ${widget.name}'s profile and all of "
                "${widget.name}'s progress. It can't be undone. Type DELETE to "
                'confirm.'),
            TextField(
              key: const ValueKey('child-delete-typed'),
              controller: _typed,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('child-delete-confirm'),
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: _typed.text.trim() == 'DELETE'
                ? () => Navigator.pop(context, true)
                : null,
            child: const Text('Delete'),
          ),
        ],
      );
}
