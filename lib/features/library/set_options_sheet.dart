import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/format.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/library/library_controller.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/set_options.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showSetOptions(BuildContext context, String setId) =>
    showFormSheet(context, _SetOptionsForm(setId));

class _SetOptionsForm extends ConsumerStatefulWidget {
  const new(this.setId);

  final String setId;

  @override
  ConsumerState<_SetOptionsForm> createState() => _SetOptionsFormState();
}

class _SetOptionsFormState extends ConsumerState<_SetOptionsForm> {
  final _form = GlobalKey<FormState>();
  final _goal = TextEditingController();
  final _minutes = TextEditingController();
  final _count = TextEditingController();
  final _passing = TextEditingController();
  late final QuestionSet _set;
  DateTime? _examDate;
  bool _partialCredit = false;

  @override
  void initState() {
    super.initState();
    final library = ref.read(libraryProvider).requireValue;
    _set = library.find(widget.setId)!;
    final options = library.optionsOf(_set.id);
    _examDate = options.examDate;
    _goal.text = options.dailyGoal?.toString() ?? '';
    _fill(library.examOf(_set));
  }

  void _fill(ExamFormat exam) {
    _minutes.text = '${exam.timeLimitMinutes}';
    _count.text = '${exam.questionCount}';
    _passing.text = '${exam.passingPercent}';
    _partialCredit = exam.partialCredit;
  }

  @override
  void dispose() {
    for (final c in [_goal, _minutes, _count, _passing]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dayOf(ref.read(clockProvider)());
    final date = await showDatePicker(
      context: context,
      initialDate: switch (_examDate) {
        final d? when !d.isBefore(today) => d,
        _ => today,
      },
      firstDate: today,
      lastDate: DateTime(today.year + 3),
    );
    if (date != null && mounted) setState(() => _examDate = date);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final exam = ExamFormat(
      timeLimitMinutes: int.parse(_minutes.text),
      questionCount: int.parse(_count.text),
      passingPercent: int.parse(_passing.text),
      passingIsEstimate: _set.exam.passingIsEstimate,
      partialCredit: _partialCredit,
    );
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final saved = await saveWithFeedback(
      messenger,
      () => ref
          .read(libraryProvider.notifier)
          .setOptions(
            _set.id,
            SetOptions(
              examDate: _examDate,
              dailyGoal: int.tryParse(_goal.text),
              exam: _sameFormat(exam, _set.exam) ? null : exam,
            ),
          ),
    );
    if (saved && mounted) navigator.pop();
  }

  static bool _sameFormat(ExamFormat a, ExamFormat b) =>
      a.timeLimitMinutes == b.timeLimitMinutes &&
      a.questionCount == b.questionCount &&
      a.passingPercent == b.passingPercent &&
      a.partialCredit == b.partialCredit;

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(_set.title, style: Theme.of(context).textTheme.titleLarge),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('試験日'),
          subtitle: Text(
            _examDate == null
                ? '未設定'
                : '${_examDate!.year}年 ${formatDate(_examDate!)}',
          ),
          trailing: _examDate == null
              ? null
              : IconButton(
                  tooltip: '試験日を消す',
                  onPressed: () => setState(() => _examDate = null),
                  icon: const Icon(Icons.clear),
                ),
          onTap: _pickDate,
        ),
        _NumberField(
          controller: _goal,
          label: '1日の目標（問）',
          helper: '空欄にすると、試験日までに全問が身につくように計算します',
          max: 999,
          optional: true,
        ),
        const SectionTitle('模試'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: _NumberField(
                controller: _minutes,
                label: '制限時間（分）',
                max: 600,
              ),
            ),
            Expanded(
              child: _NumberField(
                controller: _count,
                label: '問題数',
                helper: '全${_set.questions.length}問',
                max: 9999,
              ),
            ),
          ],
        ),
        _NumberField(
          controller: _passing,
          label: '合格ライン（%）',
          helper: _set.exam.passingIsEstimate ? '公表されていないため目安です' : null,
          max: 100,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('複数選択に部分点をつける'),
          subtitle: const Text('オフのときは、完全に一致した場合だけ正解'),
          value: _partialCredit,
          onChanged: (on) => setState(() => _partialCredit = on),
        ),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _fill(_set.exam)),
                child: const Text('模試を元に戻す'),
              ),
            ),
            Expanded(
              child: FilledButton(onPressed: _save, child: const Text('保存')),
            ),
          ],
        ),
      ],
    ),
  );
}

class _NumberField extends StatelessWidget {
  const new({
    required this.controller,
    required this.label,
    required this.max,
    this.helper,
    this.optional = false,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final int max;
  final bool optional;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 2,
    ),
    validator: (text) {
      if (optional && text!.isEmpty) return null;
      final value = int.tryParse(text!);
      return value == null || value < 1 || value > max ? '1〜$maxで入力' : null;
    },
  );
}
