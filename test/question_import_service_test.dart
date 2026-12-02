import 'package:flutter_test/flutter_test.dart';
import 'package:examenscanner/services/question_import_service.dart';

void main() {
  test('imports the documented JSON schema', () {
    final result = QuestionImportService.parse(QuestionImportService.example);
    expect(result.isValid, isTrue);
    expect(result.questions.single.correct, {1});
  });

  test('returns row errors for malformed and duplicate questions', () {
    const json = '''[
      {"question":"Question","options":["A","B","C","D"],"correct":["A"]},
      {"question":" question ","options":["A","B","C","D"],"correct":["B"]},
      {"question":"Sans réponse correcte","options":["A","B","C","D"],"correct":[]}
    ]''';
    final result = QuestionImportService.parse(json);
    expect(result.questions, hasLength(1));
    expect(result.errors.map((e) => e.line), [3, 4]);
  });
}
