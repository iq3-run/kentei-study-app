import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/library/set_options_sheet.dart';
import 'package:kentei_study/features/practice/practice_plan.dart';
import 'package:kentei_study/features/practice/practice_screen.dart';
import 'package:kentei_study/features/questions/scoring.dart';
import 'package:kentei_study/features/study/progress.dart';
import 'package:kentei_study/features/study/study_state.dart';
import 'package:material_ui/material_ui.dart';

/// Null stands for all that fit.
const List<int?> _counts = [5, 10, 20, 50, null];

class PracticeTab extends ConsumerStatefulWidget {
  const new(this.study, {super.key});

  final StudyState study;

  @override
  ConsumerState<PracticeTab> createState() => _PracticeTabState();
}

class _PracticeTabState extends ConsumerState<PracticeTab> {
  int? _count = 10;
  String? _genre;

  StudyState get study => widget.study;

  @override
  void didUpdateWidget(PracticeTab old) {
    super.didUpdateWidget(old);
    if (study.set.genres.every((g) => g.name != _genre)) _genre = null;
  }

  int _available(PracticeMode mode) => planPractice(
    set: study.set,
    progress: study.progress,
    mode: mode,
    now: study.now,
    random: Random(0),
    genre: _genre,
  ).length;

  Future<void> _start(PracticeMode mode) async {
    final questions = planPractice(
      set: study.set,
      progress: study.progress,
      mode: mode,
      now: ref.read(clockProvider)(),
      random: ref.read(randomProvider),
      genre: _genre,
    );
    if (questions.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeScreen(
          setId: study.set.id,
          title: mode.label,
          questions: questions.take(_count ?? questions.length).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final weak = weakGenres(study.set, study.progress);
    return ContentList(
      children: [
        _TodayCard(study),
        MasteryCard(Mastery.of(study.set.questions, study.progress)),
        const SectionTitle('練習する'),
        Row(
          spacing: 12,
          children: [
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<String?>(
                key: ValueKey((study.set.id, _genre)),
                initialValue: _genre,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'ジャンル'),
                items: [
                  const DropdownMenuItem(child: Text('すべて')),
                  for (final g in study.set.genres)
                    DropdownMenuItem(
                      value: g.name,
                      child: Text(g.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (genre) => setState(() => _genre = genre),
              ),
            ),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<int?>(
                initialValue: _count,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '問題数'),
                items: [
                  for (final c in _counts)
                    DropdownMenuItem(
                      value: c,
                      child: Text(c == null ? '全部' : '$c問'),
                    ),
                ],
                onChanged: (count) => setState(() => _count = count),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final mode in PracticeMode.values)
          _ModeCard(
            mode: mode,
            available: _available(mode),
            note: switch (mode) {
              PracticeMode.weakGenres =>
                weak.isEmpty
                    ? '$minAnswersToJudge問以上答えて、正答率が低いジャンルが対象です'
                    : weak.join('、'),
              _ => mode.description,
            },
            onStart: () => _start(mode),
          ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const new(this.study);

  final StudyState study;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final examDate = study.options.examDate;
    final days = examDate == null
        ? null
        : calendarDaysBetween(study.now, examDate);
    final goal = study.goal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(switch (days) {
                    null => '今日の学習',
                    0 => '今日は試験日です',
                    < 0 => '試験日を過ぎました',
                    _ => '試験まであと$days日',
                  }, style: theme.textTheme.titleMedium),
                ),
                TextButton(
                  onPressed: () => showSetOptions(context, study.set.id),
                  child: Text(examDate == null ? '試験日を設定' : '変更'),
                ),
              ],
            ),
            if (goal == null)
              Text('今日は${study.answeredToday}問に答えました')
            else ...[
              LinearProgressIndicator(
                value: goal == 0 ? 1 : min(1, study.answeredToday / goal),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              Text(
                study.answeredToday >= goal
                    ? '今日の目標を達成しました（${study.answeredToday} / $goal問）'
                    : '今日の目標 ${study.answeredToday} / $goal問',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class MasteryCard extends StatelessWidget {
  const new(this.mastery, {super.key});

  final Mastery mastery;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _Figure(
              label: '習得率',
              value: formatPercent(mastery.masteredRatio),
              note: '全${mastery.total}問中 ${mastery.correct}問',
            ),
          ),
          Expanded(
            child: _Figure(
              label: '回答した問題の正答率',
              value: switch (mastery.accuracy) {
                null => '—',
                final a => formatPercent(a),
              },
              note: '${mastery.answered}問中 ${mastery.correct}問',
            ),
          ),
        ],
      ),
    ),
  );
}

class _Figure extends StatelessWidget {
  const new({required this.label, required this.value, required this.note});

  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.labelMedium),
        Text(value, style: text.headlineMedium),
        Text(note, style: text.bodySmall),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const new({
    required this.mode,
    required this.available,
    required this.note,
    required this.onStart,
  });

  final PracticeMode mode;
  final int available;
  final String note;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      enabled: available > 0,
      leading: Icon(switch (mode) {
        PracticeMode.recommended => Icons.auto_awesome_outlined,
        PracticeMode.review => Icons.event_repeat,
        PracticeMode.weakGenres => Icons.trending_down,
        PracticeMode.mistakes => Icons.replay,
        PracticeMode.unanswered => Icons.fiber_new_outlined,
        PracticeMode.all => Icons.shuffle,
      }),
      title: Text(mode.label),
      subtitle: Text(note),
      trailing: Text('$available問'),
      onTap: onStart,
    ),
  );
}
