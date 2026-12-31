import 'dart:math';

import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/exam/exam_tab.dart';
import 'package:kentei_study/features/practice/practice_tab.dart';
import 'package:kentei_study/features/stats/ratio_bar.dart';
import 'package:kentei_study/features/stats/trend_chart.dart';
import 'package:kentei_study/features/study/progress.dart';
import 'package:kentei_study/features/study/study_state.dart';
import 'package:material_ui/material_ui.dart';

const _examsShown = 10;
const _weeksShown = 8;

class StatsTab extends StatefulWidget {
  const new(this.study, {super.key});

  final StudyState study;

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> {
  String? _genre;

  StudyState get study => widget.study;

  @override
  void didUpdateWidget(StatsTab old) {
    super.didUpdateWidget(old);
    if (study.set.genres.every((g) => g.name != _genre)) _genre = null;
  }

  @override
  Widget build(BuildContext context) {
    final line = study.examFormat.passingPercent;
    final lineLabel = passingLine(
      percent: line,
      isEstimate: study.examFormat.passingIsEstimate,
    );
    final exams = study.history.exams;
    final recent = exams.skip(max(0, exams.length - _examsShown)).toList();
    final weekly = weeklyAccuracy(
      study.history.attempts.where(
        (a) => _genre == null || study.set.byId[a.questionId]!.genre == _genre,
      ),
      study.now,
    );
    return ContentList(
      children: [
        MasteryCard(Mastery.of(study.set.questions, study.progress)),
        const SectionTitle('ジャンル別の正答率'),
        Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            '答えた問題の、いちばん新しい結果で計算しています。'
            '縦線は$lineLabelです。',
          ),
        ),
        for (final MapEntry(:key, value: m) in masteryByGenre(
          study.set,
          study.progress,
        ).entries)
          RatioBar(
            label: key,
            ratio: m.accuracy,
            note: [
              '${m.total}問中 ${m.answered}問に回答',
              if (m.accuracy case final a?)
                if (a * 100 + 1e-6 >= line)
                  '合格ライン以上'
                else
                  'あと${(line - a * 100).ceil()}ポイント',
            ].join('・'),
            mark: line / 100,
          ),
        const SectionTitle('正答率の推移（1週間ごと）'),
        DropdownButtonFormField<String?>(
          key: ValueKey((study.set.id, _genre)),
          initialValue: _genre,
          isExpanded: true,
          items: [
            const DropdownMenuItem(child: Text('すべてのジャンル')),
            for (final g in study.set.genres)
              DropdownMenuItem(
                value: g.name,
                child: Text(g.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (genre) => setState(() => _genre = genre),
        ),
        const SizedBox(height: 12),
        if (weekly.every((v) => v == null))
          const Text('この$_weeksShown週間の回答がありません。')
        else
          TrendChart(
            values: weekly,
            labels: [
              for (var i = _weeksShown - 1; i >= 0; i--)
                '${formatDate(dayOf(study.now, plus: -7 * i - 6))}〜',
            ],
            mark: line / 100,
          ),
        const SectionTitle('模試の推移（直近$_examsShown回）'),
        if (recent.isEmpty)
          const Text('模試を受けると、ここに推移が表示されます。')
        else
          TrendChart(
            values: [for (final e in recent) e.ratio],
            labels: [for (final e in recent) formatDate(e.finishedAt)],
            mark: line / 100,
          ),
      ],
    );
  }
}
