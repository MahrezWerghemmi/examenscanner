import 'package:flutter/material.dart';
import '../models.dart';

Future<Question?> showQuestionDialog(BuildContext context, [Question? q]) =>
    showDialog<Question>(context: context, builder: (_) => _QuestionDialog(q));

class _QuestionDialog extends StatefulWidget {
  final Question? q;
  const _QuestionDialog(this.q);
  @override
  State<_QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<_QuestionDialog> {
  late final TextEditingController text;
  late final List<TextEditingController> opts;
  late Set<int> correct;
  String? err;

  @override
  void initState() {
    super.initState();
    text = TextEditingController(text: widget.q?.text ?? '');
    opts = List.generate(
        4, (i) => TextEditingController(text: widget.q?.options[i] ?? ''));
    correct = {...?widget.q?.correct};
  }

  @override
  void dispose() {
    text.dispose();
    for (final c in opts) {
      c.dispose();
    }
    super.dispose();
  }

  void _ok() {
    if (text.text.trim().isEmpty) {
      setState(() => err = 'Saisissez la question.');
      return;
    }
    if (opts.any((c) => c.text.trim().isEmpty)) {
      setState(() => err = 'Saisissez les 4 propositions.');
      return;
    }
    if (correct.isEmpty) {
      setState(() => err = 'Cochez au moins une bonne reponse.');
      return;
    }
    // Detach the active IME connection before the dialog's TextFields and
    // their controllers are disposed. Android can otherwise deliver one last
    // composing/cursor update while the reverse route animation is running.
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pop(
        context,
        Question(
          text: text.text.trim(),
          options: opts.map((c) => c.text.trim()).toList(),
          correct: {...correct},
        ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.q == null ? 'Nouvelle question' : 'Modifier la question'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: text,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Question'),
              ),
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Cochez la ou les bonnes reponses :',
                    style: TextStyle(fontSize: 12)),
              ),
              for (var i = 0; i < 4; i++)
                Row(children: [
                  Checkbox(
                    value: correct.contains(i),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        correct.add(i);
                      } else {
                        correct.remove(i);
                      }
                    }),
                  ),
                  Expanded(
                    child: TextField(
                      controller: opts[i],
                      decoration: InputDecoration(labelText: 'Proposition ${kLetters[i]}'),
                    ),
                  ),
                ]),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(color: Colors.red)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.pop(context);
          },
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _ok, child: const Text('OK')),
      ],
    );
  }
}
