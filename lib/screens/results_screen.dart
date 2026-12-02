import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../store.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  String? filter;
  String sort = 'recent';
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String _csvField(Object? value) =>
      '"${(value ?? '').toString().replaceAll('"', '""')}"';

  Future<void> _exportCsv(List<ExamResult> rows) async {
    try {
      final fields = [
        'Élève',
        'Classe',
        'Examen',
        'Version',
        'Note /20',
        'Correctes',
        'Incorrectes',
        'Vides',
        'Date',
      ];
      final lines = [fields.map(_csvField).join(';')];
      for (final r in rows) {
        final correct = r.perQuestion.where((p) => p >= 0.999).length;
        final blank = r.answers.where((a) => a.isEmpty).length;
        lines.add(
          [
            r.studentName,
            r.className,
            r.examTitle,
            r.version,
            r.note20.toStringAsFixed(2),
            correct,
            r.total - correct - blank,
            blank,
            r.date,
          ].map(_csvField).join(';'),
        );
      }
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}/exam_manager/exports');
      await dir.create(recursive: true);
      final path =
          '${dir.path}/resultats_${DateTime.now().millisecondsSinceEpoch}.csv';
      await File(path).writeAsString('\uFEFF${lines.join('\r\n')}');
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], title: 'Exporter les résultats'),
      );
    } catch (e) {
      if (mounted) _message('Export CSV impossible : $e');
    }
  }

  Future<void> _exportPdf(List<ExamResult> rows) async {
    try {
      final document = pw.Document();
      final title = filter == null
          ? 'Résultats des examens'
          : Store.I.exams.where((e) => e.id == filter).firstOrNull?.title ??
                'Résultats';
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (_) => [
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: [
                'Élève',
                'Classe',
                'Version',
                'Note /20',
                'Correctes',
                'Fausses',
              ],
              data: [
                for (final r in rows)
                  [
                    r.studentName,
                    r.className,
                    r.version,
                    r.note20.toStringAsFixed(2),
                    '${r.perQuestion.where((p) => p >= 0.999).length}',
                    '${r.perQuestion.where((p) => p < 0.999).length}',
                  ],
              ],
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
          ],
        ),
      );
      await Printing.sharePdf(
        bytes: await document.save(),
        filename: 'resultats_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
    } catch (e) {
      if (mounted) _message('Export PDF impossible : $e');
    }
  }

  void _message(String value) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Résultats')),
      body: AnimatedBuilder(
        animation: Store.I,
        builder: (context, _) {
          final exams = Store.I.exams;
          if (filter != null && !exams.any((e) => e.id == filter)) {
            filter = null;
          }
          final query = search.text.trim().toLowerCase();
          final rows = Store.I.results.where((r) {
            final matchesExam = filter == null || r.examId == filter;
            final matchesText =
                query.isEmpty ||
                r.studentName.toLowerCase().contains(query) ||
                r.className.toLowerCase().contains(query);
            return matchesExam && matchesText;
          }).toList();
          switch (sort) {
            case 'score_high':
              rows.sort((a, b) => b.note20.compareTo(a.note20));
              break;
            case 'score_low':
              rows.sort((a, b) => a.note20.compareTo(b.note20));
              break;
            case 'name':
              rows.sort(
                (a, b) => a.studentName.toLowerCase().compareTo(
                  b.studentName.toLowerCase(),
                ),
              );
              break;
            default:
              rows.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          }
          final scoped = filter == null
              ? const <ExamResult>[]
              : Store.I.results.where((r) => r.examId == filter).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
            children: [
              DropdownButton<String?>(
                isExpanded: true,
                value: filter,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Tous les examens'),
                  ),
                  for (final e in exams)
                    DropdownMenuItem(value: e.id, child: Text(e.title)),
                ],
                onChanged: (value) => setState(() => filter = value),
              ),
              TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Rechercher un élève ou une classe',
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Text('Trier : '),
                  DropdownButton<String>(
                    value: sort,
                    items: const [
                      DropdownMenuItem(
                        value: 'recent',
                        child: Text('Plus récents'),
                      ),
                      DropdownMenuItem(
                        value: 'score_high',
                        child: Text('Meilleures notes'),
                      ),
                      DropdownMenuItem(
                        value: 'score_low',
                        child: Text('Notes les plus basses'),
                      ),
                      DropdownMenuItem(value: 'name', child: Text('Nom')),
                    ],
                    onChanged: (value) =>
                        setState(() => sort = value ?? 'recent'),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Exporter CSV',
                    onPressed: rows.isEmpty ? null : () => _exportCsv(rows),
                    icon: const Icon(Icons.table_view),
                  ),
                  IconButton(
                    tooltip: 'Exporter PDF',
                    onPressed: rows.isEmpty ? null : () => _exportPdf(rows),
                    icon: const Icon(Icons.picture_as_pdf),
                  ),
                ],
              ),
              if (scoped.isNotEmpty) _ExamStatistics(results: scoped),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text('Aucun résultat pour ces filtres.'),
                  ),
                )
              else
                for (final r in rows)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(r.note20.toStringAsFixed(0)),
                      ),
                      title: Text(r.studentName),
                      subtitle: Text(
                        '${r.examTitle} • v.${r.version} • ${r.className} • ${r.date}',
                      ),
                      trailing: Text('${r.note20.toStringAsFixed(2)}/20'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ResultDetailScreen(result: r),
                        ),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _ExamStatistics extends StatelessWidget {
  final List<ExamResult> results;
  const _ExamStatistics({required this.results});

  @override
  Widget build(BuildContext context) {
    final scores = results.map((r) => r.note20).toList();
    final average = scores.reduce((a, b) => a + b) / scores.length;
    final minScore = scores.reduce((a, b) => a < b ? a : b);
    final maxScore = scores.reduce((a, b) => a > b ? a : b);
    final questionCount = results
        .map((r) => r.answers.length)
        .reduce((a, b) => a < b ? a : b);
    return Card(
      child: ExpansionTile(
        title: Text(
          '${results.length} copie(s) • moyenne ${average.toStringAsFixed(2)}/20',
        ),
        subtitle: Text(
          'Min ${minScore.toStringAsFixed(2)} • Max ${maxScore.toStringAsFixed(2)}',
        ),
        children: [
          for (var q = 0; q < questionCount; q++)
            Builder(
              builder: (context) {
                final rate =
                    results.where((r) => r.perQuestion[q] >= 0.999).length /
                    results.length *
                    100;
                return ListTile(
                  dense: true,
                  title: Text('Question ${q + 1}'),
                  trailing: Text('${rate.toStringAsFixed(0)} % de réussite'),
                );
              },
            ),
        ],
      ),
    );
  }
}

