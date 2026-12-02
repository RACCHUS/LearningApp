import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/support_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens an address outside the app; false when that fails.
final supportLinkOpenerProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// The one place LearningApp mentions voluntary support (`support.donations`,
/// MKT-103). It lives in Settings, never in Learn, Library, Progress or a
/// study session, and never prompts. It renders nothing unless the switch is
/// on and the server returns a payment page.
class SupportLinkTile extends ConsumerWidget {
  const SupportLinkTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(supportLinkProvider).valueOrNull;
    if (link == null) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 32),
        ListTile(
          key: const Key('settings-support-link'),
          leading: const Icon(Icons.volunteer_activism_outlined),
          title: const Text('Support LearningApp'),
          subtitle: const Text(
            'A voluntary contribution, paid on Stripe\'s page. It is not a '
            'charitable donation and is not tax-deductible. It unlocks '
            'nothing: LearningApp works the same either way.',
          ),
          trailing: const Icon(Icons.open_in_new),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            final opened = await ref.read(supportLinkOpenerProvider)(link);
            if (!opened) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Could not open the payment page.'),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}
