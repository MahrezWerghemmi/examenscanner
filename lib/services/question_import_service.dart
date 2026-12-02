import 'dart:convert';

import '../models.dart';

class QuestionImportError {
  final int line;
  final String message;
  const QuestionImportError(this.line, this.message);
}

class QuestionImportResult {
  final List<Question> questions;
  final List<int> questionLines;
  final List<QuestionImportError> errors;
  const QuestionImportResult(this.questions, this.questionLines, this.errors);
  bool get isValid => questions.isNotEmpty && errors.isEmpty;
}

/// Validates imported questions and reports the source line for each object.
class QuestionImportService {
  const QuestionImportService._();

  static const example = '''[
  {
    "question": "Combien font 2 + 2 ?",
    "options": ["3", "4", "5", "6"],
    "correct": ["B"]
  }
]''';

  static QuestionImportResult parse(String source) {
    final normalized = source.replaceFirst('\uFEFF', '');
    dynamic data;
    try {
      data = jsonDecode(normalized);
    } on FormatException catch (e) {
      final offset = e.offset;
      final line = offset == null
          ? 1
          : '\n'
                    .allMatches(
                      normalized.substring(
                        0,
                        offset.clamp(0, normalized.length).toInt(),
                      ),
                    )
                    .length +
                1;
      return QuestionImportResult([], [], [
        QuestionImportError(line, 'JSON invalide : ${e.message}'),
      ]);
    }

    final list = data is List
        ? data
        : data is Map
        ? (data['questions'] ?? data['items'])
        : null;
    if (list is! List) {
      return const QuestionImportResult([], [], [
        QuestionImportError(
          1,
          'Le fichier doit contenir une liste « questions ».',
        ),
      ]);
    }

    final questions = <Question>[];
    final questionLines = <int>[];
    final errors = <QuestionImportError>[];
    final seen = <String>{};
    final lines = _questionObjectLines(normalized, list.length);
    for (var index = 0; index < list.length; index++) {
      final line = index < lines.length ? lines[index] : index + 1;
      try {
        final question = Question.fromImport(list[index]);
        final signature = question.text.trim().toLowerCase();
        if (!seen.add(signature)) {
          errors.add(
            QuestionImportError(
              line,
              'Question en double : « ${question.text} ».',
            ),
          );
          continue;
        }
        questions.add(question);
        questionLines.add(line);
      } on FormatException catch (e) {
        errors.add(QuestionImportError(line, e.message));
      } catch (e) {
        errors.add(
          QuestionImportError(line, 'Format de question incorrect : $e'),
        );
      }
    }
    if (list.isEmpty) {
      errors.add(
        const QuestionImportError(1, 'Aucune question dans le fichier.'),
      );
    }
    return QuestionImportResult(questions, questionLines, errors);
  }

  static List<int> _questionObjectLines(String source, int expected) {
    final key = RegExp(r'''"(?:questions|items)"\s*:\s*\[''')
        .firstMatch(source);
    final start = key == null
        ? source.indexOf('[')
        : source.indexOf('[', key.start);
    if (start < 0) return const [];

    final lines = <int>[];
    var line = '\n'.allMatches(source.substring(0, start)).length + 1;
    var depth = 0;
    var inString = false;
    var escaped = false;
    var expectingItem = true;
    for (var i = start + 1; i < source.length; i++) {
      final char = source[i];
      if (char == '\n') line++;
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (char == r'\') {
          escaped = true;
        } else if (char == '"') {
          inString = false;
        }
        continue;
      }
      if (char == '"') {
        inString = true;
      } else if (depth == 0 && char == ']') {
        break;
      } else if (depth == 0 && char == ',') {
        expectingItem = true;
      } else if (depth == 0 && expectingItem && char.trim().isNotEmpty) {
        lines.add(line);
        expectingItem = false;
        if (char == '{') depth++;
      } else if (depth > 0 && char == '{') {
        depth++;
      } else if (depth > 0 && char == '}') {
        depth--;
      }
    }
    return lines.take(expected).toList();
  }
}
