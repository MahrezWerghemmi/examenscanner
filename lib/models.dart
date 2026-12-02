import 'dart:convert';
import 'dart:math';

import 'services/scoring_service.dart';

const kLetters = ['A', 'B', 'C', 'D'];
const kCorrectionLabels = {
  'strict': 'Strict',
  'proportional': 'Proportionnel',
  'all_or_nothing': 'Tout ou rien',
};
const kCorrectionHelp = {
  'strict': 'Une seule mauvaise case cochee = 0 point. Sinon : points proportionnels aux bonnes cases trouvees.',
  'proportional': '(bonnes cochees - mauvaises cochees) / nombre de bonnes reponses, minimum 0.',
  'all_or_nothing':
      '1 point seulement si exactement les bonnes cases sont cochees, sinon 0.',
};
// Seuils de lecture des cases (part de pixels sombres dans la case).
const double kFilledMin = 0.45;
const double kEmptyMax = 0.15;

String versionLetter(int i) => String.fromCharCode(65 + i);
String lettersOf(Set<int> s) =>
    (s.toList()..sort()).map((i) => kLetters[i]).join();

class Question {
  String text;
  List<String> options;
  Set<int> correct;
  Question({required this.text, required this.options, required this.correct});

  Map<String, dynamic> toJson() => {
    'text': text,
    'options': options,
    'correct': (correct.toList()..sort()),
  };

  factory Question.fromJson(Map<String, dynamic> j) => Question(
    text: j['text'] as String,
    options: List<String>.from(j['options'] as List),
    correct: Set<int>.from((j['correct'] as List).map((e) => e as int)),
  );

  /// Import tolerant depuis un fichier .json.
  static Question fromImport(dynamic raw) {
    if (raw is! Map) throw const FormatException('question invalide');
    String? text;
    for (final k in ['question', 'text', 'q', 'enonce']) {
      if (raw[k] is String) {
        text = raw[k] as String;
        break;
      }
    }
    dynamic opts;
    for (final k in ['options', 'propositions', 'choices', 'reponses']) {
      if (raw[k] != null) {
        opts = raw[k];
        break;
      }
    }
    List<String> options = [];
    if (opts is List) {
      options = opts.map((e) => e.toString()).toList();
    } else if (opts is Map) {
      final keys = opts.keys.map((e) => e.toString()).toList()..sort();
      options = keys.map((k) => opts[k].toString()).toList();
    }
    dynamic c;
    for (final k in [
      'correct',
      'answer',
      'answers',
      'bonne_reponse',
      'reponse',
    ]) {
      if (raw[k] != null) {
        c = raw[k];
        break;
      }
    }
    final Set<int> correct = {};
    void add(dynamic v) {
      if (v is int) {
        correct.add(v);
      } else if (v is String) {
        final idx = options.indexOf(v);
        if (idx >= 0) {
          correct.add(idx);
          return;
        }
        for (final ch in v.toUpperCase().split('')) {
          final i = 'ABCD'.indexOf(ch);
          if (i >= 0) correct.add(i);
        }
      } else if (v is List) {
        for (final e in v) {
          add(e);
        }
      }
    }

    add(c);
    if (text == null || text.trim().isEmpty) {
      throw const FormatException('texte de question manquant');
    }
    if (options.length != 4) {
      throw FormatException('"$text" : il faut exactement 4 propositions');
    }
    if (correct.isEmpty || correct.any((i) => i < 0 || i > 3)) {
      throw FormatException('"$text" : bonne reponse invalide');
    }
    return Question(text: text.trim(), options: options, correct: correct);
  }
}

class VersionLayout {
  List<int> qOrder; // qOrder[p] = index de la question affichee en position p
  List<List<int>>
  optOrder; // optOrder[p][i] = index d'origine de la proposition affichee en i
  VersionLayout(this.qOrder, this.optOrder);
  Map<String, dynamic> toJson() => {'q': qOrder, 'o': optOrder};
  factory VersionLayout.fromJson(Map<String, dynamic> j) => VersionLayout(
    List<int>.from(j['q'] as List),
    (j['o'] as List).map((e) => List<int>.from(e as List)).toList(),
  );
}

class Exam {
  String id;
  String title;
  String subject;
  String className;
  String examDate;
  int versionsCount;
  bool shuffleQuestions;
  bool shuffleOptions;
  String correction; // strict | proportional | all_or_nothing
  List<Question> questions;
  Map<String, VersionLayout> layouts;
  String layoutSig;

