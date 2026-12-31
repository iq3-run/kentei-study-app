import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kentei_study/features/practice/practice_plan.dart';
import 'package:kentei_study/features/study/history.dart';
import 'package:kentei_study/features/study/progress.dart';

import '../fakes.dart';

Attempt answer(
  String id,
  DateTime at, {
  bool correct = true,
  bool unsure = false,
}) => Attempt(
  questionId: id,
  at: at,
  selected: {if (correct) 0 else 1},
  correct: correct,
  unsure: unsure,
);

void main() {
  final day1 = DateTime(2026, 12, 30, 23, 50);
  DateTime day(int n, [int hour = 9]) => DateTime(2026, 12, 29 + n, hour);

  group('review dates', () {
    QuestionProgress after(List<Attempt> attempts) =>
        progressOf(attempts)['q']!;

    test('a mistake comes back the next day', () {
      final p = after([answer('q', day1, correct: false)]);
      expect(p.dueOn, DateTime(2026, 12, 31));
      expect(p.isDue(day1), isFalse);
      expect(p.isDue(DateTime(2026, 12, 31, 0, 1)), isTrue);
    });

    test('getting it right later that day changes nothing', () {
      final p = after([
        answer('q', day(1), correct: false),
        answer('q', day(1, 10)),
      ]);
      expect(p.dueOn, day(2, 0));
      expect(p.streak, 0);
      expect(p.lastCorrect, isTrue);
      expect(p.needsWork, isTrue);
    });

    test('correct answers on different days space the reviews out', () {
      expect(after([answer('q', day(1))]).dueOn, day(4, 0));
      final p = after([answer('q', day(1)), answer('q', day(4))]);
      expect(p.streak, 2);
      expect(p.dueOn, day(11, 0));
    });

    test('a guess comes back the next day without losing the streak', () {
      final p = after([answer('q', day(1)), answer('q', day(4), unsure: true)]);
      expect(p.streak, 1);
      expect(p.dueOn, day(5, 0));
      expect(p.needsWork, isTrue);
    });

    test('a mistake is settled by two good days', () {
      final p = after([
        answer('q', day(1), correct: false),
        answer('q', day(2)),
        answer('q', day(5)),
      ]);
      expect(p.needsWork, isFalse);
    });

    test('the interval stops growing', () {
      var at = day(1);
      final attempts = <Attempt>[];
      for (var i = 0; i < 10; i++) {
        attempts.add(answer('q', at));
        at = after(attempts).dueOn;
      }
      expect(after(attempts).streak, 10);
    });
  });

  test('mastery counts all questions, accuracy only the answered', () {
    final m = Mastery.of([
      question('1'),
      question('2'),
      question('3'),
      question('4'),
    ], progressOf([answer('1', day(1)), answer('2', day(1), correct: false)]));
    expect(m.masteredRatio, 0.25);
    expect(m.accuracy, 0.5);
    expect(Mastery.of([question('1')], const {}).accuracy, isNull);
  });

  group('practice', () {
    final set = questionSet([
      for (var i = 0; i < 4; i++) question('a$i'),
      for (var i = 0; i < 4; i++) question('b$i', genre: 'B'),
    ]);
    final progress = progressOf([
      answer('a0', day(1), correct: false),
      answer('a1', day(1), correct: false),
      answer('a2', day(1), unsure: true),
      answer('b0', day(1)),
      answer('b1', day(1)),
      answer('b2', day(1)),
    ]);
    List<String> plan(PracticeMode mode, {String? genre}) => [
      for (final q in planPractice(
        set: set,
        progress: progress,
        mode: mode,
        now: day(2),
        random: Random(3),
        genre: genre,
      ))
        q.id,
    ];

    test('recommended: due, then new, then the rest', () {
      final ids = plan(PracticeMode.recommended);
      expect(ids.take(3), unorderedEquals(['a0', 'a1', 'a2']));
      expect(ids.skip(3).take(2), unorderedEquals(['a3', 'b3']));
      expect(ids, hasLength(8));
    });

    test('mistakes: wrong ones before guesses', () {
      final ids = plan(PracticeMode.mistakes);
      expect(ids.take(2), unorderedEquals(['a0', 'a1']));
      expect(ids.last, 'a2');
      expect(ids, hasLength(3));
    });

    test('unanswered, review and weak genres', () {
      expect(plan(PracticeMode.unanswered), unorderedEquals(['a3', 'b3']));
      expect(plan(PracticeMode.unanswered, genre: 'B'), ['b3']);
      expect(plan(PracticeMode.review), hasLength(3));
      expect(weakGenres(set, progress), ['A']);
      expect(
        plan(PracticeMode.weakGenres),
        unorderedEquals(['a0', 'a1', 'a2', 'a3']),
      );
    });

    test('a genre with too few answers is not judged', () {
      expect(
        weakGenres(set, progressOf([answer('a0', day(1), correct: false)])),
        isEmpty,
      );
    });
  });

  test('the daily target spreads what is left over the days', () {
    final set = questionSet([for (var i = 0; i < 10; i++) question('$i')]);
    int? target(DateTime exam, [List<Attempt> attempts = const []]) =>
        dailyTarget(
          set: set,
          progressBeforeToday: progressOf(attempts),
          examDate: exam,
          now: day(5),
        );
    expect(target(day(9, 0)), 5);
    expect(target(day(9, 0), [answer('0', day(1)), answer('0', day(4))]), 5);
    expect(target(day(6, 0)), 10);
    expect(target(day(5, 0)), isNull);
    expect(target(day(4, 0)), isNull);
  });

  test('weekly accuracy leaves gaps for idle weeks', () {
    expect(
      weeklyAccuracy(
        [
          answer('1', DateTime(2026, 12, 10)),
          answer('1', DateTime(2026, 12, 10), correct: false),
          answer('1', DateTime(2026, 12, 25)),
        ],
        DateTime(2026, 12, 31),
        weeks: 3,
      ),
      [null, null, 1.0],
    );
    expect(
      weeklyAccuracy(
        [answer('1', DateTime(2026, 12, 11)), answer('1', day1)],
        DateTime(2026, 12, 31),
        weeks: 3,
      ),
      [1.0, null, 1.0],
    );
  });

  test('history skips a line cut short by a crash', () {
    final good = encodeAttempt(answer('1', day(1), unsure: true));
    final history = History.decode(
      '\n$good\n\n${good.substring(0, 20)}\n$good\n',
    );
    expect(history.attempts, hasLength(2));
    expect(history.attempts.first.unsure, isTrue);
    expect(history.attempts.first.at, day(1));
  });
}
