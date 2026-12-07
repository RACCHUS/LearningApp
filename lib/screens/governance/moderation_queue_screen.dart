import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/governance/moderation_report.dart';
import 'package:learning_pwa/services/analytics/item_analytics_service.dart';
import 'package:learning_pwa/services/governance/moderation_service.dart';
import 'package:learning_pwa/widgets/error_retry_view.dart';

class ModerationQueueScreen extends StatefulWidget {
  final ModerationService? moderationService;

  const ModerationQueueScreen({super.key, this.moderationService});

  @override
  State<ModerationQueueScreen> createState() => _ModerationQueueScreenState();
}

class _ModerationQueueScreenState extends State<ModerationQueueScreen> {
  late final ModerationService _service;

  bool _isCheckingAuth = true;
  bool _isModerator = false;
  bool _isLoadingReports = false;
  Object? _error;

  ReportStatus? _selectedStatus;
  List<ModerationReport> _reports = const [];

  @override
  void initState() {
    super.initState();
    _service = widget.moderationService ?? ModerationService();
    _checkAccessAndLoad();
  }

  Future<void> _checkAccessAndLoad() async {
    setState(() {
      _isCheckingAuth = true;
      _error = null;
    });

    try {
      final isMod = await _service.isModerator();
      if (!mounted) return;

      setState(() {
        _isModerator = isMod;
        _isCheckingAuth = false;
      });

      if (isMod) {
        await _loadReports();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _isCheckingAuth = false;
      });
    }
  }

  Future<void> _loadReports() async {
    setState(() {
      _isLoadingReports = true;
      _error = null;
    });

    try {
      final reports = await _service.fetchReports(
        statusFilter: _selectedStatus,
      );
      if (!mounted) return;
      setState(() {
        _reports = reports;
        _isLoadingReports = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _isLoadingReports = false;
      });
    }
  }

  Future<void> _runItemAnalytics() async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Evaluating item psychometrics & checking moderation triggers...',
          ),
          duration: Duration(seconds: 2),
        ),
      );
      final result = await ItemAnalyticsService().computeAnalytics(
        minResponses: 5,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Item analytics evaluated: ${result['total_evaluated'] ?? 0} items analyzed, '
            '${result['flagged_items'] ?? 0} flagged, ${result['moderation_reports_created'] ?? 0} reports created.',
          ),
          backgroundColor: Colors.green.shade800,
        ),
      );
      await _loadReports();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Item analytics evaluation failed: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _showActionDialog(ModerationReport report) async {
    ModerationActionType selectedAction =
        report.reason == ReportReason.minorSafety
        ? ModerationActionType.delete
        : ModerationActionType.hide;

    final reasonController = TextEditingController(
      text: 'Violates platform safety policy (${report.reason.displayName})',
    );
    final notesController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isSubmitting,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final theme = Theme.of(context);
            final colorScheme = theme.colorScheme;

            return AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.gavel, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  const Text('Take Moderation Action'),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Report Target: ${report.targetType.displayName} (${report.targetId})',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Reported Reason: ${report.reason.displayName}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Select Action (Administrative Decision)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<ModerationActionType>(
                          initialValue: selectedAction,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: ModerationActionType.values.map((act) {
                            return DropdownMenuItem(
                              value: act,
                              child: Text(act.displayName),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => selectedAction = val);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Public / Standard Reason *',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: reasonController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Required rationale for this decision',
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Reason is required for audit integrity';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Internal Audit Notes (Optional)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: notesController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Internal details or evidence references',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Option A Governance: Moderation actions are recorded as administrative decisions in the compliance audit trail. Automated cascading content deletion will activate when public UGC is enabled.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => isSubmitting = true);

                          try {
                            await _service.applyModerationAction(
                              reportId: report.id,
                              action: selectedAction,
                              reason: reasonController.text.trim(),
                              notes: notesController.text.trim().isEmpty
                                  ? null
                                  : notesController.text.trim(),
                            );

                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();

                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Action applied: ${selectedAction.displayName}',
                                ),
                                backgroundColor: Colors.green.shade800,
                              ),
                            );
                            await _loadReports();
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (!mounted || !context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to apply action: $e'),
                                backgroundColor: colorScheme.error,
                              ),
                            );
                          }
                        },
                  icon: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check),
                  label: Text(isSubmitting ? 'Applying...' : 'Apply Action'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFilterChips(ThemeData theme) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          FilterChip(
            label: const Text('All Reports'),
            selected: _selectedStatus == null,
            onSelected: (_) {
              setState(() => _selectedStatus = null);
              _loadReports();
            },
          ),
          const SizedBox(width: 8),
          ...ReportStatus.values.map((status) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(status.displayName),
                selected: _selectedStatus == status,
                onSelected: (_) {
                  setState(() => _selectedStatus = status);
                  _loadReports();
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildReportCard(ModerationReport report, ThemeData theme) {
    final colorScheme = theme.colorScheme;

    final isSevere = report.reason == ReportReason.minorSafety;

    Color statusColor;
    switch (report.status) {
      case ReportStatus.pending:
        statusColor = Colors.orange;
        break;
      case ReportStatus.underReview:
        statusColor = Colors.blue;
        break;
      case ReportStatus.actioned:
        statusColor = Colors.green;
        break;
      case ReportStatus.dismissed:
        statusColor = Colors.grey;
        break;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isSevere
            ? BorderSide(color: colorScheme.error, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _getTargetIcon(report.targetType),
                  color: colorScheme.primary,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${report.targetType.displayName} #${report.targetId}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Chip(
                            label: Text(
                              report.status.displayName,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            backgroundColor: statusColor.withValues(
                              alpha: 0.12,
                            ),
                            side: BorderSide(
                              color: statusColor.withValues(alpha: 0.3),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Reported ${report.createdAt.toLocal().toString().split('.').first}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isSevere
                    ? colorScheme.errorContainer
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSevere ? Icons.warning : Icons.flag,
                    size: 14,
                    color: isSevere
                        ? colorScheme.onErrorContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Reason: ${report.reason.displayName}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isSevere
                          ? colorScheme.onErrorContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (report.description != null &&
                report.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              if (report.description!.startsWith('[Item Analytics Auto-Flag]'))
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    border: Border.all(
                      color: Colors.amber.shade700.withValues(alpha: 0.5),
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.psychology_outlined,
                            size: 18,
                            color: Colors.amber.shade900,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Psychometric Auto-Flag Diagnostic',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.amber.shade900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        report.description!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  'Reporter notes: "${report.description}"',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (report.targetType.isPeopleMessage) ...[
                  OutlinedButton.icon(
                    key: ValueKey('read-people-message-${report.id}'),
                    onPressed: () => _showReportedPeopleMessage(report),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Read the reported message'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (report.targetType == ModerationTargetType.studyPartner) ...[
                  OutlinedButton.icon(
                    key: ValueKey('read-study-partner-${report.id}'),
                    onPressed: () => _showReportedStudyPartner(report),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('See who was reported'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (!report.status.isTerminal)
                  FilledButton.icon(
                    onPressed: () => _showActionDialog(report),
                    icon: const Icon(Icons.gavel, size: 18),
                    label: const Text('Review Action'),
                  )
                else
                  Text(
                    'Status: ${report.status.displayName}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _getTargetIcon(ModerationTargetType type) {
    switch (type) {
      case ModerationTargetType.course:
        return Icons.school;
      case ModerationTargetType.lesson:
        return Icons.menu_book;
      case ModerationTargetType.studySet:
        return Icons.style;
      case ModerationTargetType.wordList:
        return Icons.spellcheck;
      case ModerationTargetType.curriculum:
        return Icons.account_tree;
      case ModerationTargetType.resource:
        return Icons.folder_shared;
      case ModerationTargetType.question:
      case ModerationTargetType.communityQuestion:
        return Icons.help_outline;
      case ModerationTargetType.communityAnswer:
        return Icons.chat_bubble_outline;
      case ModerationTargetType.lessonContribution:
        return Icons.volunteer_activism_outlined;
      case ModerationTargetType.profile:
        return Icons.person;
      case ModerationTargetType.managerNote:
      case ModerationTargetType.managerAssignment:
      case ModerationTargetType.managerNoteReply:
        return Icons.forum_outlined;
      case ModerationTargetType.studyPartner:
        return Icons.people_outline;
    }
  }

  /// A study partner report: who was reported, on which course, and the bar
  /// (administrators only; the server refuses anyone else).
  Future<void> _showReportedStudyPartner(ModerationReport report) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _ReportedStudyPartnerDialog(
        load: () => _service.fetchReportedStudyPartner(report.id),
        setBarred: (userId, barred) =>
            _service.setStudyPartnerBar(userId, barred: barred),
      ),
    );
  }

  /// A Manager mode message is private: show the copy kept for this report.
  Future<void> _showReportedPeopleMessage(ModerationReport report) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reported message'),
        content: FutureBuilder<Map<String, dynamic>>(
          future: _service.fetchReportedPeopleMessage(report.id),
          builder: (context, snap) {
            if (snap.hasError) {
              return const Text('Could not load the message.');
            }
            final m = snap.data;
            if (m == null) {
              return const SizedBox(
                height: 48,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (m['available'] != true) {
              return const Text(
                'No longer available: the report was resolved or an account '
                'was deleted.',
              );
            }
            final context0 = m['context_body'] as String?;
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(m['body'] as String? ?? '',
                      key: const ValueKey('reported-people-message-body')),
                  if (context0 != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      m['kind'] == 'reply'
                          ? 'Answering: $context0'
                          : 'Suggested: $context0',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text('Sent ${m['sent_at'] ?? ''}',
                      style: Theme.of(context).textTheme.bodySmall),
                  Text('Writer: ${m['author_id']}'
                      '${m['author_was_teen'] == true ? ' (under 18)' : ''}'),
                  Text('Reported by: ${m['recipient_id']}'
                      '${m['recipient_was_teen'] == true ? ' (under 18)' : ''}'),
                ],
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trust & Safety Console'),
        actions: [
          if (_isModerator) ...[
            IconButton(
              key: const Key('open_contribution_review'),
              icon: const Icon(Icons.volunteer_activism_outlined),
              tooltip: 'Lesson contributions',
              onPressed: () => context.push('/moderation/contributions'),
            ),
            IconButton(
              key: const Key('open_check_dispute_review'),
              icon: const Icon(Icons.rule_outlined),
              tooltip: 'Disputed practice questions',
              onPressed: () => context.push('/moderation/check-disputes'),
            ),
            IconButton(
              key: const Key('open_resource_suggestion_review'),
              icon: const Icon(Icons.outbox_outlined),
              tooltip: 'Suggested outside resources',
              onPressed: () => context.push('/moderation/resource-suggestions'),
            ),
            IconButton(
              icon: const Icon(Icons.analytics_outlined),
              tooltip: 'Evaluate Item Analytics',
              onPressed: _runItemAnalytics,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Queue',
              onPressed: _loadReports,
            ),
          ],
        ],
      ),
      body: _buildBody(theme, colorScheme),
    );
  }

  Widget _buildBody(ThemeData theme, ColorScheme colorScheme) {
    if (_isCheckingAuth) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ErrorRetryView(
        message: 'Failed to authenticate or load moderation queue',
        error: _error,
        showDetails: true,
        onRetry: _checkAccessAndLoad,
      );
    }

    if (!_isModerator) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_outlined, size: 64, color: colorScheme.error),
              const SizedBox(height: 16),
              Text(
                'Access Denied',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You must have the "moderator" or "admin" role to view and process reports in the Trust & Safety Console.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _checkAccessAndLoad,
                icon: const Icon(Icons.refresh),
                label: const Text('Check Access Again'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Governance Notice Banner
        Container(
          width: double.infinity,
          color: colorScheme.surfaceContainerHighest,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.policy_outlined, size: 20, color: colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'ECO-00B Governance Mode — Public UGC is currently disabled pending operational review. Actions taken here are logged permanently to the compliance audit trail.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        _buildFilterChips(theme),
        Expanded(
          child: _isLoadingReports
              ? const Center(child: CircularProgressIndicator())
              : _reports.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 48,
                        color: Colors.green.shade400,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Queue is empty',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'No reports matching the selected filter.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadReports,
                  child: ListView.builder(
                    itemCount: _reports.length,
                    itemBuilder: (context, index) {
                      return _buildReportCard(_reports[index], theme);
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _ReportedStudyPartnerDialog extends StatefulWidget {
  const _ReportedStudyPartnerDialog({
    required this.load,
    required this.setBarred,
  });

  final Future<Map<String, dynamic>> Function() load;
  final Future<void> Function(String userId, bool barred) setBarred;

  @override
  State<_ReportedStudyPartnerDialog> createState() =>
      _ReportedStudyPartnerDialogState();
}

class _ReportedStudyPartnerDialogState
    extends State<_ReportedStudyPartnerDialog> {
  late Future<Map<String, dynamic>> _future = widget.load();
  bool _busy = false;
  String? _error;

  Future<void> _toggle(String userId, bool barred) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.setBarred(userId, barred);
      setState(() => _future = widget.load());
    } catch (_) {
      setState(() => _error = 'Only an administrator can change this.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      title: const Text('Reported study partner'),
      content: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return const Text('Could not load the report.');
          final m = snap.data;
          if (m == null) {
            return const SizedBox(
              height: 48,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (m['available'] != true) {
            return const Text(
              'No longer available: the report was resolved or the account '
              'was deleted.',
            );
          }
          final userId = m['reported_id'] as String? ?? '';
          final barred = m['barred'] == true;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('First name: ${m['reported_name'] ?? ''}',
                  key: const ValueKey('reported-study-partner-name')),
              Text('Course: ${m['course_title'] ?? ''}'),
              Text(
                m['started_at'] == null
                    ? 'Suggested ${m['proposed_at'] ?? ''}, not yet partners'
                    : 'Partners since ${m['started_at']}',
                style: small,
              ),
              Text('Cheers they sent: ${m['cheers_from_reported'] ?? 0}',
                  style: small),
              SelectableText('Account: $userId', style: small),
              const SizedBox(height: 8),
              Text(barred
                  ? 'Barred from study partners.'
                  : 'Not barred from study partners.'),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('study-partner-bar-toggle'),
                onPressed: _busy || userId.isEmpty
                    ? null
                    : () => _toggle(userId, !barred),
                child: Text(barred
                    ? 'Lift the bar'
                    : 'Bar from study partners'),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