class ResultDetailScreen extends StatefulWidget {
  final ExamResult result;
  const ResultDetailScreen({super.key, required this.result});

  @override
  State<ResultDetailScreen> createState() => _ResultDetailScreenState();
}

class _ResultDetailScreenState extends State<ResultDetailScreen> {
  late final ExamResult result;
  late final TextEditingController name;
  late final TextEditingController className;
  late final List<Set<int>> selected;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    result = widget.result;
    name = TextEditingController(text: result.studentName);
    className = TextEditingController(text: result.className);
    selected = result.answers.map(_parseLetters).toList();
  }

  Set<int> _parseLetters(String value) => {
    for (final letter in value.split(''))
      if ('ABCD'.contains(letter)) 'ABCD'.indexOf(letter),
  };

  Set<int> _correct(int question) =>
      _parseLetters(result.correctAnswers[question]);

  double _questionScore(int question) {
    final exam = Store.I.exams.where((e) => e.id == result.examId).firstOrNull;
    if (exam != null) {
      return exam.scoreQuestion(_correct(question), selected[question]);
    }
    return selected[question].containsAll(_correct(question)) &&
            _correct(question).containsAll(selected[question])
        ? 1
        : 0;
  }

  double get points =>
      List.generate(selected.length, _questionScore).fold(0, (a, b) => a + b);

  Future<void> _save() async {
    setState(() => saving = true);
    result.studentName = name.text.trim();
    result.className = className.text.trim();
    result.answers = selected.map(lettersOf).toList();
    result.perQuestion = List.generate(selected.length, _questionScore);
    result.points = result.perQuestion.fold(0, (a, b) => a + b);
    try {
      await Store.I.save();
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Copie mise à jour et note recalculée.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Enregistrement impossible : $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    name.dispose();
    className.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = File(result.imagePath);
    return Scaffold(
      appBar: AppBar(
        title: Text(result.studentName),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Supprimer cette copie ?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Supprimer'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                Store.I.results.removeWhere((r) => r.id == result.id);
                if (await image.exists()) await image.delete();
                await Store.I.save();
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: saving ? null : _save,
        icon: const Icon(Icons.save),
        label: Text(saving ? 'Enregistrement…' : 'Enregistrer et recalculer'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
        children: [
          Text(
            '${result.examTitle} • Version ${result.version}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'Note : ${points.toStringAsFixed(2)} / ${result.total} • ${(result.total == 0 ? 0 : points / result.total * 20).toStringAsFixed(2)} / 20',
          ),
          const SizedBox(height: 8),
          FutureBuilder<bool>(
            future: image.exists(),
            builder: (context, snapshot) => snapshot.data == true
                ? GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog(
                        child: InteractiveViewer(child: Image.file(image)),
                      ),
                    ),
                    child: Image.file(image, height: 220, fit: BoxFit.contain),
                  )
                : const SizedBox.shrink(),
          ),
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nom et prénom'),
          ),
          TextField(
            controller: className,
            decoration: const InputDecoration(labelText: 'Classe / Groupe'),
          ),
          const Divider(),
          for (var q = 0; q < selected.length; q++)
            Row(
              children: [
                SizedBox(width: 34, child: Text('${q + 1}')),
                for (var option = 0; option < 4; option++)
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: FilterChip(
                      label: Text(kLetters[option]),
                      selected: selected[q].contains(option),
                      visualDensity: VisualDensity.compact,
                      onSelected: (value) => setState(() {
                        if (value) {
                          selected[q].add(option);
                        } else {
                          selected[q].remove(option);
                        }
                      }),
                    ),
                  ),
                const Spacer(),
                Text(
                  'Corrigé : ${result.correctAnswers[q]} • ${_questionScore(q).toStringAsFixed(2)} pt',
                ),
              ],
            ),
        ],
      ),
    );
  }
}
