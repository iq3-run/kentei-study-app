import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/study/history.dart';

/// Days until the next review, by the number of days in a row on which the
/// question was answered correctly.
const _reviewIntervals = [1, 3, 7, 14, 30, 60];

/// A question counts as settled from this streak on.
const settledStreak = 2;

/// What the history says about one question.
@immutable
class QuestionProgress {
  const new({
    required this.lastAt,
    required this.lastCorrect,
    required this.lastUnsure,
    required this.streak,
    required this.everWrong,
    required this.dueOn,
  });
  factory after(QuestionProgress? before, Attempt attempt) {
    final sameDay = before != null && dayOf(before.lastAt) == dayOf(attempt.at);
    final confident = attempt.correct && !attempt.unsure;
    final int streak;
    final DateTime dueOn;
    if (!attempt.correct) {
      streak = 0;
      dueOn = dayOf(attempt.at, plus: 1);
    } else if (!confident) {
      streak = before?.streak ?? 0;
      dueOn = dayOf(attempt.at, plus: 1);
    } else if (sameDay) {
      // Right after a mistake it is still due tomorrow.
      streak = before.streak;
      dueOn = before.dueOn;
    } else {
      streak = (before?.streak ?? 0) + 1;
      dueOn = dayOf(
        attempt.at,
        plus: _reviewIntervals[min(streak, _reviewIntervals.length - 1)],
      );
    }
    return QuestionProgress(
      lastAt: attempt.at,
      lastCorrect: attempt.correct,
      lastUnsure: attempt.unsure,
      streak: streak,
      everWrong: (before?.everWrong ?? false) || !attempt.correct,
      dueOn: dueOn,
    );
  }

  final DateTime lastAt;
  final bool lastCorrect;
  final bool lastUnsure;

  /// Counts days, not answers: repeating a question within a day says little
  /// about remembering it.
  final int streak;
  final bool everWrong;
  final DateTime dueOn;

  bool isDue(DateTime now) => !dayOf(now).isBefore(dueOn);

  /// Got wrong or guessed, and not settled since.
  bool get needsWork =>
      !lastCorrect || lastUnsure || (everWrong && streak < settledStreak);
}

/// By question ID; questions never answered are absent.
Map<String, QuestionProgress> progressOf(Iterable<Attempt> attempts) {
  final progress = <String, QuestionProgress>{};
  for (final a in attempts) {
    progress[a.questionId] = QuestionProgress.after(progress[a.questionId], a);
  }
  return progress;
}

/// How far the user is through some questions, going by the latest answer to
/// each.
@immutable
class Mastery {
  const new({
    required this.total,
    required this.answered,
    required this.correct,
  });

  factory of(
    Iterable<Question> questions,
    Map<String, QuestionProgress> progress,
  ) {
    var total = 0;
    var answered = 0;
    var correct = 0;
    for (final q in questions) {
      total++;
      final p = progress[q.id];
      if (p == null) continue;
      answered++;
      if (p.lastCorrect) correct++;
    }
    return Mastery(total: total, answered: answered, correct: correct);
  }

  final int total;
  final int answered;
  final int correct;

  /// Of all questions, answered or not.
  double get masteredRatio => total == 0 ? 0 : correct / total;

  /// Of the answered questions; null if there are none.
  double? get accuracy => answered == 0 ? null : correct / answered;
}

Map<String, Mastery> masteryByGenre(
  QuestionSet set,
  Map<String, QuestionProgress> progress,
) => {
  for (final g in set.genres)
    g.name: Mastery.of(set.questions.where((q) => q.genre == g.name), progress),
};

/// Too few answers would make a single slip look like a weakness.
const minAnswersToJudge = 3;
const _weakBelow = 0.8;
const _maxWeakGenres = 3;

/// The weakest genres first; empty if none stands out yet.
List<String> weakGenres(
  QuestionSet set,
  Map<String, QuestionProgress> progress,
) {
  final weak = [
    for (final MapEntry(:key, :value) in masteryByGenre(set, progress).entries)
      if (value.answered >= min(minAnswersToJudge, value.total) &&
          value.accuracy! < _weakBelow)
        (genre: key, accuracy: value.accuracy!),
  ]..sort((a, b) => a.accuracy.compareTo(b.accuracy));
  return [for (final w in weak.take(_maxWeakGenres)) w.genre];
}

/// How many questions to answer today so that each one is settled by the exam.
/// Null once the exam day has come. Takes the state at the start of the day:
/// otherwise the target would shrink with every answer.
int? dailyTarget({
  required QuestionSet set,
  required Map<String, QuestionProgress> progressBeforeToday,
  required DateTime examDate,
  required DateTime now,
}) {
  final days = calendarDaysBetween(now, examDate);
  if (days <= 0) return null;
  final answersNeeded = set.questions.fold(
    0,
    (sum, q) =>
        sum + max(0, settledStreak - (progressBeforeToday[q.id]?.streak ?? 0)),
  );
  return min((answersNeeded / days).ceil(), set.questions.length);
}

/// Share of correct answers in each of the last [weeks] seven-day spans, the
/// one ending today last. Null where nothing was answered.
List<double?> weeklyAccuracy(
  Iterable<Attempt> attempts,
  DateTime now, {
  int weeks = 8,
}) {
  final answered = List.filled(weeks, 0);
  final correct = List.filled(weeks, 0);
  for (final a in attempts) {
    final daysAgo = calendarDaysBetween(a.at, now);
    if (daysAgo < 0 || daysAgo >= weeks * 7) continue;
    final week = weeks - 1 - daysAgo ~/ 7;
    answered[week]++;
    if (a.correct) correct[week]++;
  }
  return [
    for (var i = 0; i < weeks; i++)
      if (answered[i] == 0) null else correct[i] / answered[i],
  ];
}
