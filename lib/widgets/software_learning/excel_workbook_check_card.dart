import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:learning_pwa/providers/excel_workbook_check_provider.dart';
import 'package:learning_pwa/services/software_learning/excel_workbook_check_service.dart';

/// What each hint code from the checker means, in the learner's words.
String excelCheckHint(String code) => switch (code) {
  'ok' =>
    'Your total in C10 is a formula that adds each of the eight amounts '
        'exactly once.',
  'total_typed' =>
    'C10 holds a typed number, not a formula. A typed total does not update '
        'when an amount changes. Use a formula such as =SUM(C2:C9).',
  'range_missing_rows' =>
    'The formula in C10 leaves out one or more of the amounts in C2 to C9.',
  'range_extra_cells' =>
    'The formula in C10 includes cells outside C2 to C9, such as the heading.',
  'range_includes_total' =>
    'The formula in C10 includes C10 itself, which is a circular reference.',
  'range_counted_twice' =>
    'The formula in C10 adds at least one amount more than once.',
  'sheet_missing' =>
    'No sheet named Budget was found. Rename the sheet tab to Budget.',
  'amounts_missing' =>
    'One or more of the cells C2 to C9 are empty. Type all eight amounts '
        'shown here.',
  'amounts_text' =>
    'One or more amounts in C2 to C9 are stored as text. Retype them as '
        'numbers.',
  'amounts_formula' =>
    'One or more of the cells C2 to C9 hold a formula. Type the amounts as '
        'plain numbers.',
  'amounts_not_numbers' =>
    'One or more of the cells C2 to C9 are not plain numbers.',
  'amounts_different' =>
    "The amounts in C2 to C9 don't match the ones shown here. They change "
        "with every attempt, so check you typed this attempt's numbers.",
  'total_missing' => 'C10 is empty. Put your total formula in C10.',
  'formula_unsupported' =>
    "C10 uses a formula this check can't verify. Use SUM over the range, or "
        'add the cells with +.',
  'formula_external' =>
    'C10 refers to another workbook or a table. Refer to the cells on the '
        'Budget sheet directly.',
  'empty' => 'That file is empty.',
  'too_large' =>
    'That file is larger than 1 MB. This exercise needs only a small '
        'workbook.',
  'not_xlsx' =>
    "That isn't an .xlsx workbook. In Excel, choose Save As and pick Excel "
        'Workbook (.xlsx).',
  'password_protected' =>
    'The workbook is password-protected. Remove the password and save it '
        'again.',
  'macros' =>
    'The workbook contains macros or embedded content. Save it as a plain '
        'Excel Workbook (.xlsx).',
  'linked_workbook' =>
    'The workbook links to other workbooks or data connections. Remove the '
        'links and save it again.',
  'not_a_workbook' => "That file isn't an Excel workbook.",
  'archive_damaged' || 'workbook_damaged' =>
    'The file looks damaged. Save it again from Excel and retry.',
  _ =>
    "The file is in a form this check can't open. Save it as a standard "
        'Excel Workbook (.xlsx) and retry.',
};

String excelCriterionLabel(String id) => switch (id) {
  'sheet' => 'A sheet named Budget',
  'amounts' => "This attempt's amounts in C2 to C9",
  'formula' => 'C10 is a formula',
  'range' => 'The formula adds each amount once',
  _ => id,
};

String excelFailureMessage(ExcelCheckFailure failure) => switch (failure) {
  ExcelCheckFailure.off =>
    "Workbook checking isn't available right now. You can still use the "
        'self-check in this lesson.',
  ExcelCheckFailure.signInRequired => 'Sign in again to continue.',
  ExcelCheckFailure.accountRequired =>
    'Sign in with an account to upload a workbook.',
  ExcelCheckFailure.attemptOpen =>
    'You already have two attempts open, perhaps on another device. An '
        'attempt closes 45 minutes after it starts.',
  ExcelCheckFailure.dailyLimit =>
    "You've started 12 attempts in the last day, which is the limit. Try "
        'again tomorrow.',
  ExcelCheckFailure.expired =>
    'This attempt has run out of time. Get new amounts to try again.',
  ExcelCheckFailure.limit =>
    "You've used all the checks for this attempt. Get new amounts to try "
        'again.',
  ExcelCheckFailure.tooSoon => 'Wait a few seconds, then try again.',
  ExcelCheckFailure.finished => 'This attempt already has its result.',
  ExcelCheckFailure.tooLarge => excelCheckHint('too_large'),
  ExcelCheckFailure.empty => excelCheckHint('empty'),
  ExcelCheckFailure.notFound =>
    'This attempt is no longer available. Get new amounts to try again.',
  ExcelCheckFailure.unavailable =>
    "Couldn't check the workbook just now. Try again in a moment.",
};

