import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/resume_provider.dart';

/// Asks, then deletes this browser's résumé for whoever is using the app.
/// True when it was deleted.
Future<bool> confirmAndDeleteResume(BuildContext context, WidgetRef ref) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(ResumeTexts.deleteTitle),
      content: const Text(ResumeTexts.deleteBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(ResumeTexts.cancel),
        ),
        FilledButton(
          key: const Key('resume-delete-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text(ResumeTexts.deleteConfirm),
        ),
      ],
    ),
  );
  if (yes != true) return false;
  await ref.read(resumeStoreProvider).delete(ref.read(resumeOwnerProvider));
  ref.read(resumeRevisionProvider.notifier).state++;
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(ResumeTexts.deleted)));
  }
  return true;
}

/// Settings row to delete a saved résumé. Shown whenever this browser keeps
/// one, whether or not `learning.resume_builder` is on: switching the builder
/// off must not leave a résumé nobody can remove.
class ResumeSettingsTile extends ConsumerWidget {
  const ResumeSettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(savedResumeProvider).valueOrNull != true) {
      return const SizedBox.shrink();
    }
    return ListTile(
      key: const Key('settings-delete-resume'),
      leading: Icon(
        Icons.delete_outline,
        color: Theme.of(context).colorScheme.error,
      ),
      title: const Text(ResumeTexts.delete),
      subtitle: const Text(ResumeTexts.settingsSubtitle),
      onTap: () => confirmAndDeleteResume(context, ref),
    );
  }
}

/// Before signing out: if this browser keeps a résumé, says it stays here and
/// who can open it, and offers to delete it. False to stay signed in.
Future<bool> confirmSignOutKeepsResume(
  BuildContext context,
  WidgetRef ref,
) async {
  final store = ref.read(resumeStoreProvider);
  bool saved;
  try {
    saved = store.ready && await store.has(ref.read(resumeOwnerProvider));
  } catch (_) {
    saved = false;
  }
  if (!saved || !context.mounted) return true;
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(ResumeTexts.signOutTitle),
      content: const Text(ResumeTexts.sharedDevice),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 'cancel'),
          child: const Text(ResumeTexts.cancel),
        ),
        TextButton(
          key: const Key('sign-out-delete-resume'),
          onPressed: () => Navigator.pop(context, 'delete'),
          child: const Text(ResumeTexts.signOutDeleteAndSignOut),
        ),
        FilledButton(
          key: const Key('sign-out-keep-resume'),
          onPressed: () => Navigator.pop(context, 'keep'),
          child: const Text(ResumeTexts.signOut),
        ),
      ],
    ),
  );
  if (choice == 'delete') {
    await ref.read(resumeStoreProvider).delete(ref.read(resumeOwnerProvider));
    ref.read(resumeRevisionProvider.notifier).state++;
    return true;
  }
  return choice == 'keep';
}
