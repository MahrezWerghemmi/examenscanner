import 'dart:convert';

import 'package:flutter/material.dart';

import '../models.dart';
import '../pdf_service.dart';
import '../store.dart';
import 'exam_edit_screen.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Examens')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Preparer un examen'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ExamEditScreen()),
        ),
      ),
      body: AnimatedBuilder(
        animation: Store.I,
        builder: (context, _) {
          final query = _search.text.trim().toLowerCase();
          final exams = Store.I.exams.where((exam) {
            return query.isEmpty ||
                exam.title.toLowerCase().contains(query) ||
                exam.subject.toLowerCase().contains(query) ||
                exam.className.toLowerCase().contains(query);
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Rechercher un examen',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Expanded(
                child: exams.isEmpty
                    ? Center(
                        child: Text(
                          query.isEmpty
                              ? 'Aucun examen. Appuyez sur + pour en préparer un.'
                              : 'Aucun examen ne correspond à cette recherche.',
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: exams.length,
                        itemBuilder: (context, i) {
                          final e = exams[i];
                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: ListTile(
                              title: Text(
                                e.title.isEmpty ? '(sans titre)' : e.title,
                              ),
                              subtitle: Text(
                                '${e.questions.length} questions - ${e.versionsCount} version(s) - ${kCorrectionLabels[e.correction]}'
                                '${e.subject.isNotEmpty ? '\n${e.subject}' : ''}'
                                '${e.className.isNotEmpty ? ' • ${e.className}' : ''}'
                                '${e.examDate.isNotEmpty ? ' • ${e.examDate}' : ''}',
                              ),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ExamEditScreen(exam: e),
                                ),
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (v == 'edit') {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ExamEditScreen(exam: e),
                                      ),
                                    );
                                  } else if (v == 'pdf') {
                                    await PdfService.shareExam(context, e);
                                  } else if (v == 'sheets') {
                                    await PdfService.shareSheets(context, e);
                                  } else if (v == 'duplicate') {
                                    final copy = Exam.fromJson(
                                      jsonDecode(jsonEncode(e.toJson()))
                                          as Map<String, dynamic>,
                                    );
                                    copy.id = Store.I.newShortId();
                                    copy.title = '${e.title} (copie)';
                                    Store.I.exams.add(copy);
                                    await Store.I.save();
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text('Examen dupliqué.'),
                                            ),
                                          );
                                    }
                                  } else if (v == 'del') {
                                    final ok = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text(
                                          'Supprimer cet examen ?',
                                        ),
                                        content: const Text(
                                          'Les resultats deja enregistres sont conserves.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('Annuler'),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('Supprimer'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (ok == true) {
                                      Store.I.exams.removeWhere(
                                        (x) => x.id == e.id,
                                      );
                                      await Store.I.save();
                                    }
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Modifier'),
                                  ),
                                  PopupMenuItem(
                                    value: 'pdf',
                                    child: Text('PDF des versions (examen)'),
                                  ),
                                  PopupMenuItem(
                                    value: 'sheets',
                                    child: Text('PDF des fiches de reponses'),
                                  ),
                                  PopupMenuItem(
                                    value: 'duplicate',
                                    child: Text('Dupliquer'),
                                  ),
                                  PopupMenuItem(
                                    value: 'del',
                                    child: Text('Supprimer'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