/// The Excel Budget exercise with a server check of the learner's own
/// workbook. Shown only while `learning.excel_workbook_check` is on.
class ExcelWorkbookCheckCard extends ConsumerStatefulWidget {
  const ExcelWorkbookCheckCard({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  ConsumerState<ExcelWorkbookCheckCard> createState() =>
      _ExcelWorkbookCheckCardState();
}

class _ExcelWorkbookCheckCardState
    extends ConsumerState<ExcelWorkbookCheckCard> {
  bool _loading = true;
  bool _busy = false;
  ExcelAttempt? _attempt;
  ExcelCheckFailure? _failure;

  ExcelWorkbookCheckApi get _api => ref.read(excelWorkbookCheckApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final attempt = await _api.current();
    if (!mounted) return;
    setState(() {
      _attempt = attempt;
      _loading = false;
    });
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final previous = _attempt;
    try {
      // An open attempt counts towards the two that may be open at once.
      if (previous != null && !previous.finished) {
        await _api.discard(previous.id);
      }
      final attempt = await _api.start();
      if (!mounted) return;
      setState(() => _attempt = attempt);
    } on ExcelCheckException catch (e) {
      if (!mounted) return;
      setState(() => _failure = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseAndCheck() async {
    final attempt = _attempt;
    if (_busy || attempt == null) return;
    setState(() => _failure = null);
    final picked = await ref.read(workbookPickerProvider)(
      maxBytes: attempt.maxBytes,
    );
    if (!mounted || picked == null) return;
    final bytes = picked.bytes;
    if (bytes == null) {
      setState(() => _failure = ExcelCheckFailure.tooLarge);
      return;
    }
    if (bytes.isEmpty) {
      setState(() => _failure = ExcelCheckFailure.empty);
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await _api.check(attempt.id, bytes);
      if (!mounted) return;
      setState(() => _attempt = attempt.afterCheck(result));
    } on ExcelCheckException catch (e) {
      // What the server now says about the attempt (out of time, finished
      // elsewhere, gone) is more reliable than what this card remembers.
      final refreshed = switch (e.failure) {
        ExcelCheckFailure.expired ||
        ExcelCheckFailure.finished ||
        ExcelCheckFailure.limit ||
        ExcelCheckFailure.notFound => await _api.current(),
        _ => _attempt,
      };
      if (!mounted) return;
      setState(() {
        _failure = e.failure;
        _attempt = e.failure == ExcelCheckFailure.notFound
            ? refreshed
            : refreshed ?? _attempt;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final experimental = ref.watch(excelWorkbookCheckExperimentalProvider);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.fact_check_outlined,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Have your workbook checked',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (experimental)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  child: Text(
                    'Experimental',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ..._body(context),
        ],
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: LinearProgressIndicator(),
        ),
      ];
    }
    if (!_api.hasPermanentAccount) {
      return [
        _text(
          context,
          'Sign in with an account to upload your workbook and have its '
          'total formula checked. The self-check in this lesson works '
          'without an account.',
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => GoRouter.maybeOf(context)?.go('/login'),
          child: const Text('Sign in'),
        ),
      ];
    }

    final attempt = _attempt;
    final failure = _failure;
    final failureBanner = failure == null
        ? const <Widget>[]
        : [
            _Banner(
              tone: _Tone.warning,
              title: null,
              message: excelFailureMessage(failure),
            ),
            const SizedBox(height: 10),
          ];

    if (attempt == null) {
      return [
        ...failureBanner,
        _text(
          context,
          'Get a set of amounts, build the Budget sheet in Excel, then '
          'upload the saved workbook. The check confirms that your total in '
          'C10 is a formula that adds each amount exactly once.',
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: Text(_busy ? 'Getting amounts…' : 'Get my amounts'),
        ),
      ];
    }

    final result = attempt.lastResult;
    if (attempt.finished && result != null) {
      final passed = result.outcome == ExcelCheckOutcome.pass;
      return [
        ...failureBanner,
        _Banner(
          tone: passed ? _Tone.success : _Tone.warning,
          title: passed ? 'Checked: correct' : 'Not yet',
          message: excelCheckHint(result.code),
        ),
        const SizedBox(height: 10),
        _Criteria(result.criteria),
        const SizedBox(height: 8),
        _text(
          context,
          passed
              ? 'Saved to your skill record as checked practice for adding '
                    'a range of cells.'
              : 'This result is saved to your skill record. Each attempt is '
                    'marked once; try again with new numbers.',
          small: true,
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _busy ? null : _start,
          child: Text(
            passed
                ? 'Practise again with new numbers'
                : 'Try again with new numbers',
          ),
        ),
      ];
    }

    final expired = attempt.expiredAt(widget.now());
    final usedUp = attempt.checksLeft == 0;
    final canPick = ref.watch(workbookPickerAvailableProvider);
    final until = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(attempt.expiresAt.toLocal()));

    // Said once: the attempt's own state already explains these two.
    final repeated =
        (expired && failure == ExcelCheckFailure.expired) ||
        (usedUp && failure == ExcelCheckFailure.limit);

    return [
      if (!repeated) ...failureBanner,
      _text(context, 'Your amounts for this attempt', strong: true),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in attempt.amounts.entries)
            _AmountChip(cell: entry.key, amount: entry.value),
        ],
      ),
      const SizedBox(height: 12),
      _text(
        context,
        '1. Name the sheet Budget.\n'
        '2. Type these amounts into C2 to C9.\n'
        '3. In C10, write a formula that adds them.\n'
        '4. Save as an Excel Workbook (.xlsx) and upload it here.',
      ),
      const SizedBox(height: 10),
      if (result != null) ...[
        _Banner(
          tone: _Tone.info,
          title: 'Put this right, save, and upload again',
          message: excelCheckHint(result.code),
        ),
        const SizedBox(height: 10),
      ],
      if (expired)
        _Banner(
          tone: _Tone.warning,
          title: null,
          message: excelFailureMessage(ExcelCheckFailure.expired),
        )
      else if (usedUp)
        _Banner(
          tone: _Tone.warning,
          title: null,
          message: excelFailureMessage(ExcelCheckFailure.limit),
        )
      else ...[
        _text(
          context,
          'What happens to your file: it is sent to LearningApp, checked, '
          'and discarded. It is not stored. We keep the result, a short '
          'hint code and a fingerprint of the file (SHA-256). A correct or '
          'not-yet result is saved to your skill record. Upload only this '
          'practice workbook, with nothing personal in it.',
          small: true,
        ),
        const SizedBox(height: 6),
        _text(
          context,
          'Checks left: ${attempt.checksLeft} of ${attempt.checksAllowed} · '
          'Open until $until',
          small: true,
        ),
      ],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (!expired && !usedUp)
            FilledButton.icon(
              onPressed: _busy || !canPick ? null : _chooseAndCheck,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_outlined, size: 18),
              label: Text(_busy ? 'Checking…' : 'Choose workbook (.xlsx)'),
            ),
          TextButton(
            onPressed: _busy ? null : _start,
            child: Text(
              expired || usedUp
                  ? 'Get new amounts'
                  : 'Start over with new numbers',
            ),
          ),
        ],
      ),
      if (!canPick && !expired && !usedUp) ...[
        const SizedBox(height: 6),
        _text(
          context,
          'Uploading a workbook is available in the web app.',
          small: true,
        ),
      ],
    ];
  }

  Widget _text(
    BuildContext context,
    String text, {
    bool small = false,
    bool strong = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: small ? 12.5 : 14,
        height: 1.45,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
        color: small ? scheme.onSurfaceVariant : scheme.onSurface,
      ),
    );
  }
}

