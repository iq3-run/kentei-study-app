import 'package:flutter/foundation.dart';
import 'package:kentei_study/features/library/question_set.dart';

/// What the user chose for one question set. Kept apart from the set so that
/// importing a newer version doesn't undo it.
@immutable
class SetOptions {
  const new({this.examDate, this.dailyGoal, this.exam});

  factory fromJson(Map<String, dynamic> json) => SetOptions(
    examDate: switch (json['examDate']) {
      final String date => DateTime.parse(date),
      _ => null,
    },
    dailyGoal: json['dailyGoal'] as int?,
    exam: switch (json['exam']) {
      final Map<String, dynamic> e => ExamFormat(
        timeLimitMinutes: e['timeLimitMinutes'] as int,
        questionCount: e['questionCount'] as int,
        passingPercent: e['passingPercent'] as int,
        passingIsEstimate: e['passingIsEstimate'] as bool,
        partialCredit: e['scoring'] == 'partial',
      ),
      _ => null,
    },
  );

  final DateTime? examDate;

  /// Null to work it out from [examDate].
  final int? dailyGoal;

  /// Replaces the format that came with the set.
  final ExamFormat? exam;

  Map<String, dynamic> toJson() => {
    // A calendar day, not an instant: it must not move with the time zone.
    'examDate': ?examDate?.toIso8601String(),
    'dailyGoal': ?dailyGoal,
    'exam': ?exam?.toJson(),
  };
}
