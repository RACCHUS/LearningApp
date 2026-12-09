import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/data/help_topics.dart';
import 'package:learning_pwa/data/help_visual_guides.dart';
import 'package:learning_pwa/l10n/app_localizations.dart';
import 'package:learning_pwa/models/help_topic.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/help_search_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_topic_view.dart';
import 'package:learning_pwa/widgets/help/help_visual_directory.dart';

/// Opens Help. [initialTopicId] opens a topic straight away (for example
/// the zero state's "How learning works here" link); Back returns to the
/// Help home.
Future<void> showHelpCenter(BuildContext context, {String? initialTopicId}) {
  final width = MediaQuery.sizeOf(context).width;

  if (width < DesignTokens.breakpointTablet) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.9,
        child: HelpCenterSheet(initialTopicId: initialTopicId),
      ),
    );
  }

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.82,
        ),
        child: SizedBox(
          width: 560,
          child: HelpCenterSheet(initialTopicId: initialTopicId),
        ),
      ),
    ),
  );
}

/// Whether the switch a Help topic is about is on (fails closed).
final helpTopicFeatureEnabledProvider = Provider.family<bool, String>((ref, key) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    key,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

class HelpCenterSheet extends ConsumerStatefulWidget {
  final String? initialTopicId;

  const HelpCenterSheet({super.key, this.initialTopicId});

  @override
  ConsumerState<HelpCenterSheet> createState() => _HelpCenterSheetState();
}

class _HelpCenterSheetState extends ConsumerState<HelpCenterSheet> {
  static const _searchService = HelpSearchService();

  final _searchController = TextEditingController();
  String _query = '';
  HelpTopic? _selectedTopic;
  // A new visitor can find illustrated Help without knowing how to read.
  bool _pictureMode = true;

  /// Help topics, without those about a switch that is off (or not known).
  List<HelpTopic> _visibleTopics() {
    try {
      return [
        for (final t in helpTopics)
          if (t.featureKey == null || ref.watch(helpTopicFeatureEnabledProvider(t.featureKey!))) t,
      ];
    } on StateError {
      // No ProviderScope in isolated tests: switch-gated topics stay hidden.
      return [for (final t in helpTopics) if (t.featureKey == null) t];
    }
  }

  @override
  void initState() {
    super.initState();
    final initialId = widget.initialTopicId;
    if (initialId != null) {
      for (final topic in helpTopics) {
        if (topic.id == initialId) _selectedTopic = topic;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final profile = ref.read(preReaderProvider);
        if (profile.enabled) {
          setState(() => _pictureMode = true);
          if (profile.autoSpeakScreens) _speakHelpPrompt();
        }
      } catch (_) {
        // Gracefully ignore missing ProviderScope in isolated tests
      }
    });
  }

  static const _helpIntro =
      'Need help? Pictures are shown below. '
      'Tap a picture to open its instructions. '
      'Tap the speaker below any picture to hear what it means. '
      'You can also use the search box, or switch to written help.';

  void _speakHelpPrompt() {
    try {
      ref.read(preReaderProvider.notifier).speak(_helpIntro);
    } catch (_) {
      // A missing speech provider must never prevent reading Help.
    }
  }

  void _listenTopic(HelpTopic topic) {
    try {
      final guide = helpVisualGuideFor(topic);
      ref.read(preReaderProvider.notifier).speak(
        topic.title + '. ' + guide.narration,
      );
    } catch (_) {
      // Pictures and written steps remain usable without speech.
    }
  }

  void _listenTopicStep(HelpTopic topic, int index) {
    final guide = helpVisualGuideFor(topic);
    if (index < 0 || index >= guide.steps.length) return;
    try {
      ref.read(preReaderProvider.notifier).speak(
        guide.steps[index].spokenInstruction,
      );
    } catch (_) {
      // A missing audio engine must not throw from the Help UI.
    }
  }

  bool get _autoSpeakTopic {
    try {
      final profile = ref.read(preReaderProvider);
      return profile.enabled && profile.autoSpeakScreens;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openTopic(HelpTopic topic) {
    setState(() => _selectedTopic = topic);
  }

  void _closeHelpAndPush(String route) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => router.push(route));
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedTopic;
    if (selected != null) {
      return Column(
        children: [
          _HelpHeader(onClose: () => Navigator.of(context).pop()),
          const Divider(height: 1),
          Expanded(
            child: HelpTopicView(
              key: Key('help-topic-view-${selected.id}'),
              topic: selected,
              autoSpeakOnOpen: _autoSpeakTopic,
              pictureFirst: _pictureMode,
              onListen: () => _listenTopic(selected),
              onListenStep: (index) => _listenTopicStep(selected, index),
              onBack: () => setState(() => _selectedTopic = null),
              onAction: selected.actionRoute == null
                  ? null
                  : () => _closeHelpAndPush(selected.actionRoute!),
            ),
          ),
        ],
      );
    }

    final topics = _visibleTopics();
    final results = _searchService.search(topics, _query);
    final isSearching = _query.trim().isNotEmpty;

    return Column(
      children: [
        _HelpHeader(onClose: () => Navigator.of(context).pop()),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.space4,
            DesignTokens.space2,
            DesignTokens.space4,
            DesignTokens.space2,
          ),
          child: SizedBox(
            width: double.infinity,
            height: 60,
            child: FilledButton.tonalIcon(
              key: const Key('help-picture-mode-button'),
              onPressed: () => setState(() => _pictureMode = !_pictureMode),
              icon: Icon(
                _pictureMode
                    ? Icons.article_outlined
                    : Icons.image_outlined,
                size: 32,
              ),
              label: Text(
                _pictureMode
                    ? 'Written Help and Search'
                    : 'Picture and Spoken Help',
              ),
            ),
          ),
        ),
        if (_pictureMode)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DesignTokens.space4,
              vertical: DesignTokens.space2,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tap a picture to get help. Listen using the speaker below it.',
                  ),
                ),
                IconButton(
                  key: const Key('help-picture-instructions'),
                  tooltip: 'Hear how picture help works',
                  onPressed: _speakHelpPrompt,
                  icon: const Icon(Icons.volume_up_rounded, size: 32),
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.space4,
            DesignTokens.space2,
            DesignTokens.space4,
            DesignTokens.space3,
          ),
          child: TextField(
            key: const Key('help-search'),
            controller: _searchController,
            onChanged: (value) => setState(() {
              _query = value;
              if (value.trim().isNotEmpty) _pictureMode = false;
            }),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search help',
              hintText: 'Timer, progress, goals...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.clear),
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _pictureMode
              ? HelpVisualDirectory(
                  topics: topics,
                  onOpen: _openTopic,
                  onListen: _listenTopic,
                )
              : results.isEmpty
                  ? _NoHelpResults(
                      onOpenSettings: () => _closeHelpAndPush('/settings'),
                    )
                  : isSearching
                      ? _SearchResults(
                          topics: results,
                          onOpen: _openTopic,
                        )
                      : _CategoryResults(
                          topics: results,
                          onOpen: _openTopic,
                        ),
        ),
      ],
    );
  }
}

