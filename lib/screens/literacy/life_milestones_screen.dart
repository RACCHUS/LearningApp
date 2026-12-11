import 'package:flutter/material.dart';
import 'package:learning_pwa/widgets/help/spoken_help_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/pre_reader_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/literacy/dmv_exam_simulator_widget.dart';
import '../../widgets/literacy/ged_bridge_widget.dart';
import '../../widgets/literacy/uscis_civics_simulator_widget.dart';

/// Categories of life milestones on this hub.
enum LifeMilestoneCategory {
  /// 2025 USCIS Naturalization test & N-400 interview.
  citizenship,

  /// Florida FLHSMV Class E driver's license exam & MUTCD road signs.
  driverLicense,

  /// Adult Basic Education reading bridge for GED readiness.
  gedBridge,
}

/// Dedicated hub screen for high-stakes US life milestones designed for
/// oral-first and foundational learners.
class LifeMilestonesScreen extends ConsumerStatefulWidget {
  final LifeMilestoneCategory initialCategory;

  const LifeMilestonesScreen({
    super.key,
    this.initialCategory = LifeMilestoneCategory.citizenship,
  });

  @override
  ConsumerState<LifeMilestonesScreen> createState() =>
      _LifeMilestonesScreenState();
}

class _LifeMilestonesScreenState extends ConsumerState<LifeMilestonesScreen> {
  late LifeMilestoneCategory _activeCategory;

  @override
  void initState() {
    super.initState();
    _activeCategory = widget.initialCategory;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(preReaderProvider).autoSpeakScreens) {
        _announceCategory();
      }
    });
  }

  void _switchCategory(LifeMilestoneCategory newCategory) {
    setState(() {
      _activeCategory = newCategory;
    });
    if (ref.read(preReaderProvider).autoSpeakScreens) {
      _announceCategory();
    }
  }

  void _announceCategory() {
    final audio = ref.read(preReaderAudioServiceProvider);
    switch (_activeCategory) {
      case LifeMilestoneCategory.citizenship:
        audio.speak(
          'High Stakes Milestones. United States Citizenship. Prepare for the 2025 Civics Test and oral Form N 400 interview.',
        );
      case LifeMilestoneCategory.driverLicense:
        audio.speak(
          'High Stakes Milestones. Driver\'s License. Practice Florida road signs, intersection right of way, and the Class E exam.',
        );
      case LifeMilestoneCategory.gedBridge:
        audio.speak(
          'High Stakes Milestones. GED Reading Bridge. Build reading skills step by step across adult basic education levels 1 through 3.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final profile = ref.watch(preReaderProvider);

    return Scaffold(
      appBar: AppBar(
        title: const _MilestonesTitle(),
        actions: [
          IconButton(
            key: const Key('milestones-home'),
            tooltip: 'Return to Learn home',
            icon: const Icon(Icons.home_rounded, size: 28),
            onPressed: () => context.go('/learn'),
          ),
          IconButton(
            tooltip: 'Hear page instructions',
            icon: const Icon(Icons.volume_up_rounded, size: 28),
            onPressed: _announceCategory,
          ),
          IconButton(
            tooltip: 'Switch track',
            icon: const Icon(Icons.swap_horiz),
            onPressed: () => context.push('/literacy/who'),
          ),
          IconButton(
            tooltip: profile.autoSpeakScreens
                ? 'Auto-speak ON'
                : 'Auto-speak OFF',
            icon: Icon(
              profile.autoSpeakScreens ? Icons.volume_up : Icons.volume_off,
            ),
            onPressed: () {
              ref.read(preReaderProvider.notifier).toggleAutoSpeak();
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(DesignTokens.space4),
            children: [
              const SpokenHelpEntry(),
              const SizedBox(height: DesignTokens.space3),
              // Milestone Category Switcher Chips
              Wrap(
                spacing: DesignTokens.space2,
                runSpacing: DesignTokens.space2,
                children: [
                  _buildCategoryChip(
                    label: '🇺🇸 US Citizenship (2025)',
                    category: LifeMilestoneCategory.citizenship,
                    colorScheme: colorScheme,
                  ),
                  _buildCategoryChip(
                    label: '🚗 Florida Driver\'s License',
                    category: LifeMilestoneCategory.driverLicense,
                    colorScheme: colorScheme,
                  ),
                  _buildCategoryChip(
                    label: '🎓 GED® Reading Bridge',
                    category: LifeMilestoneCategory.gedBridge,
                    colorScheme: colorScheme,
                  ),
                ],
              ),
              const SizedBox(height: DesignTokens.space4),

              // Active Milestone Content
              switch (_activeCategory) {
                LifeMilestoneCategory.citizenship =>
                  const UscisCivicsSimulatorWidget(),
                LifeMilestoneCategory.driverLicense =>
                  const DmvExamSimulatorWidget(),
                LifeMilestoneCategory.gedBridge => const GedBridgeWidget(),
              },

              const SizedBox(height: DesignTokens.space5),

              // Link to Life Survival Skills (Workplace, Food Safety, Health, Cash)
              InkWell(
                onTap: () => context.go('/domains'),
                borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                child: Container(
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Text('🛡️', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: DesignTokens.space3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Workplace, Food, Health & Cash Survival',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: DesignTokens.space1),
                            Text(
                              'OSHA safety, FDA food temps, prescription labels, burn first aid, coins & ATM practice.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios, size: 16),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: DesignTokens.space3),

              // Return to Foundational Literacy Hub
              InkWell(
                onTap: () => context.go('/literacy'),
                borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                child: Container(
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      const Text('🔤', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: DesignTokens.space3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Foundational Literacy Hub',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: DesignTokens.space1),
                            Text(
                              'Practice ABCs, finger tracing, CVC word blending, and survival signs.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios, size: 16),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: DesignTokens.space3),

              // Direct Access Everyday Survival Domains
              InkWell(
                onTap: () => context.go('/domains'),
                borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                child: Container(
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      const Text('🦺', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: DesignTokens.space3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Everyday Life & Survival Domains',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: DesignTokens.space1),
                            Text(
                              'Workplace Safety (OSHA) • Food Prep • Health & Rx • Cash & ATM',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios, size: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChip({
    required String label,
    required LifeMilestoneCategory category,
    required ColorScheme colorScheme,
  }) {
    final isSelected = _activeCategory == category;
    return ChoiceChip(
      selected: isSelected,
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: isSelected ? colorScheme.onPrimary : colorScheme.onSurface,
        ),
      ),
      selectedColor: colorScheme.primary,
      onSelected: (_) => _switchCategory(category),
    );
  }
}

/// The top bar title. On a phone the four icons (and a back arrow) leave
/// little room: the picture shows only when the whole title fits beside it
/// on one line; otherwise the title wraps to two lines on its own, so it
/// never runs under the icons.
class _MilestonesTitle extends StatelessWidget {
  const _MilestonesTitle();

  static const _title = 'US Life Milestones';
  static const _picture = '🏛️';
  static const _pictureStyle = TextStyle(fontSize: 22);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold);
    return LayoutBuilder(
      builder: (context, constraints) {
        double widthOf(String text, TextStyle? textStyle) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: textStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        final showPicture =
            widthOf(_picture, _pictureStyle) +
                DesignTokens.space2 +
                widthOf(_title, style) <=
            constraints.maxWidth;
        return Row(
          children: [
            if (showPicture) ...[
              const Text(_picture, style: _pictureStyle),
              const SizedBox(width: DesignTokens.space2),
            ],
            Flexible(
              child: Text(
                _title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        );
      },
    );
  }
}
