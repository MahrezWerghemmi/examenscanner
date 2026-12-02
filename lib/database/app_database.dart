import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models.dart';

/// Local SQLite database. Entity tables keep searchable fields and normalized
/// answer/version mappings; JSON payloads preserve backward-compatible models.
class AppDatabase {
  final Database db;
  AppDatabase._(this.db);

  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath =
        path ?? '${await dbFactory.getDatabasesPath()}/exam_manager.db';
    final db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          await db.execute('''
          CREATE TABLE exams (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            subject TEXT NOT NULL,
            class_name TEXT NOT NULL,
            exam_date TEXT NOT NULL,
            data_json TEXT NOT NULL
          )
        ''');
          await db.execute('''
          CREATE TABLE questions (
            exam_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            data_json TEXT NOT NULL,
            PRIMARY KEY (exam_id, position),
            FOREIGN KEY (exam_id) REFERENCES exams(id) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE propositions (
            exam_id TEXT NOT NULL,
            question_position INTEGER NOT NULL,
            option_position INTEGER NOT NULL,
            text TEXT NOT NULL,
            PRIMARY KEY (exam_id, question_position, option_position),
            FOREIGN KEY (exam_id, question_position)
              REFERENCES questions(exam_id, position) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE answer_keys (
            exam_id TEXT NOT NULL,
            question_position INTEGER NOT NULL,
            option_position INTEGER NOT NULL,
            PRIMARY KEY (exam_id, question_position, option_position),
            FOREIGN KEY (exam_id, question_position)
              REFERENCES questions(exam_id, position) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE exam_versions (
            exam_id TEXT NOT NULL,
            version_name TEXT NOT NULL,
            version_id INTEGER NOT NULL,
            layout_json TEXT NOT NULL,
            PRIMARY KEY (exam_id, version_name),
            FOREIGN KEY (exam_id) REFERENCES exams(id) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE version_questions (
            exam_id TEXT NOT NULL,
            version_name TEXT NOT NULL,
            position INTEGER NOT NULL,
            question_position INTEGER NOT NULL,
            PRIMARY KEY (exam_id, version_name, position),
            FOREIGN KEY (exam_id, version_name)
              REFERENCES exam_versions(exam_id, version_name) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE version_options (
            exam_id TEXT NOT NULL,
            version_name TEXT NOT NULL,
            question_position INTEGER NOT NULL,
            display_position INTEGER NOT NULL,
            original_position INTEGER NOT NULL,
            PRIMARY KEY (exam_id, version_name, question_position, display_position),
            FOREIGN KEY (exam_id, version_name, question_position)
              REFERENCES version_questions(exam_id, version_name, position) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE answer_sheets (
            sheet_id TEXT PRIMARY KEY,
            exam_id TEXT NOT NULL,
            version_name TEXT NOT NULL,
            template_version INTEGER NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
          await db.execute('''
          CREATE TABLE students (
            student_id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            class_name TEXT NOT NULL
          )
        ''');
          await db.execute('''
          CREATE TABLE scanned_copies (
            id TEXT PRIMARY KEY,
            exam_id TEXT NOT NULL,
            answer_sheet_id TEXT,
            version_name TEXT NOT NULL,
            student_id TEXT NOT NULL,
            student_date TEXT NOT NULL,
            image_path TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            data_json TEXT NOT NULL,
            FOREIGN KEY (student_id) REFERENCES students(student_id)
          )
        ''');
          await db.execute('''
          CREATE TABLE student_answers (
            copy_id TEXT NOT NULL,
            question_position INTEGER NOT NULL,
            selected TEXT NOT NULL,
            correct TEXT NOT NULL,
            points REAL NOT NULL,
            PRIMARY KEY (copy_id, question_position),
            FOREIGN KEY (copy_id) REFERENCES scanned_copies(id) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE correction_results (
            copy_id TEXT PRIMARY KEY,
            points REAL NOT NULL,
            total REAL NOT NULL,
            note20 REAL NOT NULL,
            correct_count INTEGER NOT NULL,
            incorrect_count INTEGER NOT NULL,
            blank_count INTEGER NOT NULL,
            FOREIGN KEY (copy_id) REFERENCES scanned_copies(id) ON DELETE CASCADE
          )
        ''');
          await db.execute('''
          CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)
        ''');
          await db.execute(
            'CREATE INDEX idx_copies_exam ON scanned_copies(exam_id)',
          );
          await db.execute(
            'CREATE INDEX idx_students_name ON students(name COLLATE NOCASE)',
          );
        },
      ),
    );
    return AppDatabase._(db);
  }

  Future<bool> get isEmpty async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM exams')) ==
      0;

  Future<List<Exam>> loadExams() async {
    final rows = await db.query('exams', orderBy: 'rowid DESC');
    return rows
        .map(
          (row) => Exam.fromJson(
            jsonDecode(row['data_json']! as String) as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  Future<List<ExamResult>> loadResults() async {
    final rows = await db.query('scanned_copies', orderBy: 'created_at DESC');
    return rows
        .map(
          (row) => ExamResult.fromJson(
            jsonDecode(row['data_json']! as String) as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  Future<void> saveAll(List<Exam> exams, List<ExamResult> results) async {
    await db.transaction((txn) async {
      await txn.delete('scanned_copies');
      await txn.delete('exam_versions');
      await txn.delete('exams');
      for (final exam in exams) {
        exam.ensureLayouts();
        await txn.insert('exams', {
          'id': exam.id,
          'title': exam.title,
          'subject': exam.subject,
          'class_name': exam.className,
          'exam_date': exam.examDate,
          'data_json': jsonEncode(exam.toJson()),
        });
        for (var qIndex = 0; qIndex < exam.questions.length; qIndex++) {
          final q = exam.questions[qIndex];
          await txn.insert('questions', {
            'exam_id': exam.id,
            'position': qIndex,
            'data_json': jsonEncode(q.toJson()),
          });
          for (var option = 0; option < q.options.length; option++) {
            await txn.insert('propositions', {
              'exam_id': exam.id,
              'question_position': qIndex,
              'option_position': option,
              'text': q.options[option],
            });
          }
          for (final correct in q.correct) {
            await txn.insert('answer_keys', {
              'exam_id': exam.id,
              'question_position': qIndex,
              'option_position': correct,
            });
          }
        }
        for (final entry in exam.layouts.entries) {
          final layout = entry.value;
          await txn.insert('exam_versions', {
            'exam_id': exam.id,
            'version_name': entry.key,
            'version_id': entry.key.codeUnitAt(0) - 65,
            'layout_json': jsonEncode(layout.toJson()),
          });
          for (var pos = 0; pos < layout.qOrder.length; pos++) {
            await txn.insert('version_questions', {
              'exam_id': exam.id,
              'version_name': entry.key,
              'position': pos,
              'question_position': layout.qOrder[pos],
            });
            for (
              var displayed = 0;
              displayed < layout.optOrder[pos].length;
              displayed++
            ) {
              await txn.insert('version_options', {
                'exam_id': exam.id,
                'version_name': entry.key,
                'question_position': pos,
                'display_position': displayed,
                'original_position': layout.optOrder[pos][displayed],
              });
            }
          }
        }
      }

      for (final result in results) {
        final studentId =
            '${result.studentName.trim().toLowerCase()}|${result.className.trim().toLowerCase()}';
        await txn.insert('students', {
          'student_id': studentId,
          'name': result.studentName,
          'class_name': result.className,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await txn.insert('scanned_copies', {
          'id': result.id,
          'exam_id': result.examId,
          'answer_sheet_id': result.sheetId.isEmpty ? null : result.sheetId,
          'version_name': result.version,
          'student_id': studentId,
          'student_date': result.date,
          'image_path': result.imagePath,
          'created_at': result.createdAt,
          'data_json': jsonEncode(result.toJson()),
        });
        for (var q = 0; q < result.answers.length; q++) {
          await txn.insert('student_answers', {
            'copy_id': result.id,
            'question_position': q,
            'selected': result.answers[q],
            'correct': result.correctAnswers[q],
            'points': result.perQuestion[q],
          });
        }
        final correct = result.perQuestion.where((score) => score >= 1).length;
        final blank = result.answers.where((answer) => answer.isEmpty).length;
        await txn.insert('correction_results', {
          'copy_id': result.id,
          'points': result.points,
          'total': result.total,
          'note20': result.note20,
          'correct_count': correct,
          'incorrect_count': result.total - correct - blank,
          'blank_count': blank,
        });
      }
    });
  }

  Future<void> registerAnswerSheets(List<Map<String, Object>> sheets) async {
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final sheet in sheets) {
        batch.insert(
          'answer_sheets',
          sheet,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<bool> hasAnswerSheet(String sheetId) async =>
      Sqflite.firstIntValue(
        await db.query(
          'answer_sheets',
          columns: ['COUNT(*)'],
          where: 'sheet_id = ?',
          whereArgs: [sheetId],
        ),
      ) ==
      1;

  Future<void> close() => db.close();
}
