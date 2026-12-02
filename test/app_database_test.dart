import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:examenscanner/database/app_database.dart';
import 'package:examenscanner/models.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('saves and reloads exams, version mappings, answers, and results', () async {
    final path =
        '${Directory.systemTemp.path}/exam_db_${DateTime.now().microsecondsSinceEpoch}.db';
    final database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    final exam = Exam(
      id: 'exam-1',
      title: 'Maths',
      className: '6e A',
      examDate: '01/12/2026',
      versionsCount: 2,
      questions: [
        Question(text: '2+2 ?', options: ['3', '4', '5', '6'], correct: {1}),
      ],
    )..ensureLayouts();
    final result = ExamResult(
      id: 'copy-1',
      examId: exam.id,
      examTitle: exam.title,
      version: 'A',
      studentName: 'Ada Lovelace',
      className: '6e A',
      date: '01/12/2026',
      imagePath: '/local/scan.jpg',
      answers: ['B'],
      correctAnswers: ['B'],
      perQuestion: [1],
      points: 1,
      total: 1,
      createdAt: 1,
    );

    await database.saveAll([exam], [result]);
    await database.registerAnswerSheets([
      {
        'sheet_id': '0123456789ABCDEF',
        'exam_id': exam.id,
        'version_name': 'A',
        'template_version': 1,
        'created_at': 1,
      },
    ]);

    final loadedExam = (await database.loadExams()).single;
    final loadedResult = (await database.loadResults()).single;
    expect(loadedExam.examDate, exam.examDate);
    expect(loadedExam.layouts['B']!.toJson(), exam.layouts['B']!.toJson());
    expect(loadedResult.answers, ['B']);
    expect(await database.hasAnswerSheet('0123456789ABCDEF'), isTrue);
    expect(await database.hasAnswerSheet('unknown'), isFalse);
    expect(await database.db.query('version_options'), isNotEmpty);
    expect(await database.db.query('correction_results'), hasLength(1));

    await database.close();
    await File(path).delete();
  });
}
