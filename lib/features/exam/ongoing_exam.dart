import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/questions/scoring.dart';
import 'package:kentei_study/features/study/history.dart';

@immutable
class ExamItem {
  const new({
    required this.questionId,
    required this.choiceOrder,
    this.selected = const {},
    this.unsure = false,
    this.elapsed = Duration.zero,
  });

  factory fromJson(Map<String, dynamic> json) => ExamItem(
    questionId: json['q'] as String,
    choiceOrder: (json['order'] as List).cast<int>(),
    selected: (json['selected'] as List).cast<int>().toSet(),
    unsure: json['unsure'] as bool,
    elapsed: Duration(milliseconds: json['ms'] as int),
  );

  final String questionId;
  final List<int> choiceOrder;
  final Set<int> selected;
  final bool unsure;
  final Duration elapsed;

  ExamItem copyWith({Set<int>? selected, bool? unsure, Duration? elapsed}) =>
      ExamItem(
        questionId: questionId,
        choiceOrder: choiceOrder,
        selected: selected ?? this.selected,
        unsure: unsure ?? this.unsure,
        elapsed: elapsed ?? this.elapsed,
      );

  Map<String, dynamic> toJson() => {
    'q': questionId,
    'order': choiceOrder,
    'selected': selected.toList(),
    'unsure': unsure,
    'ms': elapsed.inMilliseconds,
  };
}

/// A mock exam that has been started and not handed in. Holds its own copy of
/// the format: changing the settings must not affect a running exam.
@immutable
class OngoingExam {
  const new({
    required this.id,
    required this.format,
    required this.items,
    this.index = 0,
    this.elapsed = Duration.zero,
  });

  factory fromJson(Map<String, dynamic> json) => OngoingExam(
    id: json['id'] as int,
    format: ExamFormat(
      timeLimitMinutes: json['limitMinutes'] as int,
      questionCount: (json['items'] as List).length,
      passingPercent: json['passing'] as int,
      passingIsEstimate: json['estimate'] as bool,
      partialCredit: json['partial'] as bool,
    ),
    index: json['index'] as int,
    elapsed: Duration(milliseconds: json['ms'] as int),
    items: [
      for (final i in (json['items'] as List).cast<Map<String, dynamic>>())
        ExamItem.fromJson(i),
    ],
  );

  final int id;
  final ExamFormat format;
  final List<ExamItem> items;

  /// The question being looked at.
  final int index;

  /// Time spent with the exam on screen; stands still while it is paused.
  final Duration elapsed;

  Duration get timeLimit => Duration(minutes: format.timeLimitMinutes);
  Duration get remaining => timeLimit - elapsed;
  int get answeredCount => items.where((i) => i.selected.isNotEmpty).length;

  OngoingExam moveTo(int index) => OngoingExam(
    id: id,
    format: format,
    items: items,
    index: index,
    elapsed: elapsed,
  );

  /// Counts [time] towards the exam and the question on screen.
  OngoingExam spend(Duration time) => OngoingExam(
    id: id,
    format: format,
    items: _withCurrent((i) => i.copyWith(elapsed: i.elapsed + time)),
    index: index,
    elapsed: elapsed + time,
  );

  OngoingExam updateCurrent(ExamItem Function(ExamItem) update) => OngoingExam(
    id: id,
    format: format,
    items: _withCurrent(update),
    index: index,
    elapsed: elapsed,
  );

  List<ExamItem> _withCurrent(ExamItem Function(ExamItem) update) => [
    for (final (i, item) in items.indexed)
      if (i == index) update(item) else item,
  ];

  ExamRecord grade(QuestionSet set, {required DateTime finishedAt}) =>
      ExamRecord(
        id: id,
        finishedAt: finishedAt,
        elapsed: elapsed < timeLimit ? elapsed : timeLimit,
        timeLimit: timeLimit,
        passingPercent: format.passingPercent,
        passingIsEstimate: format.passingIsEstimate,
        timedOut: elapsed >= timeLimit,
        answers: [
          for (final item in items)
            if (set.byId[item.questionId] case final question?)
              ExamAnswer(
                questionId: question.id,
                genre: question.genre,
                selected: item.selected,
                unsure: item.unsure,
                elapsed: item.elapsed,
                correct: isCorrect(question, item.selected),
                score: scoreOf(
                  question,
                  item.selected,
                  partialCredit: format.partialCredit,
                ),
              ),
        ],
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'limitMinutes': format.timeLimitMinutes,
    'passing': format.passingPercent,
    'estimate': format.passingIsEstimate,
    'partial': format.partialCredit,
    'index': index,
    'ms': elapsed.inMilliseconds,
    'items': [for (final i in items) i.toJson()],
  };
}

/// Draws the questions of a mock exam, following the genres' shares in the
/// real one, and shows them genre by genre in the set's order.
OngoingExam drawExam({
  required QuestionSet set,
  required ExamFormat format,
  required DateTime now,
  required Random random,
}) {
  final pools = {
    for (final g in set.genres)
      g.name: set.questions.where((q) => q.genre == g.name).toList()
        ..shuffle(random),
  };
  final knownShares = set.genres.any((g) => (g.examCount ?? 0) > 0);
  final counts = allocate(
    total: format.questionCount,
    weights: [
      for (final g in set.genres)
        if (knownShares) g.examCount ?? 0 else pools[g.name]!.length,
    ],
    available: [for (final g in set.genres) pools[g.name]!.length],
  );
  return OngoingExam(
    id: now.millisecondsSinceEpoch,
    format: format,
    items: [
      for (final (i, g) in set.genres.indexed)
        for (final q in pools[g.name]!.take(counts[i]))
          ExamItem(questionId: q.id, choiceOrder: choiceOrder(q, random)),
    ],
  );
}

/// Splits [total] in proportion to [weights] without exceeding [available].
/// What a full group can't take goes to the others; the sum is below [total]
/// only if there isn't enough in all.
List<int> allocate({
  required int total,
  required List<int> weights,
  required List<int> available,
}) {
  final counts = List.filled(weights.length, 0);
  final goal = min(total, available.fold(0, (a, b) => a + b));
  final weightSum = weights.fold(0, (a, b) => a + b);
  for (var given = 0; given < goal; given++) {
    // The group furthest behind its share gets the next one.
    var best = -1;
    var bestGap = double.negativeInfinity;
    for (var i = 0; i < counts.length; i++) {
      if (counts[i] >= available[i]) continue;
      final share = weightSum == 0 ? 0.0 : goal * weights[i] / weightSum;
      final gap = share - counts[i];
      if (gap > bestGap) {
        best = i;
        bestGap = gap;
      }
    }
    counts[best]++;
  }
  return counts;
}
