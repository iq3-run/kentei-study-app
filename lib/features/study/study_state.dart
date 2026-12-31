import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/features/library/library_controller.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/set_options.dart';
import 'package:kentei_study/features/study/history.dart';
import 'package:kentei_study/features/study/progress.dart';

/// Everything the screens show about the current question set.
@immutable
class StudyState {
  const new({
    required this.set,
    required this.options,
    required this.examFormat,
    required this.history,
    required this.progress,
    required this.now,
    required this.answeredToday,
    required this.goal,
  });

  factory of(QuestionSet set, Library library, History history, DateTime now) {
    final options = library.optionsOf(set.id);
    final today = dayOf(now);
    // The set may have lost questions that were answered long ago.
    final attempts = [
      for (final a in history.attempts)
        if (set.byId.containsKey(a.questionId)) a,
    ];
    final examDate = options.examDate;
    return StudyState(
      set: set,
      options: options,
      examFormat: library.examOf(set),
      history: History(attempts: attempts, exams: history.exams),
      progress: progressOf(attempts),
      now: now,
      answeredToday: {
        for (final a in attempts)
          if (!a.at.isBefore(today)) a.questionId,
      }.length,
      goal:
          options.dailyGoal ??
          (examDate == null
              ? null
              : dailyTarget(
                  set: set,
                  progressBeforeToday: progressOf(
                    attempts.where((a) => a.at.isBefore(today)),
                  ),
                  examDate: examDate,
                  now: now,
                )),
    );
  }

  final QuestionSet set;
  final SetOptions options;
  final ExamFormat examFormat;
  final History history;
  final Map<String, QuestionProgress> progress;
  final DateTime now;

  /// Different questions, not answers.
  final int answeredToday;

  /// Questions to answer today; null if there is nothing to go by.
  final int? goal;
}

/// Null if there are no question sets yet.
final studyProvider = Provider<AsyncValue<StudyState?>>((ref) {
  final library = ref.watch(libraryProvider);
  if (!library.hasValue) {
    return library.whenData((_) => null);
  }
  final set = library.requireValue.current;
  if (set == null) return const AsyncData(null);
  final now = ref.watch(nowProvider);
  return ref
      .watch(historyProvider(set.id))
      .whenData((h) => StudyState.of(set, library.requireValue, h, now));
});
