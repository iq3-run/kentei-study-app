import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/exam/exam_tab.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/practice/practice_screen.dart';
import 'package:kentei_study/features/questions/question_view.dart';
import 'package:kentei_study/features/stats/ratio_bar.dart';
import 'package:kentei_study/features/study/history.dart';
import 'package:material_ui/material_ui.dart';

enum _Filter { all, wrong, unsure }

class ExamResultScreen extends StatefulWidget {
  const new({required this.set, required this.record, super.key});

  /// As it is now; questions may have been removed since the exam.
  final QuestionSet set;
  final ExamRecord record;

  @override
  State<ExamResultScreen> createState() => _ExamResultScreenState();
}

class _ExamResultScreenState extends State<ExamResultScreen> {
  _Filter _filter = _Filter.all;

  ExamRecord get record => widget.record;

  void _practiceWrong(List<Question> questions) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PracticeScreen(
        setId: widget.set.id,
        title: '模試で間違えた問題',
        questions: questions,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final wrong = [
      for (final a in record.answers)
        if (!a.correct) ?widget.set.byId[a.questionId],
    ];
    final shown = [
      for (final (i, a) in record.answers.indexed)
        if (switch (_filter) {
          _Filter.all => true,
          _Filter.wrong => !a.correct,
          _Filter.unsure => a.unsure,
        })
          (number: i + 1, answer: a),
    ];
    final genres = <String, ({double points, int count})>{};
    for (final a in record.answers) {
      final g = genres[a.genre] ?? (points: 0, count: 0);
      genres[a.genre] = (points: g.points + a.score, count: g.count + 1);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('模試の結果')),
      body: ContentList(
        children: [
          _ScoreCard(record),
          if (wrong.isNotEmpty)
            FilledButton(
              onPressed: () => _practiceWrong(wrong),
              child: Text('間違えた${wrong.length}問を練習する'),
            ),
          const SectionTitle('ジャンル別'),
          for (final MapEntry(:key, :value) in genres.entries)
            RatioBar(
              label: key,
              ratio: value.points / value.count,
              note: '${value.count}問',
              mark: record.passingPercent / 100,
            ),
          const SectionTitle('振り返り'),
          SegmentedButton<_Filter>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: _Filter.all, label: Text('すべて')),
              ButtonSegment(
                value: _Filter.wrong,
                label: Text(
                  '不正解 ${record.answers.length - record.correctCount}',
                ),
              ),
              ButtonSegment(
                value: _Filter.unsure,
                label: Text(
                  '自信なし ${record.answers.where((a) => a.unsure).length}',
                ),
              ),
            ],
            selected: {_filter},
            onSelectionChanged: (s) => setState(() => _filter = s.single),
          ),
          const SizedBox(height: 8),
          for (final (i, s) in shown.indexed)
            _AnswerTile(
              number: s.number,
              answer: s.answer,
              question: widget.set.byId[s.answer.questionId],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      _ReviewScreen(set: widget.set, entries: shown, start: i),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const new(this.record);

  final ExamRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = record.passed
        ? theme.colorScheme.tertiary
        : theme.colorScheme.error;
    final line = passingLine(
      percent: record.passingPercent,
      isEstimate: record.passingIsEstimate,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(formatDateTime(record.finishedAt)),
            Text(
              formatPercent(record.ratio),
              style: theme.textTheme.displayMedium,
            ),
            Row(
              spacing: 8,
              children: [
                Icon(
                  record.passed ? Icons.check_circle : Icons.cancel_outlined,
                  color: color,
                ),
                Expanded(
                  child: Text(
                    '${record.passed ? '合格ライン以上' : '合格ライン未満'}（$line）',
                  ),
                ),
              ],
            ),
            Text('${record.answers.length}問中 ${record.correctCount}問正解'),
            Text(
              '所要時間 ${formatMinutes(record.elapsed)} / '
              '${formatMinutes(record.timeLimit)}'
              '${record.timedOut ? '（時間切れ）' : ''}',
            ),
          ],
        ),
      ),
    );
  }
}

class _AnswerTile extends StatelessWidget {
  const new({
    required this.number,
    required this.answer,
    required this.question,
    required this.onTap,
  });

  final int number;
  final ExamAnswer answer;
  final Question? question;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(
        answer.correct ? Icons.check_circle : Icons.cancel_outlined,
        color: answer.correct ? scheme.tertiary : scheme.error,
        semanticLabel: answer.correct ? '正解' : '不正解',
      ),
      title: Text(
        '$number. ${question?.text ?? '（この問題は今のセットにありません）'}'.replaceAll(
          RegExp(r'```\w*|`|\n'),
          ' ',
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          answer.genre,
          if (answer.selected.isEmpty) '未回答',
          if (answer.unsure) '自信なし',
        ].join('・'),
      ),
      onTap: question == null ? null : onTap,
    );
  }
}

/// Steps through the answers of an exam.
class _ReviewScreen extends StatefulWidget {
  const new({required this.set, required this.entries, required this.start});

  final QuestionSet set;
  final List<({int number, ExamAnswer answer})> entries;
  final int start;

  @override
  State<_ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<_ReviewScreen> {
  late int _index = widget.start;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entries[_index];
    final question = widget.set.byId[entry.answer.questionId];
    return Scaffold(
      appBar: AppBar(title: Text('${entry.number}問目の振り返り')),
      body: ContentList(
        key: ValueKey(_index),
        children: [
          if (question == null)
            const Text('この問題は今のセットにありません。')
          else
            QuestionReview(
              question: question,
              selected: entry.answer.selected,
              unsure: entry.answer.unsure,
            ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _index == 0 ? null : () => setState(() => _index--),
              child: const Text('前へ'),
            ),
          ),
          Text('${_index + 1} / ${widget.entries.length}'),
          Expanded(
            child: FilledButton(
              onPressed: _index == widget.entries.length - 1
                  ? null
                  : () => setState(() => _index++),
              child: const Text('次へ'),
            ),
          ),
        ],
      ),
    );
  }
}
