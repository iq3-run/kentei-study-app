import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:kentei_study/core/document_store.dart';
import 'package:kentei_study/core/serial_queue.dart';

/// One answered question. Kept forever; every figure in the app is computed
/// from these.
@immutable
class Attempt {
  const new({
    required this.questionId,
    required this.at,
    required this.selected,
    required this.correct,
    this.unsure = false,
    this.elapsed = Duration.zero,
  });

  final String questionId;
  final DateTime at;

  /// Indices into the question's choices, as they were at the time.
  final Set<int> selected;
  final bool correct;

  /// The user marked the answer as a guess.
  final bool unsure;
  final Duration elapsed;
}

@immutable
class ExamAnswer {
  const new({
    required this.questionId,
    required this.genre,
    required this.selected,
    required this.unsure,
    required this.elapsed,
    required this.correct,
    required this.score,
  });

  final String questionId;
  final String genre;

  /// Empty if the question was left unanswered.
  final Set<int> selected;
  final bool unsure;
  final Duration elapsed;
  final bool correct;

  /// From 0 to 1.
  final double score;
}

/// A finished mock exam.
@immutable
class ExamRecord {
  const new({
    required this.id,
    required this.finishedAt,
    required this.elapsed,
    required this.timeLimit,
    required this.passingPercent,
    required this.passingIsEstimate,
    required this.timedOut,
    required this.answers,
  });

  final int id;
  final DateTime finishedAt;
  final Duration elapsed;
  final Duration timeLimit;
  final int passingPercent;
  final bool passingIsEstimate;
  final bool timedOut;
  final List<ExamAnswer> answers;

  double get _points => answers.fold(0, (sum, a) => sum + a.score);

  /// From 0 to 1.
  double get ratio => _points / answers.length;

  /// The tolerance absorbs the rounding of summed partial scores.
  bool get passed => _points * 100 + 1e-6 >= passingPercent * answers.length;

  int get correctCount => answers.where((a) => a.correct).length;
}

@immutable
class History {
  const new({this.attempts = const [], this.exams = const []});

  factory decode(String lines) {
    final attempts = <Attempt>[];
    final exams = <ExamRecord>[];
    for (final line in const LineSplitter().convert(lines)) {
      if (line.isEmpty) continue;
      try {
        final json = jsonDecode(line) as Map<String, dynamic>;
        if (json['type'] == 'exam') {
          final exam = _decodeExam(json);
          exams.add(exam);
          attempts.addAll(_attemptsOf(exam));
        } else {
          attempts.add(_decodeAttempt(json));
        }
      } on FormatException {
        // Cut short by a crash while it was being written.
        debugPrint('Skipped an unreadable history line');
      }
    }
    return History(attempts: _sorted(attempts), exams: exams);
  }

  /// Oldest first, including the answers given in [exams].
  final List<Attempt> attempts;

  /// Oldest first.
  final List<ExamRecord> exams;

  History withAttempt(Attempt attempt) =>
      History(attempts: _sorted([...attempts, attempt]), exams: exams);

  History withExam(ExamRecord exam) => History(
    attempts: _sorted([...attempts, ..._attemptsOf(exam)]),
    exams: [...exams, exam],
  );

  static List<Attempt> _attemptsOf(ExamRecord exam) => [
    for (final a in exam.answers)
      if (a.selected.isNotEmpty)
        Attempt(
          questionId: a.questionId,
          at: exam.finishedAt,
          selected: a.selected,
          correct: a.correct,
          unsure: a.unsure,
          elapsed: a.elapsed,
        ),
  ];

  static List<Attempt> _sorted(List<Attempt> attempts) =>
      attempts..sort((a, b) => a.at.compareTo(b.at));
}

String encodeAttempt(Attempt a) => jsonEncode({
  'type': 'answer',
  'q': a.questionId,
  'at': a.at.millisecondsSinceEpoch,
  'selected': a.selected.toList(),
  'correct': a.correct,
  'unsure': a.unsure,
  'ms': a.elapsed.inMilliseconds,
});

Attempt _decodeAttempt(Map<String, dynamic> json) => Attempt(
  questionId: json['q'] as String,
  at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
  selected: (json['selected'] as List).cast<int>().toSet(),
  correct: json['correct'] as bool,
  unsure: json['unsure'] as bool,
  elapsed: Duration(milliseconds: json['ms'] as int),
);

String encodeExam(ExamRecord e) => jsonEncode({
  'type': 'exam',
  'id': e.id,
  'at': e.finishedAt.millisecondsSinceEpoch,
  'ms': e.elapsed.inMilliseconds,
  'limitMs': e.timeLimit.inMilliseconds,
  'passing': e.passingPercent,
  'estimate': e.passingIsEstimate,
  'timedOut': e.timedOut,
  'answers': [
    for (final a in e.answers)
      {
        'q': a.questionId,
        'genre': a.genre,
        'selected': a.selected.toList(),
        'unsure': a.unsure,
        'ms': a.elapsed.inMilliseconds,
        'correct': a.correct,
        'score': a.score,
      },
  ],
});

ExamRecord _decodeExam(Map<String, dynamic> json) => ExamRecord(
  id: json['id'] as int,
  finishedAt: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
  elapsed: Duration(milliseconds: json['ms'] as int),
  timeLimit: Duration(milliseconds: json['limitMs'] as int),
  passingPercent: json['passing'] as int,
  passingIsEstimate: json['estimate'] as bool,
  timedOut: json['timedOut'] as bool,
  answers: [
    for (final a in (json['answers'] as List).cast<Map<String, dynamic>>())
      ExamAnswer(
        questionId: a['q'] as String,
        genre: a['genre'] as String,
        selected: (a['selected'] as List).cast<int>().toSet(),
        unsure: a['unsure'] as bool,
        elapsed: Duration(milliseconds: a['ms'] as int),
        correct: a['correct'] as bool,
        score: (a['score'] as num).toDouble(),
      ),
  ],
);

/// The history of one question set, by set ID. It outlives the set itself, so
/// importing the same set again picks up where the user left off.
final AsyncNotifierProviderFamily<HistoryController, History, String>
historyProvider = AsyncNotifierProvider.family(HistoryController.new);

class HistoryController extends AsyncNotifier<History> {
  new(this.setId);

  final String setId;
  final _queue = SerialQueue();

  String get _document => 'history_$setId.jsonl';

  @override
  Future<History> build() async {
    final store = await ref.watch(documentStoreProvider.future);
    return History.decode(await store.read(_document) ?? '');
  }

  Future<void> addAttempt(Attempt attempt) => _append(
    encodeAttempt(attempt),
    (history) => history.withAttempt(attempt),
  );

  /// Does nothing if this exam is already recorded.
  Future<void> addExam(ExamRecord exam) => _append(
    encodeExam(exam),
    (history) => history.exams.any((e) => e.id == exam.id)
        ? null
        : history.withExam(exam),
  );

  Future<void> _append(String line, History? Function(History) update) =>
      _queue.add(() async {
        final updated = update(await future);
        if (updated == null) return;
        final store = await ref.read(documentStoreProvider.future);
        await store.append(_document, line);
        if (ref.mounted) state = AsyncData(updated);
      });
}
