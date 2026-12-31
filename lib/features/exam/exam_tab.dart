import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/exam/exam_result_screen.dart';
import 'package:kentei_study/features/exam/exam_screen.dart';
import 'package:kentei_study/features/exam/ongoing_exam.dart';
import 'package:kentei_study/features/exam/ongoing_exam_controller.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/set_options_sheet.dart';
import 'package:kentei_study/features/questions/scoring.dart';
import 'package:kentei_study/features/study/history.dart';
import 'package:kentei_study/features/study/study_state.dart';
import 'package:material_ui/material_ui.dart';

String passingLine({required int percent, required bool isEstimate}) =>
    '合格ライン${isEstimate ? 'の目安' : ''} $percent%';

class ExamTab extends ConsumerWidget {
  const new(this.study, {super.key});

  final StudyState study;

  QuestionSet get set => study.set;

  Future<void> _open(BuildContext context, OngoingExam exam) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ExamScreen(set: set, exam: exam),
        ),
      );

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final exam = drawExam(
      set: set,
      format: study.examFormat,
      now: ref.read(clockProvider)(),
      random: ref.read(randomProvider),
    );
    final saved = await saveWithFeedback(
      ScaffoldMessenger.of(context),
      () => ref.read(ongoingExamProvider(set.id).notifier).save(exam),
    );
    if (saved && context.mounted) await _open(context, exam);
  }

  Future<void> _discard(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await confirm(
      context,
      title: '中断中の模試を破棄しますか？',
      message: 'ここまでの解答は記録に残りません。',
      action: '破棄する',
    );
    if (!confirmed) return;
    await saveWithFeedback(
      messenger,
      () => ref.read(ongoingExamProvider(set.id).notifier).discard(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody(
    value: ref.watch(ongoingExamProvider(set.id)),
    builder: (ongoing) => ContentList(
      children: [
        if (ongoing == null)
          _NewExamCard(study: study, onStart: () => _start(context, ref))
        else
          _PausedExamCard(
            exam: ongoing,
            onResume: () => _open(context, ongoing),
            onDiscard: () => _discard(context, ref),
          ),
        const SectionTitle('過去の結果'),
        if (study.history.exams.isEmpty)
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text('まだ模試の記録がありません。'),
          ),
        for (final record in study.history.exams.reversed)
          _RecordCard(
            record: record,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ExamResultScreen(set: set, record: record),
              ),
            ),
          ),
      ],
    ),
  );
}

class _NewExamCard extends StatelessWidget {
  const new({required this.study, required this.onStart});

  final StudyState study;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final format = study.examFormat;
    final total = study.set.questions.length;
    final count = min(format.questionCount, total);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              '$count問・${format.timeLimitMinutes}分',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              passingLine(
                percent: format.passingPercent,
                isEstimate: format.passingIsEstimate,
              ),
            ),
            if (count < format.questionCount)
              Text('問題セットが$total問のため、本番（${format.questionCount}問）より少なくなります。'),
            const Text('途中でやめても、続きから再開できます。中断している間は時間が止まります。'),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: onStart,
                    child: const Text('模試を始める'),
                  ),
                ),
                TextButton(
                  onPressed: () => showSetOptions(context, study.set.id),
                  child: const Text('設定'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PausedExamCard extends StatelessWidget {
  const new({
    required this.exam,
    required this.onResume,
    required this.onDiscard,
  });

  final OngoingExam exam;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text('中断中の模試', style: Theme.of(context).textTheme.titleLarge),
          Text('${exam.items.length}問中 ${exam.answeredCount}問に解答'),
          Text('残り ${formatCountdown(exam.remaining)}'),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onResume,
                  child: const Text('続きから再開'),
                ),
              ),
              TextButton(onPressed: onDiscard, child: const Text('破棄')),
            ],
          ),
        ],
      ),
    ),
  );
}

class _RecordCard extends StatelessWidget {
  const new({required this.record, required this.onTap});

  final ExamRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(
          record.passed ? Icons.check_circle : Icons.cancel_outlined,
          color: record.passed ? scheme.tertiary : scheme.error,
        ),
        title: Text(
          '${formatPercent(record.ratio)}　'
          '${record.passed ? '合格ライン以上' : '合格ライン未満'}',
        ),
        subtitle: Text(
          '${formatDateTime(record.finishedAt)}・'
          '${record.answers.length}問中 ${record.correctCount}問正解',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
