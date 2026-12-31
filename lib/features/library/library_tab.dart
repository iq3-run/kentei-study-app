import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/clock.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/exam/ongoing_exam_controller.dart';
import 'package:kentei_study/features/library/library_controller.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/question_set_reader.dart';
import 'package:kentei_study/features/library/set_file_picker.dart';
import 'package:kentei_study/features/library/set_options_sheet.dart';
import 'package:material_ui/material_ui.dart';

class LibraryTab extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends ConsumerState<LibraryTab> {
  bool _importing = false;

  Future<void> _import(Library library) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _importing = true);
    try {
      final file = await ref.read(setFilePickerProvider)();
      if (file == null || !mounted) return;
      final source = decodeText(file.bytes);
      final set = file.name.toLowerCase().endsWith('.csv')
          ? await _readCsv(library, file.name, source)
          : readJsonSet(source);
      if (set == null || !mounted) return;
      if (!await _confirmReplacing(library.find(set.id), set)) return;
      await saveWithFeedback(
        messenger,
        () => ref.read(libraryProvider.notifier).put(set),
        message: '「${set.title}」を取り込みました（${set.questions.length}問）',
      );
    } on QuestionSetException catch (e) {
      if (mounted) await _showProblems(e.problems);
    } on Object catch (e) {
      debugPrint('Importing failed: $e');
      messenger.showSnackBar(const SnackBar(content: Text('ファイルを読めませんでした')));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Null if the user cancels.
  Future<QuestionSet?> _readCsv(
    Library library,
    String fileName,
    String source,
  ) async {
    final newId = 'csv-${ref.read(clockProvider)().millisecondsSinceEpoch}';
    final title = fileName.substring(0, fileName.length - '.csv'.length);
    // Checked first, so that problems show before any question is asked.
    final asNew = readCsvSet(source, id: newId, title: title);
    final target = await showDialog<({QuestionSet? replaced, String title})>(
      context: context,
      builder: (_) => _CsvTargetDialog(sets: library.sets, title: title),
    );
    if (target == null) return null;
    final replaced = target.replaced;
    return QuestionSet(
      id: replaced?.id ?? newId,
      title: replaced?.title ?? target.title,
      description: replaced?.description ?? '',
      exam: replaced?.exam ?? asNew.exam,
      genres: [
        for (final g in asNew.genres)
          replaced?.genres.where((r) => r.name == g.name).firstOrNull ?? g,
      ],
      questions: asNew.questions,
    );
  }

  Future<bool> _confirmReplacing(QuestionSet? old, QuestionSet set) async {
    if (old == null) return true;
    final paused = await ref.read(ongoingExamProvider(old.id).future) != null;
    if (!mounted) return false;
    final added = set.questions.where((q) => !old.byId.containsKey(q.id));
    final removed = old.questions.where((q) => !set.byId.containsKey(q.id));
    return await confirm(
      context,
      title: '「${old.title}」を更新しますか？',
      message: [
        '${old.questions.length}問 → ${set.questions.length}問',
        '追加 ${added.length}問、削除 ${removed.length}問',
        '回答の記録は、問題のidが同じものに引き継がれます。',
        if (paused) '中断中の模試は破棄されます。',
      ].join('\n'),
      action: '更新する',
    );
  }

  Future<void> _showProblems(List<String> problems) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('取り込めませんでした'),
      content: SingleChildScrollView(
        child: SelectableText(
          [
            ...problems.take(20),
            if (problems.length > 20) 'ほか${problems.length - 20}件',
          ].join('\n'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('閉じる'),
        ),
      ],
    ),
  );

  Future<void> _remove(QuestionSet set) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await confirm(
      context,
      title: '問題セットを削除しますか？',
      message:
          '「${set.title}」の問題と、中断中の模試を消します。'
          '回答の記録は残り、同じセットを取り込むと続きから学べます。',
      action: '削除する',
    );
    if (!confirmed) return;
    await saveWithFeedback(
      messenger,
      () => ref.read(libraryProvider.notifier).remove(set.id),
      message: '「${set.title}」を削除しました',
    );
  }

  @override
  Widget build(BuildContext context) => AsyncBody(
    value: ref.watch(libraryProvider),
    builder: (library) => ContentList(
      children: [
        for (final set in library.sets)
          _SetCard(
            set: set,
            current: set.id == library.current?.id,
            onSelect: () => saveWithFeedback(
              ScaffoldMessenger.of(context),
              () => ref.read(libraryProvider.notifier).select(set.id),
            ),
            onRemove: () => _remove(set),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _importing ? null : () => _import(library),
          icon: const Icon(Icons.file_open_outlined),
          label: const Text('ファイルから取り込む'),
        ),
        const SizedBox(height: 8),
        const Text(
          'JSONまたはCSV（UTF-8）のファイルを選べます。'
          '市販の問題集や過去問を取り込む場合は、個人で使う範囲にとどめてください。',
        ),
      ],
    ),
  );
}

enum _SetAction { options, remove }

class _SetCard extends StatelessWidget {
  const new({
    required this.set,
    required this.current,
    required this.onSelect,
    required this.onRemove,
  });

  final QuestionSet set;
  final bool current;
  final VoidCallback onSelect;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      selected: current,
      leading: Icon(
        current ? Icons.check_circle : Icons.circle_outlined,
        semanticLabel: current ? '使用中' : null,
      ),
      title: Text(set.title),
      subtitle: Text(
        [
          [
            '${set.questions.length}問',
            '${set.genres.length}ジャンル',
            if (set.version.isNotEmpty) '版 ${set.version}',
          ].join('・'),
          if (set.description.isNotEmpty) set.description,
        ].join('\n'),
      ),
      trailing: PopupMenuButton<_SetAction>(
        onSelected: (action) => switch (action) {
          _SetAction.options => showSetOptions(context, set.id),
          _SetAction.remove => onRemove(),
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: _SetAction.options, child: Text('試験日・模試の設定')),
          PopupMenuItem(value: _SetAction.remove, child: Text('削除')),
        ],
      ),
      onTap: onSelect,
    ),
  );
}

class _CsvTargetDialog extends StatefulWidget {
  const new({required this.sets, required this.title});

  final List<QuestionSet> sets;
  final String title;

  @override
  State<_CsvTargetDialog> createState() => _CsvTargetDialogState();
}

class _CsvTargetDialogState extends State<_CsvTargetDialog> {
  late final _title = TextEditingController(text: widget.title);
  QuestionSet? _replaced;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('CSVの取り込み先'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        DropdownButtonFormField<QuestionSet?>(
          initialValue: _replaced,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '取り込み先'),
          items: [
            const DropdownMenuItem(child: Text('新しいセット')),
            for (final s in widget.sets)
              DropdownMenuItem(
                value: s,
                child: Text('「${s.title}」を更新', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (s) => setState(() => _replaced = s),
        ),
        if (_replaced == null)
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'セットの名前'),
            onChanged: (_) => setState(() {}),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('やめる'),
      ),
      TextButton(
        onPressed: _replaced == null && _title.text.trim().isEmpty
            ? null
            : () =>
                  Navigator.of(context)
                      .pop((replaced: _replaced, title: _title.text.trim())),
        child: const Text('取り込む'),
      ),
    ],
  );
}
