import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/questions/markup_text.dart';
import 'package:material_ui/material_ui.dart';

/// The question and its choices, to be answered.
class QuestionForm extends StatelessWidget {
  const new({
    required this.question,
    required this.order,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Question question;

  /// Indices into the choices, in the order to show them.
  final List<int> order;
  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _QuestionText(question),
      const SizedBox(height: 16),
      Text(
        question.multiple ? '当てはまるものをすべて選んでください' : '1つ選んでください',
        style: Theme.of(context).textTheme.labelLarge,
      ),
      const SizedBox(height: 4),
      if (question.multiple)
        for (final i in order)
          Card(
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              value: selected.contains(i),
              title: MarkupText(question.choices[i].text),
              onChanged: (on) => onChanged(
                on! ? {...selected, i} : ({...selected}..remove(i)),
              ),
            ),
          )
      else
        RadioGroup<int>(
          groupValue: selected.firstOrNull,
          onChanged: (i) => onChanged({i!}),
          child: Column(
            children: [
              for (final i in order)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: RadioListTile<int>(
                    value: i,
                    title: MarkupText(question.choices[i].text),
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

/// The question with the right answer, the given one and the explanations.
class QuestionReview extends StatelessWidget {
  const new({
    required this.question,
    required this.selected,
    this.order,
    this.unsure = false,
    super.key,
  });

  final Question question;

  /// Empty if the question was left unanswered.
  final Set<int> selected;

  /// Defaults to the order in the question set.
  final List<int>? order;
  final bool unsure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QuestionText(question),
        const SizedBox(height: 16),
        if (selected.isEmpty) const Text('未回答'),
        if (unsure) const Text('「自信なし」の印をつけた問題'),
        for (final i
            in order ?? List.generate(question.choices.length, (i) => i))
          _ReviewedChoice(
            choice: question.choices[i],
            right: question.answers.contains(i),
            chosen: selected.contains(i),
          ),
        if (question.explanation.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('解説', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          MarkupText(question.explanation),
        ],
        if (question.source.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('参考: ${question.source}', style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }
}

class _ReviewedChoice extends StatelessWidget {
  const new({required this.choice, required this.right, required this.chosen});

  final Choice choice;
  final bool right;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (background, foreground) = switch ((right, chosen)) {
      (true, _) => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      (false, true) => (scheme.errorContainer, scheme.onErrorContainer),
      _ => (scheme.surfaceContainer, scheme.onSurface),
    };
    final label = [if (right) '正解', if (chosen) 'あなたの回答'].join('・');
    return Card(
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(
              right
                  ? Icons.check_circle
                  : chosen
                  ? Icons.cancel
                  : Icons.circle_outlined,
              color: foreground,
            ),
            Expanded(
              child: DefaultTextStyle.merge(
                style: TextStyle(color: foreground),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    if (label.isNotEmpty)
                      Text(
                        label,
                        style: theme.textTheme.labelMedium!.copyWith(
                          color: foreground,
                        ),
                      ),
                    MarkupText(
                      choice.text,
                      style: theme.textTheme.bodyLarge!.copyWith(
                        color: foreground,
                      ),
                    ),
                    if (choice.explanation.isNotEmpty)
                      MarkupText(
                        choice.explanation,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: foreground,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionText extends StatelessWidget {
  const new(this.question);

  final Question question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          question.genre,
          style: theme.textTheme.labelLarge!.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 8),
        MarkupText(question.text, style: theme.textTheme.titleMedium),
        if (question.image case final image?) ...[
          const SizedBox(height: 12),
          Image.memory(
            image,
            errorBuilder: (_, _, _) => const Text('画像を表示できません'),
          ),
        ],
      ],
    );
  }
}
