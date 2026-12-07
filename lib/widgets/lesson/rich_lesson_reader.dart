import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:learning_pwa/models/assessment_item.dart';
import 'package:learning_pwa/models/learning_support/practice_hint.dart';
import 'package:learning_pwa/models/unified_lesson.dart';
import 'package:learning_pwa/widgets/lesson/blocks/lesson_block_renderer.dart';
import 'package:learning_pwa/widgets/mcq_options.dart';
import 'package:learning_pwa/widgets/provenance/provenance_inspector_sheet.dart';
import 'package:learning_pwa/widgets/assessment/assessment_item_renderer.dart';

/// Flagship Rich Lesson Block Reader for Phase D
///
/// Presents ordered polymorphic instructional blocks (Markdown, Callout, Code,
/// Table, Formula, Example, Practice Prompt, Image) with verified blueprint
/// citations, concept tags, adjustable typography, and integrated assessment.
class RichLessonReader extends StatefulWidget {
  final UnifiedLesson unifiedLesson;
  final VoidCallback? onCompleted;

  /// True when the page around the reader already shows the lesson title and
  /// a back button. The reader then draws no title bar of its own.
  final bool embedded;

  /// Reports the block nearest the top of the screen while reading, so a
  /// help trail can remember the exact place (master plan v2.6 §10.5).
  final ValueChanged<String>? onVisibleBlockChanged;

  /// A block to scroll back to once, e.g. after a refresh mid-help.
  final String? initialBlockId;

  /// Called after [initialBlockId] was shown (or could not be found).
  final VoidCallback? onInitialBlockHandled;

  /// Reports practice answers (practice prompts and check items) as
  /// `(itemId, correct)`. Items that cannot be scored are not reported.
  /// Practice only: callers must not record progress or mastery from it.
  final void Function(String itemId, bool correct)? onPracticeAnswered;

  /// Finds a hint for a practice question by its prompt (Phase 6,
  /// `learning.hints`). Null, the default, means no hints at all.
  final PracticeHint? Function(String prompt)? hintFor;

  /// Called with the same id as [onPracticeAnswered] the first time a
  /// question's hint is opened; its answers are then no first tries.
  final void Function(String itemId)? onHintOpened;

  const RichLessonReader({
    super.key,
    required this.unifiedLesson,
    this.onCompleted,
    this.embedded = false,
    this.onVisibleBlockChanged,
    this.initialBlockId,
    this.onInitialBlockHandled,
    this.onPracticeAnswered,
    this.hintFor,
    this.onHintOpened,
  });

  @override
  State<RichLessonReader> createState() => _RichLessonReaderState();
}

class _RichLessonReaderState extends State<RichLessonReader> {
  final ScrollController _scrollController = ScrollController();
  late int _attemptNonce =
      (DateTime.now().microsecondsSinceEpoch ^
          math.Random().nextInt(0x7FFFFFFF)) &
      0x7FFFFFFF;
  final Map<String, int> _itemAttemptNonces = {};
  final Map<String, List<int>> _itemLastOrders = {};
  final Map<String, List<int>> _itemPreviousOrders = {};
  double _scrollProgress = 0.0;
  double _fontSizeFactor = 1.0;
  bool _showAssessmentSection = false;
  final Map<String, GlobalKey> _blockKeys = {};
  String? _visibleBlockId;

  GlobalKey _keyFor(String blockId) =>
      _blockKeys.putIfAbsent(blockId, () => GlobalKey(debugLabel: blockId));

  /// The laid-out block whose top is closest above the reading line.
  void _reportVisibleBlock() {
    final report = widget.onVisibleBlockChanged;
    if (report == null || !_scrollController.hasClients) return;
    final readingLine = _scrollController.position.pixels + 48;
    String? best;
    String? first;
    var firstOffset = double.infinity;
    var bestOffset = double.negativeInfinity;
    for (final b in widget.unifiedLesson.effectiveBlocks) {
      final box =
          _blockKeys[b.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) continue;
      final top = viewport.getOffsetToReveal(box, 0).offset;
      if (top < firstOffset) {
        firstOffset = top;
        first = b.id;
      }
      if (top <= readingLine && top > bestOffset) {
        bestOffset = top;
        best = b.id;
      }
    }
    // Above the first block (e.g. the lesson header), the first visible
    // block is the reading position.
    best ??= first;
    if (best != null && best != _visibleBlockId) {
      _visibleBlockId = best;
      report(best);
    }
  }

