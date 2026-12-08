import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/pathways/pathway_texts.dart';
import '../../models/pathways/training_links.dart';
import '../../providers/pathway_directory_provider.dart';
import '../../theme/design_tokens.dart';

/// Occupation page → **Training, certifications and licenses** (next steps
/// plan §4.4–§4.5, NS-7). Links to the official lists for this job and the
/// learner's chosen state; never says what a license requires.
class TrainingForOccupationSection extends ConsumerStatefulWidget {
  const TrainingForOccupationSection({super.key, required this.occupationCode});

  final String occupationCode;

  @override
  ConsumerState<TrainingForOccupationSection> createState() => _TrainingForOccupationSectionState();
}

class _TrainingForOccupationSectionState extends ConsumerState<TrainingForOccupationSection> {
  /// Florida first (plan decision 4); the learner can pick another state.
  String _state = 'FL';

  Future<void> _open(String link) async {
    try {
      if (await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(PathwayTexts.linkCopied)));
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(pathwayDirectoryEnabledProvider)) return const SizedBox.shrink();
    final links = TrainingLinks.forCode(widget.occupationCode);
    if (links == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final stateName = PathwayTexts.states[_state] ?? _state;
    Widget link(String key, String label, String url) => Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: Key(key),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(label),
            onPressed: () => _open(url),
          ),
        );
    return Column(
      key: const Key('training-for-occupation'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(PathwayTexts.trainingHereTitle,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: DesignTokens.space1),
        Text(PathwayTexts.trainingHereNote, style: theme.textTheme.bodySmall),
        const SizedBox(height: DesignTokens.space2),
        DropdownButtonFormField<String>(
          key: const Key('training-state'),
          initialValue: _state,
          isExpanded: true,
          decoration: const InputDecoration(labelText: PathwayTexts.trainingStateLabel),
          items: [
            for (final e in PathwayTexts.states.entries)
              if (TrainingLinks.states.contains(e.key)) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => _state = v ?? _state),
        ),
        link('training-link-programs', PathwayTexts.trainingProgramsIn(stateName), links.training(_state)),
        link('training-link-licenses', PathwayTexts.licensesIn(stateName), links.licenses(_state)),
        link('training-link-certifications', PathwayTexts.certificationsLink, links.certifications),
        link('training-link-overview', PathwayTexts.trainingOverviewLink, links.overview),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('training-link-apprenticeships'),
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: const Text(PathwayTexts.trainingMoreLink),
            onPressed: () => context.push('/training-apprenticeships'),
          ),
        ),
        Text(PathwayTexts.trainingCredit, style: theme.textTheme.bodySmall),
        const SizedBox(height: DesignTokens.space5),
      ],
    );
  }
}