  Exam({
    required this.id,
    this.title = '',
    this.subject = '',
    this.className = '',
    this.examDate = '',
    this.versionsCount = 2,
    this.shuffleQuestions = true,
    this.shuffleOptions = true,
    this.correction = 'proportional',
    List<Question>? questions,
    Map<String, VersionLayout>? layouts,
    this.layoutSig = '',
  }) : questions = questions ?? [],
       layouts = layouts ?? {};

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subject': subject,
    'className': className,
    'examDate': examDate,
    'versions': versionsCount,
    'shuffleQ': shuffleQuestions,
    'shuffleO': shuffleOptions,
    'correction': correction,
    'questions': questions.map((q) => q.toJson()).toList(),
    'layouts': layouts.map((k, v) => MapEntry(k, v.toJson())),
    'sig': layoutSig,
  };

  factory Exam.fromJson(Map<String, dynamic> j) => Exam(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    subject: j['subject'] as String? ?? '',
    className: j['className'] as String? ?? '',
    examDate: j['examDate'] as String? ?? '',
    versionsCount: j['versions'] as int? ?? 1,
    shuffleQuestions: j['shuffleQ'] as bool? ?? false,
    shuffleOptions: j['shuffleO'] as bool? ?? false,
    correction: j['correction'] as String? ?? 'proportional',
    questions: (j['questions'] as List)
        .map((e) => Question.fromJson(e as Map<String, dynamic>))
        .toList(),
    layouts: (j['layouts'] as Map<String, dynamic>? ?? {}).map(
      (k, v) => MapEntry(k, VersionLayout.fromJson(v as Map<String, dynamic>)),
    ),
    layoutSig: j['sig'] as String? ?? '',
  );

  String computeSig() => jsonEncode([
    versionsCount,
    shuffleQuestions,
    shuffleOptions,
    questions.map((q) => q.toJson()).toList(),
  ]);

  /// (Re)genere l'ordre des versions seulement si la structure a change.
  void ensureLayouts() {
    final sig = computeSig();
    if (sig == layoutSig && layouts.length == versionsCount) return;
    final rnd = Random();
    layouts = {};
    for (var v = 0; v < versionsCount; v++) {
      final qo = List<int>.generate(questions.length, (i) => i);
      if (v > 0 && shuffleQuestions) qo.shuffle(rnd);
      final oo = qo.map((qi) {
        final o = [0, 1, 2, 3];
        if (v > 0 && shuffleOptions) o.shuffle(rnd);
        return o;
      }).toList();
      layouts[versionLetter(v)] = VersionLayout(qo, oo);
    }
    layoutSig = sig;
  }

  /// Bonnes reponses (positions affichees 0..3) pour chaque position de question.
  List<Set<int>> correctSets(String letter) {
    final l = layouts[letter]!;
    return List.generate(questions.length, (p) {
      final q = questions[l.qOrder[p]];
      final o = l.optOrder[p];
      return <int>{
        for (var i = 0; i < 4; i++)
          if (q.correct.contains(o[i])) i,
      };
    });
  }

  double scoreQuestion(Set<int> correct, Set<int> chosen) {
    return ScoringService.score(
      correct: correct,
      selected: chosen,
      mode: correction,
    );
  }
}

class ExamResult {
  String id,
      examId,
      examTitle,
      version,
      studentName,
      className,
      date,
      imagePath;
  String sheetId;
  List<String> answers; // ex: "AC" ("" = pas de reponse)
  List<String> correctAnswers;
  List<double> perQuestion;
  double points;
  int total;
  int createdAt;

  ExamResult({
    required this.id,
    required this.examId,
    required this.examTitle,
    required this.version,
    required this.studentName,
    required this.className,
    required this.date,
    required this.imagePath,
    this.sheetId = '',
    required this.answers,
    required this.correctAnswers,
    required this.perQuestion,
    required this.points,
    required this.total,
    required this.createdAt,
  });

  double get note20 => total == 0 ? 0 : points / total * 20;

  Map<String, dynamic> toJson() => {
    'id': id,
    'examId': examId,
    'examTitle': examTitle,
    'version': version,
    'name': studentName,
    'class': className,
    'date': date,
    'image': imagePath,
    'sheetId': sheetId,
    'answers': answers,
    'correct': correctAnswers,
    'per': perQuestion,
    'points': points,
    'total': total,
    'at': createdAt,
  };

  factory ExamResult.fromJson(Map<String, dynamic> j) => ExamResult(
    id: j['id'] as String,
    examId: j['examId'] as String,
    examTitle: j['examTitle'] as String,
    version: j['version'] as String,
    studentName: j['name'] as String,
    className: j['class'] as String,
    date: j['date'] as String,
    imagePath: j['image'] as String,
    sheetId: j['sheetId'] as String? ?? '',
    answers: List<String>.from(j['answers'] as List),
    correctAnswers: List<String>.from(j['correct'] as List),
    perQuestion: (j['per'] as List).map((e) => (e as num).toDouble()).toList(),
    points: (j['points'] as num).toDouble(),
    total: j['total'] as int,
    createdAt: j['at'] as int,
  );
}
