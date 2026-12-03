import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:learning_pwa/widgets/lesson/blocks/markdown_math.dart';
import 'package:markdown/markdown.dart' as md;

/// Lesson markdown with math and tables that stay readable on a phone.
///
/// The markdown package gives every table column an equal share of the width,
/// so on a phone words broke in the middle ("Memor / y"). When an equal share
/// is too narrow, each column gets at least its longest word and the table
/// scrolls sideways if it has to.
class LessonMarkdownBody extends StatelessWidget {
  const LessonMarkdownBody({
    super.key,
    required this.data,
    required this.styleSheet,
  });

  final String data;
  final MarkdownStyleSheet styleSheet;

  @override
  Widget build(BuildContext context) {
    if (!data.contains('|')) return _body(data, styleSheet);
    final text = keepFormulaBarsInCells(data);
    return LayoutBuilder(
      builder: (context, constraints) => _body(
          text, _withReadableTables(context, text, constraints.maxWidth)),
    );
  }

  Widget _body(String text, MarkdownStyleSheet style) => MarkdownBody(
        data: text,
        inlineSyntaxes: lessonMarkdownInlineSyntaxes,
        builders: lessonMarkdownBuilders,
        styleSheet: style,
      );

  MarkdownStyleSheet _withReadableTables(
    BuildContext context,
    String text,
    double available,
  ) {
    const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 8);
    final widths = lessonTableColumnWidths(
      text,
      available: available,
      cellPadding: padding.horizontal,
      style: DefaultTextStyle.of(context)
          .style
          .merge(styleSheet.tableBody ?? Theme.of(context).textTheme.bodyMedium)
          // Headers and first columns are often bold, which is wider.
          .copyWith(fontWeight: FontWeight.bold),
      textScaler: MediaQuery.textScalerOf(context),
    );
    if (widths.isEmpty) return styleSheet;
    return styleSheet.copyWith(
      tableColumnWidth: _ReadableColumnWidth(widths),
      tableCellsPadding: padding,
      tablePadding: const EdgeInsets.only(bottom: 12),
      tableScrollbarThumbVisibility: true,
    );
  }
}

/// Escapes the bars of formulas such as `$|x|$` in table rows. Unescaped, they
/// end the cell and the rest of the row moves along or is lost.
@visibleForTesting
String keepFormulaBarsInCells(String data) => data.split('\n').map((line) {
      if (!line.trimLeft().startsWith('|')) return line;
      return line.replaceAllMapped(
        InlineMathSyntax().pattern,
        (m) => m[0]!.replaceAll(_bareBar, r'\|'),
      );
    }).join('\n');

final _bareBar = RegExp(r'(?<!\\)\|');

/// Column widths for the tables in [data], by number of columns. Empty when
/// every table is readable with equal columns.
@visibleForTesting
Map<int, List<double>> lessonTableColumnWidths(
  String data, {
  required double available,
  required double cellPadding,
  required TextStyle style,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  // Long text wraps, but not into a column thinner than this.
  const comfortable = 130.0;
  final smallest = <int, List<double>>{};
  final oneLine = <int, List<double>>{};

  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  );
  for (final row in _tableRows(data)) {
    final n = row.length;
    final least = smallest.putIfAbsent(n, () => List.filled(n, 0));
    final full = oneLine.putIfAbsent(n, () => List.filled(n, 0));
    for (var i = 0; i < n; i++) {
      painter.text = TextSpan(text: _cellText(row[i]), style: style);
      painter.layout();
      final line = painter.maxIntrinsicWidth.ceilToDouble() + 2;
      final word = painter.minIntrinsicWidth.ceilToDouble() + 2;
      least[i] = math.max(
        least[i],
        math.max(word, math.min(line, comfortable)) + cellPadding,
      );
      full[i] = math.max(full[i], line + cellPadding);
    }
  }
  painter.dispose();

  if (smallest.entries
      .every((e) => e.value.reduce(math.max) <= available / e.key)) {
    return const {};
  }
  return {
    for (final MapEntry(key: n, value: least) in smallest.entries)
      n: _shareSpareWidth(least, oneLine[n]!, available),
  };
}

/// Gives width left over to the columns whose text still wraps.
List<double> _shareSpareWidth(
  List<double> least,
  List<double> full,
  double available,
) {
  final spare = available - least.fold<double>(0, (a, b) => a + b);
  if (spare <= 0) return least;
  final wanted = [
    for (var i = 0; i < least.length; i++) full[i] - least[i],
  ];
  final total = wanted.fold<double>(0, (a, b) => a + b);
  return [
    for (var i = 0; i < least.length; i++)
      least[i] +
          (total > 0 ? spare * wanted[i] / total : spare / least.length),
  ];
}

Iterable<List<md.Element>> _tableRows(String data) sync* {
  final document = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: lessonMarkdownInlineSyntaxes,
    encodeHtml: false,
  );
  final pending = [...document.parse(data)];
  while (pending.isNotEmpty) {
    final node = pending.removeLast();
    if (node is! md.Element) continue;
    final children = node.children ?? const <md.Node>[];
    if (node.tag == 'tr') {
      yield children.whereType<md.Element>().toList();
    } else {
      pending.addAll(children);
    }
  }
}

/// The cell as plain text. Math cannot wrap, so its spaces do not break.
String _cellText(md.Node node) {
  if (node is! md.Element) return node.textContent;
  if (node.tag != 'math') {
    return (node.children ?? const <md.Node>[]).map(_cellText).join();
  }
  return node.textContent
      .replaceAllMapped(
        RegExp(r'\\(?:text|mathrm|mathbf|textbf)\{([^}]*)\}'),
        (m) => m[1]!,
      )
      .replaceAll(RegExp(r'\\(?:left|right|displaystyle)(?![a-zA-Z])'), '')
      .replaceAll(RegExp(r'\\[a-zA-Z]+'), 'M')
      .replaceAll(RegExp(r'[\\{}^_]'), '')
      .replaceAll(' ', '\u00a0');
}

/// Fixed widths by column. It extends [FixedColumnWidth] because that is what
/// makes the markdown package put the table in a sideways scroll view.
class _ReadableColumnWidth extends FixedColumnWidth {
  const _ReadableColumnWidth(this.widths) : super(0);

  final Map<int, List<double>> widths;

  double _widthOf(Iterable<RenderBox> cells) {
    final first = cells.firstOrNull;
    final table = first?.parent;
    if (first == null || table is! RenderTable) return 0;
    final columns = widths[table.columns];
    if (columns == null) return 0;
    for (var x = 0; x < table.columns; x++) {
      if (identical(table.column(x).firstOrNull, first)) return columns[x];
    }
    return 0;
  }

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      _widthOf(cells);

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      _widthOf(cells);
}
