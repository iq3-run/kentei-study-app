import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/questions/question_view.dart';
import 'package:kentei_study/features/questions/scoring.dart';
import 'package:kentei_study/features/study/history.dart';
import 'package:material_ui/material_ui.dart';

/// Asks the questions one by one, explaining each right after its answer.
/// Every answer is saved at once, so leaving halfway loses nothing.
class PracticeScreen extends ConsumerStatefulWidget {
  const new({
    required this.setId,
    required this.title,
    required this.questions,
    super.key,
  });

  final String setId;
  final String title;
  final List<Question> questions;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  late List<Question> _questions = widget.questions;
  int _index = 0;
  late List<int> _order;
  late DateTime _shownAt;
  Set<int> _selected = {};
  bool _unsure = false;
  bool _saving = false;
  bool _answered = false;
  List<Question> _wrong = [];

  Question get _question => _questions[_index];
  bool get _finished => _index >= _questions.length;

  @override
  void initState() {
    super.initState();
    _show(0);
  }

  void _show(int index) {
    _index = index;
    _selected = {};
    _unsure = false;
    _answered = false;
    if (_finished) return;
    _order = choiceOrder(_question, ref.read(randomProvider));
    _shownAt = ref.read(clockProvider)();
  }

  void _restart(List<Question> questions) => setState(() {
    _questions = questions;
    _wrong = [];
    _show(0);
  });

  Future<void> _submit() async {
    final now = ref.read(clockProvider)();
    final correct = isCorrect(_question, _selected);
    setState(() => _saving = true);
    final saved = await saveWithFeedback(
      ScaffoldMessenger.of(context),
      () => ref
          .read(historyProvider(widget.setId).notifier)
          .addAttempt(
            Attempt(
              questionId: _question.id,
              at: now,
              selected: _selected,
              correct: correct,
              unsure: _unsure,
              elapsed: now.difference(_shownAt),
            ),
          ),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (!saved) return;
      _answered = true;
      if (!correct) _wrong.add(_question);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(4),
        child: LinearProgressIndicator(
          value: (_index + (_answered ? 1 : 0)) / _questions.length,
        ),
      ),
    ),
    body: _finished
        ? _Summary(
            total: _questions.length,
            wrong: _wrong,
            onRetry: () => _restart(_wrong),
          )
        : ContentList(
            // A new question starts at the top.
            key: ValueKey((_questions, _index, _answered)),
            children: [
              Text('${_index + 1} / ${_questions.length}問'),
              const SizedBox(height: 8),
              if (_answered) ...[
                _Verdict(correct: isCorrect(_question, _selected)),
                QuestionReview(
                  question: _question,
                  selected: _selected,
                  order: _order,
                ),
              ] else
                QuestionForm(
                  question: _question,
                  order: _order,
                  selected: _selected,
                  onChanged: (s) {
                    if (!_saving) setState(() => _selected = s);
                  },
                ),
            ],
          ),
    bottomNavigationBar: _finished ? null : BottomBar(children: _actions()),
  );

  List<Widget> _actions() => _answered
      ? [
          Expanded(
            child: FilledButton(
              onPressed: () => setState(() => _show(_index + 1)),
              child: Text(_index + 1 < _questions.length ? '次へ' : '結果を見る'),
            ),
          ),
        ]
      : [
          FilterChip(
            label: const Text('自信なし'),
            selected: _unsure,
            onSelected: _saving
                ? null
                : (unsure) => setState(() => _unsure = unsure),
          ),
          Expanded(
            child: FilledButton(
              onPressed: _selected.isEmpty || _saving ? null : _submit,
              child: const Text('回答する'),
            ),
          ),
        ];
}

class _Verdict extends StatelessWidget {
  const new({required this.correct});

  final bool correct;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = correct
        ? theme.colorScheme.tertiary
        : theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Row(
          spacing: 8,
          children: [
            Icon(correct ? Icons.check_circle : Icons.cancel, color: color),
            Text(
              correct ? '正解です' : '不正解です',
              style: theme.textTheme.titleLarge!.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const new({required this.total, required this.wrong, required this.onRetry});

  final int total;
  final List<Question> wrong;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final correct = total - wrong.length;
    final text = Theme.of(context).textTheme;
    return ContentList(
      children: [
        const SizedBox(height: 16),
        Text('練習の結果', style: text.titleMedium),
        Text(formatPercent(correct / total), style: text.displayMedium),
        Text('$total問中 $correct問に正解しました'),
        const SizedBox(height: 16),
        if (wrong.isNotEmpty) ...[
          FilledButton(
            onPressed: onRetry,
            child: Text('間違えた${wrong.length}問をもう一度'),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('練習を終える'),
        ),
      ],
    );
  }
}
