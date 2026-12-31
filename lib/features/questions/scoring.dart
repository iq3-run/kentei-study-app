import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/features/library/question_set.dart';

/// Overridable in tests.
final randomProvider = Provider<Random>((ref) => Random());

bool isCorrect(Question question, Set<int> selected) =>
    setEquals(question.answers, selected);

/// From 0 to 1. With [partialCredit], each wrong choice cancels a right one,
/// so that ticking everything earns nothing.
double scoreOf(
  Question question,
  Set<int> selected, {
  required bool partialCredit,
}) {
  if (isCorrect(question, selected)) return 1;
  if (!partialCredit || !question.multiple) return 0;
  final right = selected.intersection(question.answers).length;
  final wrong = selected.length - right;
  return max(0, right - wrong) / question.answers.length;
}

/// The order in which to show the choices, as indices into them.
List<int> choiceOrder(Question question, Random random) {
  final order = List.generate(question.choices.length, (i) => i);
  return question.shuffleChoices ? (order..shuffle(random)) : order;
}
