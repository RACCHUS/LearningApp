import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/theme/semantic_colors.dart';
import '../../models/data_snapshot.dart';
import '../../providers/reset_provider.dart';
import '../../widgets/reset_pickers.dart';

/// Screen for managing resets and reverts
class ResetCenterScreen extends ConsumerWidget {
  const ResetCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availableReverts = ref.watch(availableRevertsProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = Theme.of(context).extension<SemanticColors>()!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reset Center'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Warning card
          Card(
            color: semantic.warning.withValues(alpha: 0.12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.warning, color: semantic.warning),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reset & Revert',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: semantic.warning,
                          ),
                        ),
                        Text(
                          'A reset clears lesson completion, study time and course progress for what you choose. '
                          'Your graded answers, review schedule and readiness are kept. '
                          'You can revert a reset for 30 days, newest first.',
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Reset options section
          const Text(
            'Reset Options',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          _ResetOptionCard(
            icon: Icons.psychology,
            title: 'Reset a Skill',
            description:
                'Set aside your attempts for one skill so its level starts again.',
            onTap: () => _showResetSkillDialog(context, ref),
          ),
          const SizedBox(height: 8),

          _ResetOptionCard(
            icon: Icons.school,
            title: 'Reset a Course',
            description:
                'Clear lesson completion and study time for one course.',
            onTap: () => _showResetCourseDialog(context, ref),
          ),
          const SizedBox(height: 8),

          _ResetOptionCard(
            icon: Icons.work,
            title: 'Reset a Career Path',
            description:
                'Clear lesson progress for every course in a career path.',
            onTap: () => _showResetCareerPathDialog(context, ref),
          ),
          const SizedBox(height: 8),

          _ResetOptionCard(
            icon: Icons.track_changes,
            title: 'Reset a Learning Goal',
            description:
                'Clear lesson progress for one goal and start it from the beginning.',
            onTap: () => _showResetTargetDialog(context, ref),
          ),
          const SizedBox(height: 8),

          _ResetOptionCard(
            icon: Icons.restart_alt,
            title: 'Reset All Progress',
            description:
                'Start fresh: every lesson, course, skill and career path.',
            color: semantic.danger,
            onTap: () => _showResetAllDialog(context, ref),
          ),

          const SizedBox(height: 32),

          // Available reverts section
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Available Reverts',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(availableRevertsProvider),
                tooltip: 'Refresh',
              ),
            ],
          ),
          const SizedBox(height: 12),

          availableReverts.when(
            data: (snapshots) {
              if (snapshots.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(Icons.history,
                            size: 48, color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6)),
                        const SizedBox(height: 12),
                        const Text(
                          'No reverts available',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                        Text(
                          'When you reset progress, you\'ll be able to revert within 30 days.',
                          style: TextStyle(color: colorScheme.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: snapshots.map((snapshot) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RevertCard(snapshot: snapshot),
                  );
                }).toList(),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Error loading reverts: $e'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showResetSkillDialog(BuildContext context, WidgetRef ref) async {
    final skillId = await showSkillPicker(context);
    if (skillId == null || !context.mounted) return;

    final confirmed = await _showResetConfirmation(
      context,
      title: 'Reset Skill',
      message: 'Your attempts for this skill are set aside and your level goes back to the start. Revert brings them back.',
    );

    if (confirmed == true) {
      final id = await ref.read(resetProvider.notifier).resetSkill(skillId);
      if (context.mounted) {
        _reportReset(context, ref, id, 'Skill reset! You can revert within 30 days.');
      }
    }
  }

  Future<void> _showResetCourseDialog(BuildContext context, WidgetRef ref) async {
    final courseId = await showCoursePicker(context);
    if (courseId == null || !context.mounted) return;

    final confirmed = await _showResetConfirmation(
      context,
      title: 'Reset Course',
      message: "Lesson completion and study time for this course's lessons will be cleared.",
    );

    if (confirmed == true) {
      final id = await ref.read(resetProvider.notifier).resetCourse(courseId);
      if (context.mounted) {
        _reportReset(context, ref, id, 'Course reset! You can revert within 30 days.');
      }
    }
  }

  Future<void> _showResetCareerPathDialog(BuildContext context, WidgetRef ref) async {
    final pathId = await showCareerPathPicker(context);
    if (pathId == null || !context.mounted) return;

    final confirmed = await _showResetConfirmation(
      context,
      title: 'Reset Career Path',
      message: 'Lesson completion and study time for every course in this path will be cleared.',
    );

    if (confirmed == true) {
      final id = await ref.read(resetProvider.notifier).resetCareerPath(pathId);
      if (context.mounted) {
        _reportReset(context, ref, id, 'Career path reset! You can revert within 30 days.');
      }
    }
  }

  Future<void> _showResetTargetDialog(
      BuildContext context, WidgetRef ref) async {
    final targetId = await showLearningTargetPicker(context);
    if (targetId == null || !context.mounted) return;

    final confirmed = await _showResetConfirmation(
      context,
      title: 'Reset Learning Goal',
      message:
          "Lesson completion and study time for this goal's lessons will be cleared, and the goal starts again from the beginning.",
    );

    if (confirmed == true) {
      final id =
          await ref.read(resetProvider.notifier).resetLearningTarget(targetId);
      if (context.mounted) {
        _reportReset(
          context,
          ref,
          id,
          'Learning goal reset! You can revert within 30 days.',
        );
      }
    }
  }

  void _reportReset(
    BuildContext context,
    WidgetRef ref,
    String? resetId,
    String success,
  ) {
    final message = resetId != null
        ? success
        : 'Reset failed: ${ref.read(resetProvider).error ?? 'unknown error'}';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    ref.invalidate(availableRevertsProvider);
  }

  Future<bool?> _showResetConfirmation(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    final semantic = Theme.of(context).extension<SemanticColors>()!;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: semantic.warning),
            const SizedBox(width: 8),
            Text(title),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: semantic.info.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info, color: semantic.info, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You can revert this action within 30 days.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: semantic.warning,
              foregroundColor: semantic.onWarning,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  Future<void> _showResetAllDialog(BuildContext context, WidgetRef ref) async {
    final semantic = Theme.of(context).extension<SemanticColors>()!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: semantic.danger),
            SizedBox(width: 8),
            Text('Reset All Progress'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This will reset ALL your progress:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('• Lesson completion and study time'),
            const Text('• Course and career path progress'),
            const Text('• Skill levels (your attempts are set aside)'),
            const Text('Graded answers, review schedule and readiness are kept.'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: semantic.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info, color: semantic.warning),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You will be able to revert this within 30 days.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: semantic.danger,
              foregroundColor: semantic.onDanger,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset Everything'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final id = await ref.read(resetProvider.notifier).resetAll();
      if (context.mounted) {
        _reportReset(context, ref, id, 'All progress reset! You can revert within 30 days.');
      }
    }
  }
}

