import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/widgets/lesson/blocks/callout_block_widget.dart';
import 'package:learning_pwa/widgets/lesson/blocks/markdown_block_widget.dart';
import 'package:learning_pwa/widgets/lesson/blocks/table_block_widget.dart';

/// On a phone, lesson tables broke words in the middle (found 2026-12-03).
const _memory = '''
| Memory System | Nature of Knowledge | Neural Substrates | Representative Example |
| :--- | :--- | :--- | :--- |
| **Explicit / Declarative (Episodic)** | Personally experienced autobiographical life events | Hippocampus, Prefrontal Cortex | Remembering your high school graduation ceremony |
''';

const _radicals = r'''
| Exponential Form | Radical Form | Simplified Example |
| :--- | :--- | :--- |
| $a^{1/2}$ | $\sqrt{a}$ | $36^{1/2} = \sqrt{36} = 6$ |
''';

const _short = '''
| Percent | Decimal |
| --- | --- |
| 6% | 0.06 |
''';

LessonBlock _block(String type, Map<String, dynamic> content) =>
    LessonBlock.fromJson({
      'id': 'b1',
      'lesson_id': 'l1',
      'block_type': type,
      'sort_order': 1,
      'content': content,
    });

void main() {
  Future<void> pump(WidgetTester tester, double width, Widget child) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [child],
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  }

  /// The table's paragraphs that are narrower than their longest word.
  List<String> brokenWords(WidgetTester tester) => [
        for (final p in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(Table),
            matching: find.byType(RichText),
          ),
        ))
          if (!p.text.toPlainText().contains('￼') &&
              p.getMinIntrinsicWidth(double.infinity) > p.size.width + 0.5)
            p.text.toPlainText(),
      ];

  bool scrollsSideways(WidgetTester tester) => tester
      .widgetList<SingleChildScrollView>(find.ancestor(
        of: find.byType(Table),
        matching: find.byType(SingleChildScrollView),
      ))
      .any((s) => s.scrollDirection == Axis.horizontal);

  for (final width in [320.0, 375.0]) {
    testWidgets('a four-column table keeps words whole at $width px',
        (tester) async {
      await pump(tester, width,
          MarkdownBlockWidget(block: _block('markdown', {'text': _memory})));
      expect(brokenWords(tester), isEmpty);
      expect(scrollsSideways(tester), isTrue);
      // Wrapped to a readable width, not one endless line per cell.
      expect(tester.getSize(find.byType(Table)).width, lessThan(900));
    });
  }

  testWidgets('a table of roots and powers lays out on a phone',
      (tester) async {
    await pump(tester, 375,
        MarkdownBlockWidget(block: _block('markdown', {'text': _radicals})));
    expect(brokenWords(tester), isEmpty);
  });

  testWidgets('a formula with bars stays in its own cell', (tester) async {
    await pump(
        tester,
        375,
        MarkdownBlockWidget(
            block: _block('markdown', {
          'text': r'''
| Function | Formula | Domain | Range |
| :--- | :--- | :--- | :--- |
| Absolute Value | $f(x) = |x|$ | $(-\infty, \infty)$ | $[0, \infty)$ |
''',
        })));
    expect(find.byType(Math), findsNWidgets(3));
    expect(find.textContaining(r'$'), findsNothing);
  });

  testWidgets('a table inside a card keeps words whole', (tester) async {
    await pump(
        tester,
        375,
        CalloutBlockWidget(
            block: _block('callout', {'type': 'info', 'body': _memory})));
    expect(brokenWords(tester), isEmpty);
  });

  testWidgets('a card is tall enough for text with root signs',
      (tester) async {
    await pump(
        tester,
        375,
        CalloutBlockWidget(
            block: _block('key_concept', {
          'title': 'Roots',
          'body': r'Even roots ($\sqrt{x}$, $\sqrt[4]{x}$) must not be negative. '
              r'Odd roots ($\sqrt[3]{x}$) are defined for all real numbers.',
        })));
    final card = tester.getRect(find.byType(CalloutBlockWidget));
    final text = tester.getRect(find.byType(MarkdownBody));
    // Card margin 12, border 1.5 and padding 16 below the text.
    expect(card.bottom - text.bottom, greaterThanOrEqualTo(12 + 1.5 + 15));
  });

  testWidgets('a markdown table block lays out on a phone', (tester) async {
    await pump(tester, 375,
        TableBlockWidget(block: _block('table', {'markdown': _memory})));
    expect(brokenWords(tester), isEmpty);
    expect(tester.getSize(find.byType(Table)).width, greaterThan(300));
  });

  testWidgets('a short table and a wide screen still fill the width',
      (tester) async {
    await pump(tester, 375,
        MarkdownBlockWidget(block: _block('markdown', {'text': _short})));
    expect(scrollsSideways(tester), isFalse);
    expect(tester.getSize(find.byType(Table)).width, 335);

    await pump(tester, 860,
        MarkdownBlockWidget(block: _block('markdown', {'text': _radicals})));
    expect(scrollsSideways(tester), isFalse);
    expect(tester.getSize(find.byType(Table)).width, 820);
  });
}
