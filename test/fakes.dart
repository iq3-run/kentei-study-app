import 'dart:math';

import 'package:flutter_riverpod/misc.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/document_store.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/set_file_picker.dart';
import 'package:kentei_study/features/questions/scoring.dart';

class MemoryStore implements DocumentStore {
  final Map<String, String> documents = {};
  bool failWrites = false;

  void _check() {
    if (failWrites) throw Exception('disk full');
  }

  @override
  Future<List<String>> names() async => documents.keys.toList();

  @override
  Future<String?> read(String name) async => documents[name];

  @override
  Future<void> write(String name, String content) async {
    _check();
    documents[name] = content;
  }

  @override
  Future<void> append(String name, String line) async {
    _check();
    documents[name] = '${documents[name] ?? ''}\n$line\n';
  }

  @override
  Future<void> delete(String name) async {
    _check();
    documents.remove(name);
  }
}

List<Override> testOverrides({
  required DateTime Function() clock,
  required MemoryStore store,
  Future<PickedFile?> Function()? pick,
}) => [
  clockProvider.overrideWithValue(clock),
  documentStoreProvider.overrideWith((ref) async => store),
  randomProvider.overrideWithValue(Random(1)),
  setFilePickerProvider.overrideWithValue(pick ?? () async => null),
];

/// The first choice is always right.
Question question(
  String id, {
  String genre = 'A',
  Set<int> answers = const {0},
}) => Question(
  id: id,
  genre: genre,
  text: '問題$id',
  choices: const [
    Choice(text: '正しい', explanation: '正しい理由'),
    Choice(text: '誤り1'),
    Choice(text: '誤り2'),
    Choice(text: '誤り3'),
  ],
  answers: answers,
  multiple: answers.length > 1,
  explanation: '解説$id',
);

QuestionSet questionSet(
  List<Question> questions, {
  String id = 'test',
  String title = 'テスト検定',
  List<Genre>? genres,
  ExamFormat exam = const ExamFormat(timeLimitMinutes: 20, questionCount: 2),
}) => QuestionSet(
  id: id,
  title: title,
  genres:
      genres ??
      [
        for (final name in {for (final q in questions) q.genre})
          Genre(name: name),
      ],
  questions: questions,
  exam: exam,
);
