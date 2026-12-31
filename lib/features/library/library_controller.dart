import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/document_store.dart';
import 'package:kentei_study/core/serial_queue.dart';
import 'package:kentei_study/features/exam/ongoing_exam_controller.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/question_set_reader.dart';
import 'package:kentei_study/features/library/set_options.dart';

@immutable
class Library {
  const new({this.sets = const [], this.currentId, this.options = const {}});

  /// By title.
  final List<QuestionSet> sets;
  final String? currentId;

  /// By set ID; kept for deleted sets too.
  final Map<String, SetOptions> options;

  /// Null only if there are no sets.
  QuestionSet? get current =>
      sets.where((s) => s.id == currentId).firstOrNull ?? sets.firstOrNull;

  QuestionSet? find(String id) => sets.where((s) => s.id == id).firstOrNull;

  SetOptions optionsOf(String id) => options[id] ?? const SetOptions();

  ExamFormat examOf(QuestionSet set) => optionsOf(set.id).exam ?? set.exam;
}

final libraryProvider = AsyncNotifierProvider<LibraryController, Library>(
  LibraryController.new,
);

const _settingsDocument = 'settings.json';
final _setDocument = RegExp(r'^set_(.+)\.json$');

class LibraryController extends AsyncNotifier<Library> {
  final _queue = SerialQueue();

  @override
  Future<Library> build() async {
    final store = await ref.watch(documentStoreProvider.future);
    final sets = <QuestionSet>[
      for (final name in await store.names())
        if (_setDocument.hasMatch(name)) readJsonSet((await store.read(name))!),
    ];
    final settings = await store.read(_settingsDocument);
    final json = settings == null
        ? const <String, dynamic>{}
        : jsonDecode(settings) as Map<String, dynamic>;
    return Library(
      sets: _sorted(sets),
      currentId: json['currentSetId'] as String?,
      options: {
        for (final MapEntry(:key, :value)
            in ((json['options'] ?? const <String, dynamic>{})
                    as Map<String, dynamic>)
                .entries)
          key: SetOptions.fromJson(value as Map<String, dynamic>),
      },
    );
  }

  /// Adds [set], or replaces the one with the same ID, and switches to it.
  /// A paused exam of the replaced set is discarded, as its questions may
  /// have changed.
  Future<void> put(QuestionSet set) => _update((library, store) async {
    await ref.read(ongoingExamProvider(set.id).notifier).discard();
    await store.write('set_${set.id}.json', jsonEncode(set.toJson()));
    return Library(
      sets: _sorted([
        for (final s in library.sets)
          if (s.id != set.id) s,
        set,
      ]),
      currentId: set.id,
      options: library.options,
    );
  });

  /// The answer history and the options stay, in case the set comes back.
  Future<void> remove(String id) => _update((library, store) async {
    await ref.read(ongoingExamProvider(id).notifier).discard();
    await store.delete('set_$id.json');
    return Library(
      sets: [
        for (final s in library.sets)
          if (s.id != id) s,
      ],
      currentId: library.currentId == id ? null : library.currentId,
      options: library.options,
    );
  });

  Future<void> select(String id) => _update(
    (library, _) async =>
        Library(sets: library.sets, currentId: id, options: library.options),
  );

  Future<void> setOptions(String id, SetOptions options) => _update(
    (library, _) async => Library(
      sets: library.sets,
      currentId: library.currentId,
      options: {...library.options, id: options},
    ),
  );

  Future<void> _update(
    Future<Library> Function(Library, DocumentStore) change,
  ) => _queue.add(() async {
    final store = await ref.read(documentStoreProvider.future);
    final updated = await change(await future, store);
    await store.write(
      _settingsDocument,
      jsonEncode({
        'currentSetId': updated.currentId,
        'options': {
          for (final MapEntry(:key, :value) in updated.options.entries)
            key: value.toJson(),
        },
      }),
    );
    if (ref.mounted) state = AsyncData(updated);
  });

  static List<QuestionSet> _sorted(List<QuestionSet> sets) =>
      sets..sort((a, b) => a.title.compareTo(b.title));
}
