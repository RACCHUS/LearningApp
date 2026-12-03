import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/assessment_engine/mock_exam_session.dart';
import '../../providers/assessment_engine_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/learning_target_provider.dart';
import '../../services/assessment/clep_simulation_service.dart';
import '../../theme/design_tokens.dart';
import '../assessment/mock_exam_screen.dart';

/// Student-facing screen that guides learners through the pre-exam briefing,
/// authentication verification, server-side issuance, attempt recovery, and execution of
/// our own full-length timed practice exams (e.g., for CLEP College Algebra).
class TargetSimulationScreen extends ConsumerStatefulWidget {
  final String targetId;
  final String targetVersionId;

  const TargetSimulationScreen({
    super.key,
    required this.targetId,
    required this.targetVersionId,
  });

  @override
  ConsumerState<TargetSimulationScreen> createState() =>
      _TargetSimulationScreenState();
}

class _TargetSimulationScreenState
    extends ConsumerState<TargetSimulationScreen> {
  MockExamSession? _session;
  bool _isIssuing = false;
  String? _errorMessage;

  bool _hasActiveAttempt = false;
  int? _secondsRemaining;

  @override
  void initState() {
    super.initState();
    _checkActiveAttempt();
  }

  Future<void> _checkActiveAttempt() async {
    final authState = ref.read(authProvider);
    if (authState is! AuthSuccess || authState.user.isAnonymous) {
      return;
    }

    try {
      final res = await ref
          .read(clepSimulationServiceProvider)
          .getActiveSimulationAttempt(widget.targetVersionId);
      if (mounted) {
        setState(() {
          _hasActiveAttempt = res.hasActiveAttempt;
          _secondsRemaining = res.secondsRemaining;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleStartOrResume({
    required String examCode,
    required String examTitle,
    required Set<String> allowedTools,
  }) async {
    setState(() {
      _isIssuing = true;
      _errorMessage = null;
    });

    try {
      final clepService = ref.read(clepSimulationServiceProvider);
      final session = _hasActiveAttempt
          ? await clepService.recoverSimulationExam(
              targetVersionId: widget.targetVersionId,
              examCode: examCode,
              examTitle: examTitle,
              allowedTools: allowedTools,
            )
          : await clepService.issueSimulationExam(
              targetVersionId: widget.targetVersionId,
              examCode: examCode,
              examTitle: examTitle,
              allowedTools: allowedTools,
            );

      if (!mounted) return;
      setState(() {
        _session = session;
        _isIssuing = false;
      });
    } on ClepSimulationException catch (e) {
      if (!mounted) return;
      debugPrint('Practice exam not opened: $e');
      setState(() {
        _errorMessage = e.code == '23505'
            ? 'You have already taken this practice exam. It can be taken only once.'
            : 'The exam could not be opened. Please try again.';
        _isIssuing = false;
      });
    } catch (e) {
      if (!mounted) return;
      debugPrint('Practice exam not opened: $e');
      setState(() {
        _errorMessage = 'The exam could not be opened. Please try again.';
        _isIssuing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_session != null) {
      return MockExamScreen(initialSession: _session!);
    }

    final authState = ref.watch(authProvider);
    final isGuestOrAnonymous = authState is! AuthSuccess || authState.user.isAnonymous;
    final theme = Theme.of(context);

    // 1. Unauthenticated or Anonymous Guest Gate
    if (isGuestOrAnonymous) {
      return Scaffold(
        appBar: AppBar(title: const Text('Practice exam')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(DesignTokens.space5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_person_outlined,
                        size: 48,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: DesignTokens.space3),
                      Text(
                        'Sign in to take this exam',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.space2),
                      Text(
                        'You can take this practice exam only once, so it needs an account.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: DesignTokens.space4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const Key('simulation-auth-sign-in-button'),
                          onPressed: () => context.push('/login'),
                          icon: const Icon(Icons.login),
                          label: const Text('Sign In / Register with Google'),
                        ),
                      ),
                      const SizedBox(height: DesignTokens.space2),
                      TextButton(
                        onPressed: () => context.pop(),
                        child: const Text('Return to Course Details'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 2. Load target and version details
    final targetAsync = ref.watch(targetDetailProvider(widget.targetId));
    final versionAsync = ref.watch(targetVersionProvider(widget.targetId));

    return Scaffold(
      appBar: AppBar(
        title: Text(_hasActiveAttempt
            ? 'Resume practice exam'
            : 'Practice exam'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: targetAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Failed to load target: $err')),
        data: (target) {
          return versionAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) =>
                Center(child: Text('Failed to load target version: $err')),
            data: (version) {
              if (version == null || !version.isSimulationExamEligible) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(DesignTokens.space4),
                    child: Text(
                      'This course does not have a practice exam.',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                );
              }

              final meta = version.metadata;
              final examCode = meta['exam_code'] as String? ?? 'CLEP-ALG';
              final examTitle = version.title ?? target?.title ?? 'CLEP College Algebra';
              final timeLimit =
                  (meta['time_limit_minutes'] as num?)?.toInt() ?? 90;
              final questionCount =
                  (meta['default_question_count'] as num?)?.toInt() ??
                      (meta['question_count_approx'] as num?)?.toInt() ??
                      60;
              final allowsCalculator = version.allowsCalculator;
              final allowedTools = version.allowedExamTools;
              final creditScore = (meta['passing_score'] as num?)?.toInt();
              final credits = (meta['recommended_credits'] as num?)?.toInt();
              final topics = _topics(examCode, meta['total_domains']);

              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: _hasActiveAttempt
                              ? theme.colorScheme.error.withValues(alpha: 0.5)
                              : theme.colorScheme.primary.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(DesignTokens.space5),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _hasActiveAttempt
                                        ? theme.colorScheme.errorContainer
                                        : theme.colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    _hasActiveAttempt
                                        ? Icons.timelapse
                                        : Icons.school_outlined,
                                    size: 32,
                                    color: _hasActiveAttempt
                                        ? theme.colorScheme.error
                                        : theme.colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(width: DesignTokens.space3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        examTitle,
                                        style: theme.textTheme.titleLarge?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        _hasActiveAttempt
                                            ? 'Practice exam in progress'
                                            : 'Full-length practice exam, made by LearningApp. Not an official exam.',
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: DesignTokens.space5),
                            if (_hasActiveAttempt) ...[
                              Container(
                                padding: const EdgeInsets.all(DesignTokens.space3),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: theme.colorScheme.error.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.history_toggle_off,
                                        color: theme.colorScheme.error, size: 24),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'You have already started this exam',
                                            style: theme.textTheme.labelLarge?.copyWith(
                                              color: theme.colorScheme.onErrorContainer,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${_secondsRemaining != null ? (_secondsRemaining! / 60).ceil() : timeLimit} minutes left. '
                                            'The clock keeps running until you finish.',
                                            style: theme.textTheme.bodySmall?.copyWith(
                                              color: theme.colorScheme.onErrorContainer,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: DesignTokens.space4),
                            ],
                            Text(
                              'About this exam',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: DesignTokens.space2),
                            _buildSpecRow(
                              context,
                              icon: Icons.quiz_outlined,
                              title: 'Questions',
                              detail: '$questionCount multiple choice',
                            ),
                            _buildSpecRow(
                              context,
                              icon: Icons.timer_outlined,
                              title: 'Time',
                              detail: _hasActiveAttempt && _secondsRemaining != null
                                  ? '${(_secondsRemaining! / 60).ceil()} of $timeLimit minutes left'
                                  : '$timeLimit minutes. You cannot pause the clock.',
                            ),
                            if (topics != null)
                              _buildSpecRow(
                                context,
                                icon: Icons.pie_chart_outline,
                                title: 'Topics',
                                detail: topics,
                              ),
                            if (allowsCalculator)
                              _buildSpecRow(
                                context,
                                icon: Icons.calculate_outlined,
                                title: 'Calculator',
                                detail: 'A scientific calculator is built in, at the top of the exam.',
                              ),
                            if (creditScore != null && credits != null)
                              _buildSpecRow(
                                context,
                                icon: Icons.school_outlined,
                                title: 'College credit',
                                detail:
                                    'This practice exam earns no credit. On the real exam, the American Council on '
                                    'Education recommends $credits credits for a score of $creditScore (scale 20–80). '
                                    'Each college decides for itself.',
                              ),
                            const SizedBox(height: DesignTokens.space3),
                            Container(
                              padding: const EdgeInsets.all(DesignTokens.space3),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: theme.colorScheme.error.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    color: theme.colorScheme.error,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'You can take it only once',
                                          style: theme.textTheme.labelLarge?.copyWith(
                                            color: theme.colorScheme.onErrorContainer,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${_hasActiveAttempt ? '' : 'Choose a time when you can finish it in one go. '}'
                                          'The correct answers stay hidden afterwards.',
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: theme.colorScheme.onErrorContainer,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: DesignTokens.space3),
                              Container(
                                padding: const EdgeInsets.all(DesignTokens.space3),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.errorContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.error_outline,
                                        color: theme.colorScheme.error),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _errorMessage!,
                                        style: TextStyle(
                                          color: theme.colorScheme.onErrorContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: DesignTokens.space4),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: const Key('confirm-start-simulation-button'),
                                onPressed: _isIssuing
                                    ? null
                                    : () => _handleStartOrResume(
                                          examCode: examCode,
                                          examTitle: examTitle,
                                          allowedTools: allowedTools,
                                        ),
                                icon: _isIssuing
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(_hasActiveAttempt
                                        ? Icons.replay
                                        : Icons.play_arrow),
                                label: Text(
                                  _isIssuing
                                      ? (_hasActiveAttempt
                                          ? 'Opening...'
                                          : 'Starting...')
                                      : (_hasActiveAttempt
                                          ? 'Resume exam (${(_secondsRemaining != null ? (_secondsRemaining! / 60).ceil() : timeLimit)} min left)'
                                          : 'Start the $timeLimit-minute exam'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Each topic's share of the questions where we hold it, or how many topic
  /// areas there are. This used to show College Algebra's shares for every exam.
  String? _topics(String examCode, Object? totalDomains) {
    final weights = ClepSimulationService.defaultClepDomainWeights(examCode);
    if (weights.isNotEmpty) {
      return weights
          .map((w) => '${w.domainTitle} ${w.percentage.round()}%')
          .join(' · ');
    }
    if (totalDomains is! num) return null;
    return 'All ${totalDomains.toInt()} topic areas of the exam';
  }

  Widget _buildSpecRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String detail,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: theme.textTheme.bodyMedium,
                children: [
                  TextSpan(
                    text: '$title: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: detail),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