enum _Tone { success, warning, info }

class _Banner extends StatelessWidget {
  const _Banner({
    required this.tone,
    required this.title,
    required this.message,
  });

  final _Tone tone;
  final String? title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (Color background, Color foreground, IconData icon) = switch (tone) {
      _Tone.success => (
        isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5),
        isDark ? const Color(0xFFD1FAE5) : const Color(0xFF065F46),
        Icons.check_circle_outline,
      ),
      _Tone.warning => (
        isDark ? const Color(0xFF78350F) : const Color(0xFFFFFBEB),
        isDark ? const Color(0xFFFEF3C7) : const Color(0xFF92400E),
        Icons.info_outline,
      ),
      _Tone.info => (
        isDark ? const Color(0xFF1E3A8A) : const Color(0xFFEFF6FF),
        isDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E40AF),
        Icons.build_circle_outlined,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: foreground),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        title!,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: foreground,
                        ),
                      ),
                    ),
                  Text(
                    message,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      height: 1.45,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.cell, required this.amount});

  final String cell;
  final num amount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$cell: $amount',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              cell,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$amount',
              // Only Regular and Bold of Roboto Mono are bundled.
              style: GoogleFonts.robotoMono(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Criteria extends StatelessWidget {
  const _Criteria(this.criteria);

  final List<ExcelCriterion> criteria;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final criterion in criteria)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Icon(
                  switch (criterion.passed) {
                    true => Icons.check,
                    false => Icons.close,
                    null => Icons.remove,
                  },
                  size: 16,
                  color: switch (criterion.passed) {
                    true => const Color(0xFF10B981),
                    false => const Color(0xFFD97706),
                    null => scheme.onSurfaceVariant,
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    excelCriterionLabel(criterion.id) +
                        switch (criterion.passed) {
                          true => '',
                          false => ' (not met)',
                          null => ' (not checked)',
                        },
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
