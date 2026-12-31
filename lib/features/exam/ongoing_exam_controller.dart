import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:kentei_study/core/document_store.dart';
import 'package:kentei_study/core/serial_queue.dart';
import 'package:kentei_study/features/exam/ongoing_exam.dart';
import 'package:kentei_study/features/study/history.dart';

/// The unfinished mock exam of one question set, by set ID; null if there is
/// none.
final AsyncNotifierProviderFamily<OngoingExamController, OngoingExam?, String>
ongoingExamProvider = AsyncNotifierProvider.family(OngoingExamController.new);

class OngoingExamController extends AsyncNotifier<OngoingExam?> {
  new(this.setId);

  final String setId;
  final _queue = SerialQueue();

  String get _document => 'exam_$setId.json';

  @override
  Future<OngoingExam?> build() async {
    final store = await ref.watch(documentStoreProvider.future);
    final raw = await store.read(_document);
    if (raw == null) return null;
    final exam = OngoingExam.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    // The app was closed between recording the result and deleting this.
    final history = await ref.read(historyProvider(setId).future);
    return history.exams.any((e) => e.id == exam.id) ? null : exam;
  }

  Future<void> save(OngoingExam exam) => _queue.add(() async {
    await future;
    final store = await ref.read(documentStoreProvider.future);
    await store.write(_document, jsonEncode(exam.toJson()));
    if (ref.mounted) state = AsyncData(exam);
  });

  Future<void> discard() => _queue.add(() async {
    await future;
    final store = await ref.read(documentStoreProvider.future);
    await store.delete(_document);
    if (ref.mounted) state = const AsyncData(null);
  });

  /// Records the result, then drops the unfinished exam.
  Future<void> finish(ExamRecord record) async {
    await ref.read(historyProvider(setId).notifier).addExam(record);
    await discard();
  }
}