  /// Scrolls until [blockId] is laid out, then reveals it near the top.
  Future<void> _scrollToBlock(String blockId) async {
    try {
      for (var i = 0; i < 60 && mounted; i++) {
        final ctx = _blockKeys[blockId]?.currentContext;
        if (ctx != null && ctx.mounted) {
          await Scrollable.ensureVisible(ctx, alignment: 0.05);
          return;
        }
        if (!_scrollController.hasClients) return;
        final pos = _scrollController.position;
        if (pos.pixels >= pos.maxScrollExtent) return;
        _scrollController.jumpTo(
          math.min(
            pos.pixels + pos.viewportDimension * 0.8,
            pos.maxScrollExtent,
          ),
        );
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      widget.onInitialBlockHandled?.call();
    }
  }

  int get attemptNonce => _attemptNonce;

  int attemptNonceForItem(String itemId) {
    final existing = _itemAttemptNonces[itemId];
    if (existing != null) return existing;
    final matching = widget.unifiedLesson.assessmentItems
        .where((i) => i.id == itemId)
        .toList();
    if (matching.isNotEmpty) {
      return _assignNextNonceForItem(matching.first);
    }
    return _attemptNonce;
  }

  @override
  void initState() {
    super.initState();
    if (_attemptNonce == 0) {
      _attemptNonce = 0x5bf03635;
    }
    _refreshAllItemNonces();
    _scrollController.addListener(_onScroll);
    final initial = widget.initialBlockId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (initial != null &&
          widget.unifiedLesson.effectiveBlocks.any((b) => b.id == initial)) {
        _scrollToBlock(initial);
      } else {
        if (initial != null) widget.onInitialBlockHandled?.call();
        _reportVisibleBlock();
      }
    });
  }

  @override
  void didUpdateWidget(covariant RichLessonReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.unifiedLesson != widget.unifiedLesson) {
      _refreshAllItemNonces();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  int _assignNextNonceForItem(AssessmentItem item) {
    final optionsRaw = item.responseSpec['options'] as List?;
    final options = optionsRaw?.map((e) => e.toString()).toList();
    final previousOrder = _itemLastOrders[item.id] != null
        ? List<int>.from(_itemLastOrders[item.id]!)
        : null;
    if (previousOrder != null) {
      _itemPreviousOrders[item.id] = previousOrder;
    }
    _attemptNonce = McqOptions.nextPresentationNonce(
      currentNonce: _attemptNonce,
      options: options,
      itemHash: item.id.hashCode,
      previousOrder: previousOrder,
    );
    _itemAttemptNonces[item.id] = _attemptNonce;
    if (options != null && options.length > 1) {
      _itemLastOrders[item.id] = McqOptions.computePresentationOrder(
        options,
        presentationSeed: _attemptNonce ^ item.id.hashCode,
        shuffle: true,
        avoidOrder: previousOrder,
      );
    }
    return _attemptNonce;
  }

  void _refreshAllItemNonces() {
    for (final item in widget.unifiedLesson.assessmentItems) {
      _assignNextNonceForItem(item);
    }
  }

  /// Retries a specific assessment item with a fresh per-attempt nonce.
  void retryAssessmentItem(String itemId) {
    final matching = widget.unifiedLesson.assessmentItems
        .where((i) => i.id == itemId)
        .toList();
    if (matching.isEmpty) return;
    setState(() {
      _assignNextNonceForItem(matching.first);
    });
  }

  /// Re-presents all assessment items in the evaluation section with fresh per-attempt nonces.
  void resetAssessmentEvaluation() {
    setState(() {
      _showAssessmentSection = true;
      _refreshAllItemNonces();
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    _reportVisibleBlock();
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (maxScroll > 0) {
      final progress = (currentScroll / maxScroll).clamp(0.0, 1.0);
      if ((progress - _scrollProgress).abs() > 0.02) {
        setState(() => _scrollProgress = progress);
      }
    }
  }

  void _toggleFontSize() {
    setState(() {
      if (_fontSizeFactor == 1.0) {
        _fontSizeFactor = 1.15; // Large
      } else if (_fontSizeFactor == 1.15) {
        _fontSizeFactor = 0.9; // Compact
      } else {
        _fontSizeFactor = 1.0; // Standard
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final unified = widget.unifiedLesson;
    final lesson = unified.lesson;
    final blocks = unified.effectiveBlocks;
    final items = unified.assessmentItems;
    final concepts = unified.concepts;
    final provenance = unified.provenance;

    final progressBar = LinearProgressIndicator(
      value: _scrollProgress,
      backgroundColor: isDark
          ? const Color(0xFF1E293B)
          : const Color(0xFFE2E8F0),
      valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
      minHeight: 3.0,
    );
    final readerActions = [
      // Provenance Blueprint Citation Chip
      if (provenance.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: ActionChip(
            avatar: const Icon(
              Icons.verified_rounded,
              size: 16,
              color: Color(0xFF10B981),
            ),
            label: Text(
              'Sources',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF10B981),
              ),
            ),
            backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.12),
            side: BorderSide.none,
            onPressed: () => ProvenanceInspectorSheet.show(
              context,
              provenanceList: provenance,
              title: lesson.title,
            ),
          ),
        ),
      // Font Scaling Button
      IconButton(
        icon: const Icon(Icons.format_size_rounded),
        tooltip: 'Adjust text size',
        onPressed: _toggleFontSize,
      ),
    ];

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF090D16)
          : const Color(0xFFF8FAFC),
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
              elevation: 0,
              titleSpacing: 0,
              title: Text(
                lesson.title,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(3.0),
                child: progressBar,
              ),
              actions: readerActions,
            ),
      body: Column(
        children: [
          if (widget.embedded) progressBar,
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  children: [
                    // Lesson Header Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF131D31) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.embedded)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: readerActions,
                            ),
                          Text(
                            lesson.title,
                            style: GoogleFonts.outfit(
                              fontSize: 24 * _fontSizeFactor,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              height: 1.25,
                            ),
                          ),
                          if (lesson.description != null &&
                              lesson.description!.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              lesson.description!,
                              style: GoogleFonts.inter(
                                fontSize: 15 * _fontSizeFactor,
                                height: 1.5,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ],
                          // Canonical Concept Badges
                          if (concepts.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: concepts.map((c) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E293B)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.hub_outlined,
                                        size: 13,
                                        color: Color(0xFF6366F1),
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          c.name,
                                          style: GoogleFonts.inter(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: isDark
                                                ? Colors.grey[200]
                                                : const Color(0xFF334155),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Ordered Lesson Blocks
                    ...blocks.map(
                      (b) => KeyedSubtree(
                        key: _keyFor(b.id),
                        child: LessonBlockRenderer(
                          block: b,
                          fontSizeFactor: _fontSizeFactor,
                          onPracticeChecked: widget.onPracticeAnswered,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    // Assessment & Retrieval Section
                    if (items.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? [
                                    const Color(0xFF1E1B4B),
                                    const Color(0xFF0F172A),
                                  ]
                                : [
                                    const Color(0xFFEEF2FF),
                                    const Color(0xFFF8FAFC),
                                  ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF4338CA)
                                : const Color(0xFFC7D2FE),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF6366F1,
                                    ).withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.quiz_rounded,
                                    color: Color(0xFF6366F1),
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Knowledge Retrieval & Check',
                                        style: GoogleFonts.outfit(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : const Color(0xFF1E1B4B),
                                        ),
                                      ),
                                      Text(
                                        '${items.length} interactive practice questions evaluate your readiness.',
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: isDark
                                              ? const Color(0xFFC7D2FE)
                                              : const Color(0xFF4338CA),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_showAssessmentSection)
                                  TextButton.icon(
                                    onPressed: resetAssessmentEvaluation,
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Retry All'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            if (!_showAssessmentSection)
                              ElevatedButton.icon(
                                onPressed: resetAssessmentEvaluation,
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  'Begin Practice Evaluation (${items.length} items)',
                                  style: GoogleFonts.outfit(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF6366F1),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            if (_showAssessmentSection) ...[
                              const Divider(height: 24),
                              ...items.map((item) {
                                final itemNonce = attemptNonceForItem(item.id);
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: AssessmentItemRenderer(
                                    key: ValueKey(item.id),
                                    item: item,
                                    presentationSeed: itemNonce,
                                    avoidOrder: _itemPreviousOrders[item.id],
                                    onPresentationOrderChanged: (order) {
                                      _itemLastOrders[item.id] = List<int>.from(
                                        order,
                                      );
                                    },
                                    onRetry: () => retryAssessmentItem(item.id),
                                    hint: widget.hintFor?.call(item.prompt),
                                    onHintOpened: widget.onHintOpened == null
                                        ? null
                                        : () => widget.onHintOpened!(
                                            'item:${item.id}',
                                          ),
                                    onAnswerSubmitted:
                                        widget.onPracticeAnswered == null
                                        ? null
                                        : (correct, _) =>
                                              widget.onPracticeAnswered!(
                                                'item:${item.id}',
                                                correct,
                                              ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                    // Lesson Complete Action Bar
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.flag_outlined,
                            color: theme.colorScheme.primary,
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'End of lesson',
                                  style: GoogleFonts.outfit(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  'Tap Done to mark this lesson complete.',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.grey[400]
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              widget.onCompleted?.call();
                              Navigator.of(context).maybePop();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.colorScheme.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text('Done'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
