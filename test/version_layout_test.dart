import 'package:flutter_test/flutter_test.dart';
import 'package:examenscanner/models.dart';

void main() {
  test('version mappings survive serialization and retain correct answers', () {
    final exam = Exam(
      id: 'exam-1',
      versionsCount: 3,
      shuffleQuestions: true,
      shuffleOptions: true,
      questions: [
        Question(text: 'Q1', options: ['a', 'b', 'c', 'd'], correct: {0}),
        Question(text: 'Q2', options: ['e', 'f', 'g', 'h'], correct: {2}),
      ],
    )..ensureLayouts();

    final saved = Exam.fromJson(exam.toJson());
    final layoutsBefore = {
      for (final entry in exam.layouts.entries) entry.key: entry.value.toJson(),
    };
    saved.ensureLayouts();

    expect(
      saved.layouts.map((key, value) => MapEntry(key, value.toJson())),
      layoutsBefore,
    );
    for (var version = 0; version < saved.versionsCount; version++) {
      final letter = versionLetter(version);
      expect(saved.correctSets(letter), hasLength(saved.questions.length));
    }
  });
}
