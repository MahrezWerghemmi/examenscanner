import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../pdf_service.dart';
import '../sheet_layout.dart';
import '../store.dart';
import '../services/question_import_service.dart';
import 'question_dialog.dart';

class ExamEditScreen extends StatefulWidget {
  final Exam? exam;
  const ExamEditScreen({super.key, this.exam});
  @override
  State<ExamEditScreen> createState() => _ExamEditScreenState();
}

class _ExamEditScreenState extends State<ExamEditScreen> {
  late Exam exam;
  late final TextEditingController titleC;
  late final TextEditingController subjectC;
  late final TextEditingController classC;
  late final TextEditingController dateC;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    exam = widget.exam == null
        ? Exam(id: Store.I.newShortId())
        : Exam.fromJson(
            jsonDecode(jsonEncode(widget.exam!.toJson()))
                as Map<String, dynamic>,
          );
    titleC = TextEditingController(text: exam.title);
    subjectC = TextEditingController(text: exam.subject);
    classC = TextEditingController(text: exam.className);
    dateC = TextEditingController(text: exam.examDate);
  }

  @override
  void dispose() {
    titleC.dispose();
    subjectC.dispose();
    classC.dispose();
    dateC.dispose();
    super.dispose();
  }

  void _snack(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<bool> _save() async {
    exam.title = titleC.text.trim();
    exam.subject = subjectC.text.trim();
    exam.className = classC.text.trim();
    exam.examDate = dateC.text.trim();
    if (exam.title.isEmpty) {
      _snack('Saisissez le titre / nom du devoir.');
      return false;
    }
    if (exam.questions.isEmpty) {
      _snack('Ajoutez au moins une question.');
      return false;
    }
    exam.ensureLayouts();
    final i = Store.I.exams.indexWhere((e) => e.id == exam.id);
    if (i >= 0) {
      Store.I.exams[i] = exam;
    } else {
      Store.I.exams.add(exam);
    }
    await Store.I.save();
    if (mounted) _snack('Examen enregistre.');
    return true;
  }

  Future<void> _addManual() async {
    if (exam.questions.length >= SheetLayout.maxQuestions) {
      _snack(
        'Maximum ${SheetLayout.maxQuestions} questions (fiche de 20 lignes).',
      );
      return;
    }
    // Do not leave an editor field connected to Android's IME underneath
    // the question-entry dialog.
    FocusManager.instance.primaryFocus?.unfocus();
    final q = await showQuestionDialog(context);
    // The dialog can finish while this editor is being removed (for example
    // if Android recreates the activity or the user navigates away). Never
    // rebuild a disposed editor after the route result arrives.
    if (!mounted || q == null) return;
    setState(() => exam.questions.add(q));
  }

  Future<void> _import() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (f == null) return;
      if (!mounted) return;
      final bytes = await f.readAsBytes();
      if (!mounted) return;
      final text = utf8.decode(bytes);
      final result = QuestionImportService.parse(text);
      final seen = exam.questions
          .map((q) => q.text.trim().toLowerCase())
          .toSet();
      final errors = [...result.errors];
      final valid = <Question>[];
      for (var i = 0; i < result.questions.length; i++) {
        final question = result.questions[i];
        if (!seen.add(question.text.trim().toLowerCase())) {
          errors.add(
            QuestionImportError(
              result.questionLines[i],
              'Question déjà présente dans cet examen : « ${question.text} ».',
            ),
          );
        } else {
          valid.add(question);
        }
      }
      final remaining = SheetLayout.maxQuestions - exam.questions.length;
      final preview = valid.take(remaining).toList();
      final overflow = valid.length > remaining;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Aperçu de l’import JSON'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text('${preview.length} question(s) prêtes à importer.'),
                if (overflow)
                  const Text(
                    'Certaines questions dépassent la limite de 20 et seront ignorées.',
                  ),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Erreurs détectées (${errors.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final error in errors)
                    Text(
                      'Ligne ${error.line} : ${error.message}',
                      style: const TextStyle(color: Colors.red),
                    ),
                ],
                const Divider(),
                for (var i = 0; i < preview.length; i++)
                  ListTile(
                    dense: true,
                    title: Text('${i + 1}. ${preview[i].text}'),
                    subtitle: Text(
                      'Réponse(s) : ${lettersOf(preview[i].correct)}',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: preview.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Importer les questions valides'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
      setState(() => exam.questions.addAll(preview));
      _snack('${preview.length} question(s) importée(s).');
    } catch (e) {
      _snack('Import impossible : $e');
    }
  }

  Future<void> _pdf(bool sheets) async {
    if (!await _save()) return;
    if (!mounted) return;
    setState(() => busy = true);
    try {
      if (sheets) {
        await PdfService.shareSheets(context, exam);
      } else {
        await PdfService.shareExam(context, exam);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _showJsonExample() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Format du fichier JSON'),
        content: const SelectableText(QuestionImportService.example),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.exam == null ? 'Nouvel examen' : 'Modifier l\'examen',
        ),
        actions: [IconButton(icon: const Icon(Icons.save), onPressed: _save)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(),
          TextField(
            controller: titleC,
            decoration: const InputDecoration(
              labelText: 'Titre / nom du devoir',
            ),
          ),
          TextField(
            controller: subjectC,
            decoration: const InputDecoration(labelText: 'Matiere (optionnel)'),
          ),
          TextField(
            controller: classC,
            decoration: const InputDecoration(
              labelText: 'Classe / Groupe (optionnel)',
            ),
          ),
          TextField(
            controller: dateC,
            decoration: const InputDecoration(
              labelText: 'Date du devoir (optionnel)',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Text('Nombre de versions')),
              DropdownButton<int>(
                value: exam.versionsCount,
                items: [
                  for (var i = 1; i <= 8; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        i == 1 ? '1 (A)' : '$i (A-${versionLetter(i - 1)})',
                      ),
                    ),
                  if (exam.versionsCount > 8)
                    DropdownMenuItem(
                      value: exam.versionsCount,
                      child: Text(
                        '${exam.versionsCount} versions (examen existant)',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => exam.versionsCount = v ?? 1),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Melanger l\'ordre des questions'),
            value: exam.shuffleQuestions,
            onChanged: (v) => setState(() => exam.shuffleQuestions = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Melanger l\'ordre des propositions'),
            value: exam.shuffleOptions,
            onChanged: (v) => setState(() => exam.shuffleOptions = v),
          ),
          const Text('Type de correction'),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'strict', label: Text('Strict')),
              ButtonSegment(
                value: 'proportional',
                label: Text('Proportionnel'),
              ),
              ButtonSegment(
                value: 'all_or_nothing',
                label: Text('Tout ou rien'),
              ),
            ],
            selected: {exam.correction},
            onSelectionChanged: (s) =>
                setState(() => exam.correction = s.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              kCorrectionHelp[exam.correction]!,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
          const Divider(height: 32),
          Text(
            'Questions (${exam.questions.length}/${SheetLayout.maxQuestions})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _addManual,
                icon: const Icon(Icons.edit),
                label: const Text('Saisie manuelle'),
              ),
              OutlinedButton.icon(
                onPressed: _import,
                icon: const Icon(Icons.upload_file),
                label: const Text('Importer .json'),
              ),
              TextButton.icon(
                onPressed: _showJsonExample,
                icon: const Icon(Icons.help_outline),
                label: const Text('Exemple JSON'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < exam.questions.length; i++)
            Card(
              child: ListTile(
                title: Text(
                  '${i + 1}. ${exam.questions[i].text}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  'Bonne(s) reponse(s) : ${lettersOf(exam.questions[i].correct)}',
                ),
                onTap: () async {
                  final q = await showQuestionDialog(
                    context,
                    exam.questions[i],
                  );
                  if (q != null) setState(() => exam.questions[i] = q);
                },
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Monter la question',
                      icon: const Icon(Icons.arrow_upward, size: 18),
                      onPressed: i == 0
                          ? null
                          : () => setState(() {
                              final q = exam.questions.removeAt(i);
                              exam.questions.insert(i - 1, q);
                              exam.layoutSig = '';
                            }),
                    ),
                    IconButton(
                      tooltip: 'Descendre la question',
                      icon: const Icon(Icons.arrow_downward, size: 18),
                      onPressed: i == exam.questions.length - 1
                          ? null
                          : () => setState(() {
                              final q = exam.questions.removeAt(i);
                              exam.questions.insert(i + 1, q);
                              exam.layoutSig = '';
                            }),
                    ),
                    IconButton(
                      tooltip: 'Supprimer la question',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => setState(() {
                        exam.questions.removeAt(i);
                        exam.layoutSig = '';
                      }),
                    ),
                  ],
                ),
              ),
            ),
          const Divider(height: 32),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Enregistrer'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _pdf(false),
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('PDF des versions de l\'examen'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _pdf(true),
            icon: const Icon(Icons.grid_view),
            label: const Text('PDF des fiches de reponses (6 / page A4)'),
          ),
          const SizedBox(height: 8),
          const Text(
            'Attention : ne modifiez pas les questions d\'un examen deja imprime, '
            'les versions seraient regenerees et la correction ne correspondrait plus.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
