import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import '../models.dart';
import '../omr.dart';
import '../store.dart';
import '../qr_payload.dart';
import 'camera_screen.dart';
import 'review_screen.dart';

class CorrectionScreen extends StatefulWidget {
  const CorrectionScreen({super.key});
  @override
  State<CorrectionScreen> createState() => _CorrectionScreenState();
}

class _CorrectionScreenState extends State<CorrectionScreen> {
  String? examId; // null = auto (QR)
  String? version; // null = auto (QR)
  bool busy = false;
  String status = '';

  void _alert(String msg) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Scan impossible'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<String> _ocr(Uint8List bytes, String name) async {
    try {
      final tmp = await getTemporaryDirectory();
      final f = File('${tmp.path}/$name');
      await f.writeAsBytes(bytes);
      final rec = TextRecognizer(script: TextRecognitionScript.latin);
      final r = await rec.processImage(InputImage.fromFilePath(f.path));
      await rec.close();
      return r.text.replaceAll('\n', ' ').trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _scan() async {
    final path = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScreen()),
    );
    if (path == null || !mounted) return;
    setState(() {
      busy = true;
      status = 'Lecture du QR code...';
    });
    try {
      // 1) QR code : examen + version
      SheetQrPayload? qrPayload;
      final scanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
      final codes = await scanner.processImage(InputImage.fromFilePath(path));
      await scanner.close();
      for (final b in codes) {
        final v = b.rawValue;
        if (v != null) qrPayload = SheetQrPayload.decode(v);
      }
      final eid = qrPayload?.examId ?? examId;
      if (eid == null) {
        _alert(
          'QR code absent, illisible ou invalide. Reprenez la photo ou choisissez manuellement l\'examen et la version.',
        );
        return;
      }
      final matches = Store.I.exams.where((e) => e.id == eid);
      if (matches.isEmpty) {
        _alert('Examen introuvable dans cette application (QR : $eid).');
        return;
      }
      final exam = matches.first;
      final payload = qrPayload;
      if (payload != null && examId != null && examId != payload.examId) {
        _alert('Le QR code identifie un autre examen que celui selectionne.');
        return;
      }
      if (payload != null &&
          (payload.versionId.isEmpty ||
              int.parse(payload.versionId) >= exam.versionsCount ||
              !exam.layouts.containsKey(payload.versionName))) {
        _alert('Le QR code contient une version incoherente pour cet examen.');
        return;
      }
      if (payload != null &&
          version != null &&
          version != payload.versionName) {
        _alert(
          'La version choisie ne correspond pas au QR code. Effacez la selection manuelle puis rescanez.',
        );
        return;
      }
      final ver = payload?.versionName ?? version;
      if (ver == null || !exam.layouts.containsKey(ver)) {
        _alert('Version non determinee. Choisissez la version dans la liste.');
        return;
      }
      if (payload != null && !payload.sheetId.startsWith('legacy-')) {
        final knownSheet = await Store.I.answerSheetExists(payload.sheetId);
        if (!mounted) return;
        if (!knownSheet) {
          _alert(
            'Cette fiche n’a pas été générée par cette installation ou son identifiant est inconnu.',
          );
          return;
        }
      }

      // 2) lecture des cases (isolate)
      setState(() => status = 'Analyse des reponses...');
      final bytes = await File(path).readAsBytes();
      final res = await compute(scanSheet, {
        'bytes': bytes,
        'nQ': exam.questions.length,
      });
      if (res['error'] != null) {
        _alert(res['error'] as String);
        return;
      }

      // 3) coordonnees de l'eleve (OCR, a confirmer)
      setState(() => status = 'Lecture du nom, de la classe et de la date...');
      final name = await _ocr(res['name'] as Uint8List, 'z_name.jpg');
      final cls = await _ocr(res['class'] as Uint8List, 'z_class.jpg');
      final date = await _ocr(res['date'] as Uint8List, 'z_date.jpg');

      if (!mounted) return;
      final fills = (res['fills'] as List)
          .map((r) => (r as List).map((e) => (e as num).toDouble()).toList())
          .toList();
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ReviewScreen(
            exam: exam,
            version: ver,
            fills: fills,
            image: res['image'] as Uint8List,
            name: name.toUpperCase(),
            className: cls,
            date: date,
            sheetId: payload?.sheetId ?? '',
          ),
        ),
      );
      if (saved == true && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Resultat enregistre.')));
      }
    } catch (e) {
      if (mounted) _alert('$e');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Correction')),
      body: AnimatedBuilder(
        animation: Store.I,
        builder: (context, _) {
          final exams = Store.I.exams;
          if (examId != null && !exams.any((e) => e.id == examId)) {
            examId = null;
          }
          final sel = exams.where((e) => e.id == examId);
          final maxV = sel.isEmpty ? 8 : sel.first.versionsCount;
          if (version != null && version!.codeUnitAt(0) - 65 >= maxV) {
            version = null;
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Examen'),
              DropdownButton<String?>(
                isExpanded: true,
                value: examId,
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Auto (lu depuis le QR code)'),
                  ),
                  for (final e in exams)
                    DropdownMenuItem<String?>(
                      value: e.id,
                      child: Text(e.title),
                    ),
                ],
                onChanged: (v) => setState(() => examId = v),
              ),
              const SizedBox(height: 12),
              const Text('Version'),
              DropdownButton<String?>(
                isExpanded: true,
                value: version,
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Auto (lue depuis le QR code)'),
                  ),
                  for (var i = 0; i < maxV; i++)
                    DropdownMenuItem<String?>(
                      value: versionLetter(i),
                      child: Text('Version ${versionLetter(i)}'),
                    ),
                ],
                onChanged: (v) => setState(() => version = v),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: busy || exams.isEmpty ? null : _scan,
                icon: const Icon(Icons.document_scanner),
                label: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Scanner une copie'),
                ),
              ),
              if (exams.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Preparez d\'abord un examen dans l\'onglet Examens.',
                  ),
                ),
              if (busy) ...[
                const SizedBox(height: 24),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Text(status),
              ],
              const SizedBox(height: 24),
              const Text(
                'Apres le scan, vous verifiez le nom, la classe, la date et toutes les reponses '
                'que l\'application ne lit pas clairement (en orange) avant l\'enregistrement.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          );
        },
      ),
    );
  }
}
