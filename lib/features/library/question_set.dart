import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class Choice {
  const new({required this.text, this.explanation = ''});

  final String text;

  /// Why this choice is right or wrong; may be empty.
  final String explanation;

  Map<String, dynamic> toJson() => {
    'text': text,
    if (explanation.isNotEmpty) 'explanation': explanation,
  };
}

@immutable
class Question {
  const new({
    required this.id,
    required this.genre,
    required this.text,
    required this.choices,
    required this.answers,
    required this.multiple,
    this.explanation = '',
    this.source = '',
    this.image,
    this.shuffleChoices = true,
  });

  /// Ties the answer history to the question, so it must survive edits.
  final String id;
  final String genre;
  final String text;
  final List<Choice> choices;

  /// Indices into [choices].
  final Set<int> answers;

  /// Whether to offer checkboxes instead of radio buttons.
  final bool multiple;
  final String explanation;
  final String source;
  final Uint8List? image;

  /// False when the order carries meaning, e.g. "all of the above".
  final bool shuffleChoices;

  Map<String, dynamic> toJson() => {
    'id': id,
    'genre': genre,
    'text': text,
    'choices': [for (final c in choices) c.toJson()],
    'answers': [for (final a in answers) a + 1],
    'multiple': multiple,
    if (explanation.isNotEmpty) 'explanation': explanation,
    if (source.isNotEmpty) 'source': source,
    if (image != null) 'image': base64Encode(image!),
    if (!shuffleChoices) 'shuffleChoices': false,
  };
}

@immutable
class Genre {
  const new({required this.name, this.examCount});

  final String name;

  /// How many of a real exam's questions come from this genre, if known.
  final int? examCount;

  Map<String, dynamic> toJson() => {
    'name': name,
    if (examCount != null) 'examCount': examCount,
  };
}

@immutable
class ExamFormat {
  const new({
    this.timeLimitMinutes = 60,
    this.questionCount = 40,
    this.passingPercent = 70,
    this.passingIsEstimate = false,
    this.partialCredit = false,
  });

  final int timeLimitMinutes;
  final int questionCount;
  final int passingPercent;

  /// The organizer doesn't publish the line; [passingPercent] is a guess.
  final bool passingIsEstimate;

  /// Whether a multiple-answer question can score between 0 and 1.
  final bool partialCredit;

  Map<String, dynamic> toJson() => {
    'timeLimitMinutes': timeLimitMinutes,
    'questionCount': questionCount,
    'passingPercent': passingPercent,
    'passingIsEstimate': passingIsEstimate,
    'scoring': partialCredit ? 'partial' : 'exact',
  };
}

@immutable
class QuestionSet {
  new({
    required this.id,
    required this.title,
    required this.genres,
    required this.questions,
    this.description = '',
    this.version = '',
    this.exam = const ExamFormat(),
  });

  final String id;
  final String title;
  final String description;
  final String version;
  final ExamFormat exam;
  final List<Genre> genres;
  final List<Question> questions;

  late final Map<String, Question> byId = {for (final q in questions) q.id: q};

  Map<String, dynamic> toJson() => {
    'format': questionSetFormat,
    'formatVersion': questionSetFormatVersion,
    'id': id,
    'title': title,
    if (description.isNotEmpty) 'description': description,
    if (version.isNotEmpty) 'version': version,
    'exam': exam.toJson(),
    'genres': [for (final g in genres) g.toJson()],
    'questions': [for (final q in questions) q.toJson()],
  };
}

const questionSetFormat = 'kentei-question-set';
const questionSetFormatVersion = 1;