class _HelpHeader extends ConsumerWidget {
  final VoidCallback onClose;

  const _HelpHeader({required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.space4,
        DesignTokens.space3,
        DesignTokens.space2,
        DesignTokens.space2,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n?.actionHelp ?? 'Help',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          IconButton(
            key: const Key('help-audio-guide'),
            tooltip: 'Hear instructions',
            onPressed: () {
              ref.read(preReaderProvider.notifier).speak(
                _HelpCenterSheetState._helpIntro,
              );
            },
            icon: const Icon(Icons.volume_up),
          ),
          IconButton(
            key: const Key('help-close'),
            tooltip: l10n != null ? l10n.actionClose : 'Close help',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  final List<HelpTopic> topics;
  final ValueChanged<HelpTopic> onOpen;

  const _SearchResults({required this.topics, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      key: const Key('help-search-results'),
      padding: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
      itemCount: topics.length,
      itemBuilder: (context, index) {
        final topic = topics[index];
        return ListTile(
          key: Key('help-result-${topic.id}'),
          title: Text(topic.title),
          subtitle: Text(topic.summary),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onOpen(topic),
        );
      },
    );
  }
}

class _CategoryResults extends StatelessWidget {
  final List<HelpTopic> topics;
  final ValueChanged<HelpTopic> onOpen;

  const _CategoryResults({required this.topics, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = HelpCategory.values
        .where((category) => topics.any((topic) => topic.category == category))
        .toList();

    return ListView.builder(
      key: const Key('help-category-results'),
      padding: const EdgeInsets.only(bottom: DesignTokens.space5),
      itemCount: categories.length,
      itemBuilder: (context, categoryIndex) {
        final category = categories[categoryIndex];
        final categoryTopics =
            topics.where((topic) => topic.category == category).toList();

        return Padding(
          padding: const EdgeInsets.only(top: DesignTokens.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.space4,
                  vertical: DesignTokens.space1,
                ),
                child: Text(
                  category.label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ...categoryTopics.map(
                (topic) => ListTile(
                  key: Key('help-topic-row-${topic.id}'),
                  title: Text(topic.title),
                  subtitle: Text(topic.summary),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onOpen(topic),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NoHelpResults extends StatelessWidget {
  final VoidCallback onOpenSettings;

  const _NoHelpResults({required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: DesignTokens.space3),
            Text(
              'No help topics matched that search.',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: DesignTokens.space2),
            Text(
              'Try a shorter phrase or open Settings to browse available controls.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: DesignTokens.space4),
            OutlinedButton(
              key: const Key('help-no-results-settings'),
              onPressed: onOpenSettings,
              child: const Text('Open Settings'),
            ),
          ],
        ),
      ),
    );
  }
}
