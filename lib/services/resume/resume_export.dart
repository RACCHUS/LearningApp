import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/services/resume/resume_layout.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Builds the résumé files on the device (plan NS-3 §5.3). Nothing is
/// uploaded: the bytes go straight to a browser download.
///
/// Imported only by the deferred résumé screen, so the `pdf` package is not
/// in the app's first download.
class ResumeExport {
  ResumeExport({Future<ByteData> Function(String asset)? loadAsset})
    : _loadAsset = loadAsset ?? rootBundle.load;

  final Future<ByteData> Function(String asset) _loadAsset;

  static const _regularFont = 'assets/fonts/inter/Inter-Regular.ttf';
  static const _boldFont = 'assets/fonts/inter/Inter-Bold.ttf';

  pw.ThemeData? _theme;

  /// The app's own Inter font, embedded so the PDF's text is real, readable
  /// and searchable (the standard PDF fonts lack many accented letters).
  Future<pw.ThemeData> _fonts() async => _theme ??= pw.ThemeData.withFont(
    base: pw.Font.ttf(await _loadAsset(_regularFont)),
    bold: pw.Font.ttf(await _loadAsset(_boldFont)),
  );

  Future<pw.Document> _document(Resume resume) async {
    final layout = ResumeLayout.of(resume);
    final doc = pw.Document(
      theme: await _fonts(),
      title: layout.name.isEmpty ? 'Résumé' : 'Résumé - ${layout.name}',
      author: layout.name.isEmpty ? null : layout.name,
      creator: 'LearningApp',
      producer: 'LearningApp',
    );
    const ink = PdfColors.black;
    final body = pw.TextStyle(fontSize: 10.5, color: ink, lineSpacing: 1.5);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter.copyWith(
          marginLeft: 0.75 * PdfPageFormat.inch,
          marginRight: 0.75 * PdfPageFormat.inch,
          marginTop: 0.7 * PdfPageFormat.inch,
          marginBottom: 0.7 * PdfPageFormat.inch,
        ),
        build: (context) => [
          if (layout.name.isNotEmpty)
            pw.Text(
              layout.name,
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: ink,
              ),
            ),
          if (layout.headline.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                layout.headline,
                style: body.copyWith(fontSize: 12),
              ),
            ),
          for (final section in layout.sections) ...[
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 12, bottom: 4),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text(
                    section.heading.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 11.5,
                      fontWeight: pw.FontWeight.bold,
                      color: ink,
                      letterSpacing: 0.6,
                    ),
                  ),
                  pw.Divider(height: 4, thickness: 0.6, color: ink),
                ],
              ),
            ),
            for (final (i, block) in section.blocks.indexed) ...[
              if (i > 0) pw.SizedBox(height: 6),
              if (block.title.isNotEmpty)
                pw.Text(
                  block.title,
                  style: body.copyWith(fontWeight: pw.FontWeight.bold),
                ),
              if (block.detail.isNotEmpty) pw.Text(block.detail, style: body),
              if (block.text.isNotEmpty) pw.Text(block.text, style: body),
              for (final line in block.bullets)
                pw.Bullet(
                  text: line,
                  style: body,
                  bulletSize: 3,
                  bulletColor: ink,
                  margin: const pw.EdgeInsets.only(top: 1),
                  bulletMargin: const pw.EdgeInsets.only(
                    top: 5.5,
                    left: 6,
                    right: 6,
                  ),
                ),
            ],
          ],
        ],
      ),
    );
    return doc;
  }

  Future<Uint8List> pdf(Resume resume) async =>
      (await _document(resume)).save();

  /// How many pages the PDF has, for the federal two-page limit.
  Future<int> pdfPageCount(Resume resume) async {
    final doc = await _document(resume);
    await doc.save();
    return doc.document.pdfPageList.pages.length;
  }

  /// A minimal Word file: real paragraphs and the built-in Title and
  /// Heading 1 styles, so hiring software and Word both read its structure.
  static Uint8List docx(Resume resume) {
    final layout = ResumeLayout.of(resume);
    final body = StringBuffer();

    void para(String text, {String? style, bool bold = false, int? indent}) {
      body.write('<w:p>');
      if (style != null || indent != null) {
        body.write('<w:pPr>');
        if (style != null) body.write('<w:pStyle w:val="$style"/>');
        if (indent != null) {
          body.write('<w:ind w:left="$indent" w:hanging="240"/>');
        }
        body.write('</w:pPr>');
      }
      body.write('<w:r>');
      if (bold) body.write('<w:rPr><w:b/></w:rPr>');
      body.write('<w:t xml:space="preserve">${_xml(text)}</w:t></w:r></w:p>');
    }

    if (layout.name.isNotEmpty) para(layout.name, style: 'Title');
    if (layout.headline.isNotEmpty) para(layout.headline);
    for (final section in layout.sections) {
      para(section.heading, style: 'Heading1');
      for (final b in section.blocks) {
        if (b.title.isNotEmpty) para(b.title, bold: true);
        if (b.detail.isNotEmpty) para(b.detail);
        if (b.text.isNotEmpty) para(b.text);
        for (final line in b.bullets) {
          para('• $line', indent: 360);
        }
      }
    }

    const ns =
        'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
    final document =
        '$_xmlHead<w:document $ns><w:body>$body'
        '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/>'
        '<w:pgMar w:top="1008" w:right="1080" w:bottom="1008" w:left="1080" '
        'w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>'
        '</w:body></w:document>';

    final files = <String, String>{
      '[Content_Types].xml':
          '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
          '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
          '</Types>',
      '_rels/.rels':
          '$_xmlHead<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
          '</Relationships>',
      'docProps/core.xml':
          '$_xmlHead<cp:coreProperties '
          'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
          'xmlns:dc="http://purl.org/dc/elements/1.1/">'
          '<dc:title>${_xml(layout.name.isEmpty ? 'Résumé' : 'Résumé - ${layout.name}')}</dc:title>'
          '${layout.name.isEmpty ? '' : '<dc:creator>${_xml(layout.name)}</dc:creator>'}'
          '</cp:coreProperties>',
      'word/_rels/document.xml.rels':
          '$_xmlHead<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>',
      'word/styles.xml': _styles,
      'word/document.xml': document,
    };

    final archive = Archive();
    for (final f in files.entries) {
      final bytes = utf8.encode(f.value);
      archive.addFile(ArchiveFile(f.key, bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  /// The backup: JSON Resume, indented so it can be read.
  static Uint8List json(Resume resume) => Uint8List.fromList(
    utf8.encode(
      const JsonEncoder.withIndent('  ').convert(resume.toJsonResume()),
    ),
  );

  static const _xmlHead =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

  static const _styles =
      '$_xmlHead'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults><w:rPrDefault><w:rPr>'
      '<w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>'
      '<w:sz w:val="22"/><w:szCs w:val="22"/><w:lang w:val="en-US"/>'
      '</w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:spacing w:after="40" w:line="264" w:lineRule="auto"/></w:pPr></w:pPrDefault>'
      '</w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
      '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
      '<w:pPr><w:spacing w:after="60"/></w:pPr><w:rPr><w:b/><w:sz w:val="40"/><w:szCs w:val="40"/></w:rPr></w:style>'
      '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
      '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="60"/>'
      '<w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="000000"/></w:pBdr><w:outlineLvl w:val="0"/></w:pPr>'
      '<w:rPr><w:b/><w:caps/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr></w:style>'
      '</w:styles>';

  /// Escapes XML and drops characters XML 1.0 cannot hold.
  static String _xml(String s) => s
      .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
