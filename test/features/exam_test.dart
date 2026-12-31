import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kentei_study/features/exam/ongoing_exam.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/questions/scoring.dart';
import 'package:kentei_study/features/study/history.dart';

import '../fakes.dart';

void main() {
  final now = DateTime(2026, 12, 31, 9);

  test('partial credit: wrong ticks cancel right ones', () {
    final q = question('1', answers: {0, 1});
    double score(Set<int> s, {bool partial = true}) =>
        scoreOf(q, s, partialCredit: partial);
    expect(score({0, 1}), 1);
    expect(score({0}), 0.5);
    expect(score({0}, partial: false), 0);
    expect(score({0, 2}), 0);
    expect(score({0, 1, 2}), 0.5);
    expect(score({0, 1, 2, 3}), 0);
    expect(score({}), 0);
  });

  test('allocation follows the shares and fills up from other genres', () {
    expect(allocate(total: 10, weights: [1, 4], available: [50, 50]), [2, 8]);
    expect(allocate(total: 10, weights: [1, 4], available: [50, 5]), [5, 5]);
    expect(allocate(total: 10, weights: [1, 1], available: [2, 3]), [2, 3]);
    const chapters = [1, 1, 6, 9, 7, 2, 1, 4, 2, 4, 1, 1, 1];
    expect(
      allocate(
        total: 40,
        weights: chapters,
        available: List.filled(chapters.length, 20),
      ),
      chapters,
    );
  });

  test('drawing takes different questions, genre by genre', () {
    final set = questionSet(
      [
        for (var i = 0; i < 6; i++) question('a$i'),
        for (var i = 0; i < 6; i++) question('b$i', genre: 'B'),
      ],
      genres: const [
        Genre(name: 'B', examCount: 3),
        Genre(name: 'A', examCount: 1),
      ],
    );
    final exam = drawExam(
      set: set,
      format: const ExamFormat(questionCount: 4),
      now: now,
      random: Random(1),
    );
    final ids = [for (final i in exam.items) i.questionId];
    expect(ids.toSet(), hasLength(4));
    expect([for (final id in ids) id[0]], ['b', 'b', 'b', 'a']);
    expect(exam.items.first.choiceOrder.toSet(), {0, 1, 2, 3});
  });

  test('a paused exam and its result survive being saved', () {
    final set = questionSet([question('1'), question('2'), question('3')]);
    var exam = drawExam(
      set: set,
      format: const ExamFormat(questionCount: 3, passingPercent: 66),
      now: now,
      random: Random(1),
    );
    exam = exam
        .updateCurrent((i) => i.copyWith(selected: {0}))
        .spend(const Duration(seconds: 30))
        .moveTo(1)
        .updateCurrent((i) => i.copyWith(selected: {0}, unsure: true))
        .spend(const Duration(seconds: 10));
    final json = jsonEncode(exam.toJson());
    exam = OngoingExam.fromJson(jsonDecode(json) as Map<String, dynamic>);
    expect(jsonEncode(exam.toJson()), json);
    expect(exam.elapsed, const Duration(seconds: 40));
    expect(exam.items[0].elapsed, const Duration(seconds: 30));

    final record = exam.grade(set, finishedAt: now);
    expect(record.correctCount, 2);
    expect(record.passed, isTrue);
    expect(record.timedOut, isFalse);

    final history = History.decode(encodeExam(record));
    expect(history.exams.single.ratio, closeTo(2 / 3, 1e-9));
    // The unanswered question stays unanswered.
    expect(history.attempts, hasLength(2));
    expect(history.attempts.where((a) => a.unsure), hasLength(1));
  });
}
