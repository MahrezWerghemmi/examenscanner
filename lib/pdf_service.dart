import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'models.dart';
import 'sheet_layout.dart';
import 'qr_payload.dart';
import 'store.dart';

class PdfService {
  static const double mm = PdfPageFormat.mm;

  // Use the PDF package's built-in fonts so PDF generation works offline.
  static Future<pw.ThemeData?> _theme() async => null;

  static String _safe(String s) => s.trim().isEmpty
      ? 'examen'
      : s.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');

  // ------------------------------------------------------------ PDF examen
  static Future<Uint8List> examPdf(Exam exam) async {
    exam.ensureLayouts();
    final doc = pw.Document(theme: await _theme());
    for (var v = 0; v < exam.versionsCount; v++) {
      final letter = versionLetter(v);
      final layout = exam.layouts[letter]!;
      final widgets = <pw.Widget>[
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    exam.title,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (exam.subject.isNotEmpty)
                    pw.Text(
                      exam.subject,
                      style: const pw.TextStyle(fontSize: 12),
                    ),
                  pw.Text('QCM', style: const pw.TextStyle(fontSize: 11)),
                ],
              ),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
              child: pw.Text(
                'Version $letter',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                'Nom et prenom : ................................................',
              ),
            ),
            pw.Expanded(child: pw.Text('Classe / Groupe : ..................')),
            pw.Text('Date : ............'),
          ],
        ),
        pw.Divider(),
        pw.SizedBox(height: 4),
      ];
      for (var p = 0; p < layout.qOrder.length; p++) {
        final q = exam.questions[layout.qOrder[p]];
        final order = layout.optOrder[p];
        widgets.add(
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${p + 1}. ${q.text}',
                  style: pw.TextStyle(
                    fontSize: 11.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 3),
                for (var i = 0; i < 4; i++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(left: 16, top: 2),
                    child: pw.Text(
                      '${kLetters[i]})  ${q.options[order[i]]}',
                      style: const pw.TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          footer: (ctx) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Version $letter - page ${ctx.pageNumber}/${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
          build: (ctx) => widgets,
        ),
      );
    }
    return doc.save();
  }

  // ------------------------------------------------------------ PDF fiches
  static Future<Uint8List> sheetsPdf(Exam exam, int perVersion) async {
    exam.ensureLayouts();
    final doc = pw.Document(theme: await _theme());
    const cellW = 105.0, cellH = 99.0;
    final registeredSheets = <Map<String, Object>>[];
    for (var v = 0; v < exam.versionsCount; v++) {
      final letter = versionLetter(v);
      final pages = (perVersion / 6).ceil();
      for (var p = 0; p < pages; p++) {
        final count = min(6, perVersion - p * 6);
        final sheetIds = List.generate(
          count,
          (_) => SheetQrPayload.newSheetId(),
        );
        registeredSheets.addAll(
          sheetIds.map(
            (id) => <String, Object>{
              'sheet_id': id,
              'exam_id': exam.id,
              'version_name': letter,
              'template_version': 1,
              'created_at': DateTime.now().millisecondsSinceEpoch,
            },
          ),
        );
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (ctx) => pw.SizedBox(
              width: PdfPageFormat.a4.width,
              height: PdfPageFormat.a4.height,
              child: pw.Stack(
                children: [
                  for (var i = 0; i < count; i++)
                    pw.Positioned(
                      left:
                          ((i % 2) * cellW + (cellW - SheetLayout.fw) / 2) * mm,
                      top:
                          ((i ~/ 2) * cellH + (cellH - SheetLayout.fh) / 2) *
                          mm,
                      child: _sheet(exam, letter, sheetIds[i]),
                    ),
                ],
              ),
            ),
          ),
        );
      }
    }
    final bytes = await doc.save();
    await Store.I.registerAnswerSheets(registeredSheets);
    return bytes;
  }

  static pw.Widget _rect(
    double x,
    double y,
    double w,
    double h, {
    PdfColor? fill,
    double border = 0,
    PdfColor? borderColor,
  }) {
    return pw.Positioned(
      left: x * mm,
      top: y * mm,
      child: pw.Container(
        width: w * mm,
        height: h * mm,
        decoration: pw.BoxDecoration(
          color: fill,
          border: border > 0
              ? pw.Border.all(
                  color: borderColor ?? PdfColors.black,
                  width: border,
                )
              : null,
        ),
      ),
    );
  }

  static pw.Widget _text(
    String s,
    double x,
    double y, {
    double size = 6,
    bool bold = false,
    double? w,
    bool center = false,
  }) {
    final t = pw.Text(
      s,
      maxLines: 1,
      textAlign: center ? pw.TextAlign.center : pw.TextAlign.left,
      style: pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    );
    return pw.Positioned(
      left: x * mm,
      top: y * mm,
      child: w == null ? t : pw.SizedBox(width: w * mm, child: t),
    );
  }

  static pw.Widget _sheet(Exam e, String letter, String sheetId) {
    final n = e.questions.length;
    final k = PdfColors.black;
    final m = SheetLayout.marker;
    final c = <pw.Widget>[];

    // reperes noirs des 4 coins (utilises par le scanner)
    c.add(_rect(0, 0, m, m, fill: k));
    c.add(_rect(SheetLayout.fw - m, 0, m, m, fill: k));
    c.add(_rect(0, SheetLayout.fh - m, m, m, fill: k));
    c.add(_rect(SheetLayout.fw - m, SheetLayout.fh - m, m, m, fill: k));

    // QR code = examen + version
    c.add(
      pw.Positioned(
        left: 69 * mm,
        top: 1.5 * mm,
        child: pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: SheetQrPayload(
            examId: e.id,
            versionName: letter,
            sheetId: sheetId,
          ).encode(),
          width: 18 * mm,
          height: 18 * mm,
          drawText: false,
        ),
      ),
    );

    // en-tete
    c.add(
      _text('GRILLE DE REPONSES - QCM', 26, 1.5, size: 6.4, bold: true, w: 41),
    );
    c.add(_text(e.title, 26, 5.6, size: 6.1, w: 41));
    c.add(_text(e.subject, 26, 9.2, size: 5.2, w: 41));
    c.add(_text('Version $letter', 26, 12.2, size: 8, bold: true, w: 30));
    c.add(_text('Noircissez complètement la case,', 26, 15.1, size: 4, w: 41));
    c.add(_text('ne faites pas une croix.', 26, 17.1, size: 4, w: 41));

    // identite
    c.add(_text('Nom et prenom :', 7, 20, size: 6));
    c.add(_rect(31, 24.5, 56, 0.25, fill: k));
    c.add(_text('Classe / Groupe :', 7, 27.5, size: 6));
    c.add(_rect(32, 31.5, 30, 0.25, fill: k));
    c.add(_text('Date :', 63, 27.5, size: 6));
    c.add(_rect(71, 31.5, 16, 0.25, fill: k));

    // deux tableaux : 1-10 et 11-20
    for (var t = 0; t < 2; t++) {
      final x0 = SheetLayout.tableLeft(t);
      final top = SheetLayout.tableTop;
      c.add(
        _rect(x0, top, SheetLayout.tableW, SheetLayout.rowH * 11, border: 0.7),
      );
      c.add(
        _rect(x0, top + SheetLayout.rowH, SheetLayout.tableW, 0.25, fill: k),
      );
      c.add(
        _rect(
          x0 + SheetLayout.qColW,
          top,
          0.25,
          SheetLayout.rowH * 11,
          fill: k,
        ),
      );
      c.add(
        _text(
          'Q',
          x0,
          top + 0.9,
          size: 5.5,
          bold: true,
          w: SheetLayout.qColW,
          center: true,
        ),
      );
      for (var o = 0; o < 4; o++) {
        c.add(
          _text(
            kLetters[o],
            SheetLayout.bubbleCx(t, o) - 3,
            top + 0.9,
            size: 5.5,
            bold: true,
            w: 6,
            center: true,
          ),
        );
      }
      for (var r = 0; r < 10; r++) {
        final q = t * 10 + r;
        if (q >= n) continue;
        final cy = SheetLayout.bubbleCy(r);
        if (r > 0) {
          c.add(
            _rect(
              x0,
              top + SheetLayout.rowH * (r + 1),
              SheetLayout.tableW,
              0.15,
              fill: PdfColors.grey500,
            ),
          );
        }
        c.add(
          _text(
            '${q + 1}',
            x0,
            cy - 1.1,
            size: 5.5,
            w: SheetLayout.qColW,
            center: true,
          ),
        );
        for (var o = 0; o < 4; o++) {
          final cx = SheetLayout.bubbleCx(t, o);
          c.add(
            _rect(
              cx - SheetLayout.bubble / 2,
              cy - SheetLayout.bubble / 2,
              SheetLayout.bubble,
              SheetLayout.bubble,
              border: 0.5,
            ),
          );
        }
      }
    }

    c.add(_text('Note :            / 20', 8, 82, size: 6.5));
    c.add(_text('Signature :', 50, 82, size: 6.5));

    return pw.SizedBox(
      width: SheetLayout.fw * mm,
      height: SheetLayout.fh * mm,
      child: pw.Stack(children: c),
    );
  }

  // ------------------------------------------------------------ actions UI
  static Future<void> shareExam(BuildContext context, Exam exam) async {
    final msg = ScaffoldMessenger.of(context);
    try {
      final bytes = await examPdf(exam);
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'examen_${_safe(exam.title)}.pdf',
      );
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Erreur PDF : $e')));
    }
  }

  static Future<void> shareSheets(BuildContext context, Exam exam) async {
    final msg = ScaffoldMessenger.of(context);
    final ctrl = TextEditingController(text: '12');
    final n = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Fiches de reponses'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Nombre de fiches par version (6 par page A4)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text) ?? 6),
            child: const Text('Generer'),
          ),
        ],
      ),
    );
    if (n == null || n < 1) return;
    try {
      final bytes = await sheetsPdf(exam, n);
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'fiches_${_safe(exam.title)}.pdf',
      );
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Erreur PDF : $e')));
    }
  }
}
