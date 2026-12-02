import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';

class ReviewScreen extends StatefulWidget {
  final Exam exam;
  final String version;
  final List<List<double>> fills;
  final Uint8List image;
  final String name, className, date;
  final String sheetId;
  const ReviewScreen({
    super.key,
    required this.exam,
    required this.version,
    required this.fills,
    required this.image,
    this.name = '',
    this.className = '',
    this.date = '',
    this.sheetId = '',
  });
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late String version;
  final List<Set<int>> chosen = [];
  final Set<int> pending = {}; // lignes a verifier
  late final TextEditingController nameC, classC, dateC;

  @override
  void initState() {
    super.initState();
    version = widget.version;
    for (var q = 0; q < widget.exam.questions.length; q++) {
      final s = <int>{};
      var unclear = false;
      for (var o = 0; o < 4; o++) {
        final f = widget.fills[q][o];
        if (f >= kFilledMin) {
          s.add(o);
        } else if (f > kEmptyMax) {
          unclear = true;
        }
      }
      chosen.add(s);
      if (unclear) pending.add(q);
    }
    nameC = TextEditingController(text: widget.name);
    classC = TextEditingController(text: widget.className);
    final d = DateTime.now();
    dateC = TextEditingController(
      text: widget.date.isNotEmpty
          ? widget.date
          : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
    );
  }

  @override
  void dispose() {
    nameC.dispose();
    classC.dispose();
    dateC.dispose();
    super.dispose();
  }

  List<Set<int>> get correct => widget.exam.correctSets(version);

  double get points {
    final c = correct;
    var s = 0.0;
    for (var q = 0; q < chosen.length; q++) {
      s += widget.exam.scoreQuestion(c[q], chosen[q]);
    }
    return s;
  }

  Future<void> _save() async {
    if (nameC.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saisissez le nom de l\'eleve.')),
      );
      return;
    }
    final ex = widget.exam;
    final c = correct;
    final id = Store.I.newId();
    final path = '${Store.I.dir.path}/scans/$id.jpg';
    await File(path).writeAsBytes(widget.image);
    final per = [
      for (var q = 0; q < chosen.length; q++) ex.scoreQuestion(c[q], chosen[q]),
    ];
    final r = ExamResult(
      id: id,
      examId: ex.id,
      examTitle: ex.title,
      version: version,
      studentName: nameC.text.trim(),
      className: classC.text.trim(),
      date: dateC.text.trim(),
      imagePath: path,
      sheetId: widget.sheetId,
      answers: chosen.map(lettersOf).toList(),
      correctAnswers: c.map(lettersOf).toList(),
      perQuestion: per,
      points: per.fold(0.0, (a, b) => a + b),
      total: chosen.length,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    Store.I.results.insert(0, r);
    await Store.I.save();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.exam;
    final c = correct;
    final n = chosen.length;
    final note = n == 0 ? 0.0 : points / n * 20;
    return Scaffold(
      appBar: AppBar(title: Text(ex.title)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: pending.isEmpty ? _save : null,
            icon: const Icon(Icons.save),
            label: Text(
              pending.isEmpty
                  ? 'Enregistrer  (${note.toStringAsFixed(2)} / 20)'
                  : 'Verifiez ${pending.length} reponse(s) en orange',
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          GestureDetector(
            onTap: () => showDialog(
              context: context,
              builder: (_) => Dialog(
                child: InteractiveViewer(child: Image.memory(widget.image)),
              ),
            ),
            child: Image.memory(widget.image, height: 180, fit: BoxFit.contain),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: nameC,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Nom et prenom (a verifier)',
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: classC,
                  decoration: const InputDecoration(
                    labelText: 'Classe / Groupe',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: dateC,
                  decoration: const InputDecoration(labelText: 'Date'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Version : '),
              DropdownButton<String>(
                value: version,
                items: [
                  for (var i = 0; i < ex.versionsCount; i++)
                    DropdownMenuItem(
                      value: versionLetter(i),
                      child: Text(versionLetter(i)),
                    ),
                ],
                onChanged: (v) => setState(() => version = v ?? version),
              ),
              const Spacer(),
              Text(
                'Note : ${note.toStringAsFixed(2)} / 20',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const Divider(),
          for (var q = 0; q < n; q++)
            Container(
              color: pending.contains(q)
                  ? Colors.orange.withValues(alpha: 0.25)
                  : null,
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('${q + 1}')),
                  for (var o = 0; o < 4; o++)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: FilterChip(
                        label: Text(kLetters[o]),
                        selected: chosen[q].contains(o),
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) => setState(() {
                          if (v) {
                            chosen[q].add(o);
                          } else {
                            chosen[q].remove(o);
                          }
                          pending.remove(q);
                        }),
                      ),
                    ),
                  const Spacer(),
                  if (pending.contains(q))
                    TextButton(
                      onPressed: () => setState(() => pending.remove(q)),
                      child: const Text('Confirmer'),
                    )
                  else if (chosen[q].isEmpty)
                    const Text(
                      'aucune',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    )
                  else
                    Text(ex.scoreQuestion(c[q], chosen[q]).toStringAsFixed(2)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
