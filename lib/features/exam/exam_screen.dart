import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/keep_screen_on.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/exam/exam_result_screen.dart';
import 'package:kentei_study/features/exam/ongoing_exam.dart';
import 'package:kentei_study/features/exam/ongoing_exam_controller.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/questions/question_view.dart';
import 'package:material_ui/material_ui.dart';

const List<int> _warnAtMinutes = [10, 5, 1];

/// A running mock exam. The clock runs only while this is on screen, and every
/// step is saved, so the exam can be left and resumed at any time.
class ExamScreen extends ConsumerStatefulWidget {
  const new({required this.set, required this.exam, super.key});

  final QuestionSet set;
  final OngoingExam exam;

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  late OngoingExam _exam = widget.exam;
  late final AppLifecycleListener _lifecycle;
  late final OngoingExamController _controller;
  Timer? _timer;

  /// Up to when the time has been counted.
  late DateTime _countedTo;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(ongoingExamProvider(widget.set.id).notifier);
    _lifecycle = AppLifecycleListener(
      onHide: () {
        // Saving now would bring the finished exam back.
        if (_finishing) return;
        _stopClock();
        unawaited(_save());
      },
      onShow: () {
        if (!_finishing) _startClock();
      },
    );
    _startClock();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _startClock() {
    _countedTo = ref.read(clockProvider)();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _stopClock() {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
    _countTime();
  }

  void _countTime() {
    final now = ref.read(clockProvider)();
    final spent = now.difference(_countedTo);
    _countedTo = now;
    // The device's clock may have been set back.
    if (spent > Duration.zero) _exam = _exam.spend(spent);
  }

  void _tick() {
    if (_finishing) return;
    final before = _exam.remaining;
    setState(_countTime);
    if (_exam.remaining <= Duration.zero) {
      unawaited(_finish());
      return;
    }
    for (final minutes in _warnAtMinutes) {
      final mark = Duration(minutes: minutes);
      if (before > mark && _exam.remaining <= mark) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text('残り$minutes分です')));
      }
    }
  }

  Future<bool> _save() => saveWithFeedback(ScaffoldMessenger.of(context), () {
    return _controller.save(_exam);
  });

  void _change(OngoingExam Function(OngoingExam) update) {
    if (_finishing) return;
    setState(() {
      if (_timer != null) _countTime();
      _exam = update(_exam);
    });
    unawaited(_save());
  }

  Future<void> _handIn() async {
    final open = _exam.items.length - _exam.answeredCount;
    final marked = _exam.items.where((i) => i.unsure).length;
    final confirmed = await confirm(
      context,
      title: '模試を終了しますか？',
      message: [
        if (open > 0) '未解答が$open問あります。',
        if (marked > 0) '見直しの印が$marked問に残っています。',
        '終了すると採点し、解答は変えられません。',
      ].join('\n'),
      action: '終了して採点',
      cancel: '戻る',
    );
    if (confirmed && mounted) await _finish();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() {
      _finishing = true;
      _stopClock();
    });
    // A sheet or dialog may be open when the time runs out.
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    navigator.popUntil((r) => r == route);
    final record = _exam.grade(
      widget.set,
      finishedAt: ref.read(clockProvider)(),
    );
    final saved = await saveWithFeedback(
      ScaffoldMessenger.of(context),
      () => _controller.finish(record),
    );
    if (!mounted) return;
    if (!saved) {
      setState(() => _finishing = false);
      // With no time left, the button remains to try again.
      if (_exam.remaining > Duration.zero) _startClock();
      return;
    }
    await navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ExamResultScreen(set: widget.set, record: record),
      ),
    );
  }

  Future<void> _showOverview() async {
    final index = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _Overview(_exam),
    );
    if (index != null && mounted) _change((e) => e.moveTo(index));
  }

  @override
  Widget build(BuildContext context) {
    final item = _exam.items[_exam.index];
    final question = widget.set.byId[item.questionId]!;
    final last = _exam.index == _exam.items.length - 1;
    final hurry = _exam.remaining <= Duration(minutes: _warnAtMinutes[1]);
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_finishing,
      onPopInvokedWithResult: (popped, _) {
        if (!popped || _finishing) return;
        _stopClock();
        unawaited(_save());
      },
      child: KeepScreenOn(
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: '中断する',
              icon: const Icon(Icons.pause),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            title: Text(
              '残り ${formatCountdown(_exam.remaining)}',
              style: hurry ? TextStyle(color: theme.colorScheme.error) : null,
            ),
            actions: [
              TextButton(
                onPressed: _finishing ? null : _handIn,
                child: const Text('終了'),
              ),
            ],
          ),
          body: AbsorbPointer(
            absorbing: _finishing,
            child: ContentList(
              key: ValueKey(_exam.index),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_exam.index + 1} / ${_exam.items.length}問',
                      ),
                    ),
                    FilterChip(
                      avatar: const Icon(Icons.flag_outlined),
                      label: const Text('自信なし・見直す'),
                      selected: item.unsure,
                      showCheckmark: false,
                      onSelected: (on) => _change(
                        (e) => e.updateCurrent((i) => i.copyWith(unsure: on)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                QuestionForm(
                  question: question,
                  order: item.choiceOrder,
                  selected: item.selected,
                  onChanged: (s) => _change(
                    (e) => e.updateCurrent((i) => i.copyWith(selected: s)),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: BottomBar(
            children: [
              IconButton.outlined(
                tooltip: '前の問題',
                onPressed: _exam.index == 0
                    ? null
                    : () => _change((e) => e.moveTo(e.index - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: _showOverview,
                  child: Text(
                    '一覧（解答 ${_exam.answeredCount}/${_exam.items.length}）',
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: '次の問題',
                onPressed: last
                    ? null
                    : () => _change((e) => e.moveTo(e.index + 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// All questions by number; pops with the index of the one tapped.
class _Overview extends StatelessWidget {
  const new(this.exam);

  final OngoingExam exam;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(
          '塗りつぶしは解答済み、旗は見直しの印です。'
          '未解答 ${exam.items.length - exam.answeredCount}問',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, item) in exam.items.indexed)
              _NumberTile(
                number: i + 1,
                answered: item.selected.isNotEmpty,
                unsure: item.unsure,
                current: i == exam.index,
                onTap: () => Navigator.of(context).pop(i),
              ),
          ],
        ),
      ],
    ),
  );
}

class _NumberTile extends StatelessWidget {
  const new({
    required this.number,
    required this.answered,
    required this.unsure,
    required this.current,
    required this.onTap,
  });

  final int number;
  final bool answered;
  final bool unsure;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = answered ? scheme.onPrimaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      label:
          '$number問目、${answered ? '解答済み' : '未解答'}'
          '${unsure ? '、見直しの印あり' : ''}',
      excludeSemantics: true,
      child: Material(
        color: answered ? scheme.primaryContainer : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: current ? scheme.primary : scheme.outlineVariant,
            width: current ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 48,
            child: Stack(
              children: [
                Center(
                  child: Text('$number', style: TextStyle(color: foreground)),
                ),
                if (unsure)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Icon(Icons.flag, size: 14, color: scheme.error),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
