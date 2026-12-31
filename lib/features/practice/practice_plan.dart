import 'dart:math';

import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/study/progress.dart';

enum PracticeMode {
  recommended('おすすめ', '復習の時期が来た問題と、まだ解いていない問題'),
  review('今日の復習', '忘れかける頃に、もう一度'),
  weakGenres('苦手ジャンル', '正答率の低いジャンルを集中的に'),
  mistakes('間違えた問題', '間違えた問題と、自信がなかった問題'),
  unanswered('未回答', 'まだ一度も解いていない問題'),
  all('全問から', 'すべての問題からランダムに');

  new(this.label, this.description);

  final String label;
  final String description;
}

/// The questions that fit [mode], in the order to ask them; random where the
/// mode sees no difference. Only from [genre] if given.
List<Question> planPractice({
  required QuestionSet set,
  required Map<String, QuestionProgress> progress,
  required PracticeMode mode,
  required DateTime now,
  required Random random,
  String? genre,
}) {
  final weak = mode == PracticeMode.weakGenres
      ? weakGenres(set, progress)
      : const <String>[];

  /// Lower comes first; null leaves the question out.
  int? rank(Question q) {
    final p = progress[q.id];
    return switch (mode) {
      PracticeMode.recommended =>
        p == null
            ? 1
            : p.isDue(now)
            ? 0
            : 2,
      PracticeMode.review => p != null && p.isDue(now) ? 0 : null,
      PracticeMode.weakGenres =>
        !weak.contains(q.genre)
            ? null
            : p == null
            ? 1
            : p.needsWork
            ? 0
            : 2,
      PracticeMode.mistakes =>
        p == null || !p.needsWork
            ? null
            : !p.lastCorrect
            ? 0
            : 1,
      PracticeMode.unanswered => p == null ? 0 : null,
      PracticeMode.all => 0,
    };
  }

  final byRank = <int, List<Question>>{};
  for (final q in set.questions) {
    if (genre != null && q.genre != genre) continue;
    final r = rank(q);
    if (r != null) (byRank[r] ??= []).add(q);
  }
  return [
    for (final r in byRank.keys.toList()..sort())
      ...byRank[r]!..shuffle(random),
  ];
}
