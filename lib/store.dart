import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'database/app_database.dart';
import 'models.dart';

class Store extends ChangeNotifier {
  Store._();
  static final Store I = Store._();

  final List<Exam> exams = [];
  final List<ExamResult> results = [];
  late Directory dir;
  late File _file;
  late AppDatabase _database;

  Future<void> init() async {
    final base = await getApplicationDocumentsDirectory();
    dir = Directory('${base.path}/exam_manager');
    await Directory('${dir.path}/scans').create(recursive: true);
    _file = File('${dir.path}/data.json');
    _database = await AppDatabase.open();

    // One-time, non-destructive migration from versions that stored a JSON file.
    if (await _database.isEmpty && await _file.exists()) {
      try {
        final j =
            jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
        final oldExams = (j['exams'] as List)
            .map((e) => Exam.fromJson(e as Map<String, dynamic>))
            .toList();
        final oldResults = (j['results'] as List)
            .map((e) => ExamResult.fromJson(e as Map<String, dynamic>))
            .toList();
        await _database.saveAll(oldExams, oldResults);
      } catch (e) {
        debugPrint('Migration des anciennes données impossible : $e');
      }
    }
    exams
      ..clear()
      ..addAll(await _database.loadExams());
    results
      ..clear()
      ..addAll(await _database.loadResults());
  }

  Future<void> save() async {
    await _database.saveAll(exams, results);
    notifyListeners();
  }

  Future<void> registerAnswerSheets(List<Map<String, Object>> sheets) =>
      _database.registerAnswerSheets(sheets);

  Future<bool> answerSheetExists(String sheetId) =>
      _database.hasAnswerSheet(sheetId);

  String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  String newShortId() => Random().nextInt(1 << 30).toRadixString(36);
}