class _ResetOptionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final Color? color;

  const _ResetOptionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cardColor = color ?? Theme.of(context).colorScheme.primary;
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: cardColor),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: cardColor,
                      ),
                    ),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cardColor),
            ],
          ),
        ),
      ),
    );
  }
}

class _RevertCard extends ConsumerWidget {
  final UserDataSnapshot snapshot;

  const _RevertCard({required this.snapshot});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = Theme.of(context).extension<SemanticColors>()!;
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _getIconForType(snapshot.snapshotType),
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getTitleForType(snapshot.snapshotType),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (snapshot.targetId != null)
                        Text(
                          'ID: ${snapshot.targetId}',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: snapshot.daysRemaining <= 7
                        ? semantic.danger.withValues(alpha: 0.16)
                        : semantic.warning.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${snapshot.daysRemaining} days left',
                    style: TextStyle(
                      fontSize: 12,
                      color: snapshot.daysRemaining <= 7
                          ? semantic.danger
                          : semantic.warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.schedule, size: 14, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Text(
                  'Reset on ${_formatDate(snapshot.createdAt)}',
                  style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showRevertOptions(context, ref),
                    icon: const Icon(Icons.history, size: 18),
                    label: const Text('Revert'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIconForType(SnapshotType type) {
    switch (type) {
      case SnapshotType.skillReset:
        return Icons.psychology;
      case SnapshotType.careerReset:
        return Icons.work;
      case SnapshotType.courseReset:
        return Icons.school;
      case SnapshotType.fullReset:
        return Icons.restart_alt;
      case SnapshotType.targetReset:
        return Icons.track_changes;
    }
  }

  String _getTitleForType(SnapshotType type) {
    switch (type) {
      case SnapshotType.skillReset:
        return 'Skill Reset';
      case SnapshotType.careerReset:
        return 'Career Path Reset';
      case SnapshotType.courseReset:
        return 'Course Reset';
      case SnapshotType.fullReset:
        return 'Full Reset';
      case SnapshotType.targetReset:
        return 'Learning Goal Reset';
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> _showRevertOptions(BuildContext context, WidgetRef ref) async {
    // One revert restores everything the reset changed (ANA-011).
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revert this reset?'),
        content: const Text(
          'This restores what the reset cleared. Anything you studied since '
          'the reset is kept. Newer resets must be reverted first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Revert'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok =
        await ref.read(revertProvider.notifier).revertFromSnapshot(snapshot.id);
    if (!context.mounted) return;
    final message = ok
        ? 'Reverted.'
        : 'Revert failed: ${ref.read(revertProvider).error ?? 'unknown error'}';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    ref.invalidate(availableRevertsProvider);
  }
}
