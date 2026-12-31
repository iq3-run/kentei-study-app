import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/core/ui.dart';
import 'package:kentei_study/features/exam/exam_tab.dart';
import 'package:kentei_study/features/library/library_controller.dart';
import 'package:kentei_study/features/library/library_tab.dart';
import 'package:kentei_study/features/practice/practice_tab.dart';
import 'package:kentei_study/features/stats/stats_tab.dart';
import 'package:kentei_study/features/study/study_state.dart';
import 'package:material_ui/material_ui.dart';

const _libraryTab = 3;

class HomeScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: _tab == _libraryTab ? const Text('問題セット') : const _SetSwitcher(),
    ),
    body: _tab == _libraryTab
        ? const LibraryTab()
        : AsyncBody(
            value: ref.watch(studyProvider),
            builder: (study) => switch ((study, _tab)) {
              (null, _) => _NoSets(
                onOpenLibrary: () => setState(() => _tab = _libraryTab),
              ),
              (final study?, 0) => PracticeTab(study),
              (final study?, 1) => ExamTab(study),
              (final study?, _) => StatsTab(study),
            },
          ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (tab) => setState(() => _tab = tab),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.edit_outlined), label: '練習'),
        NavigationDestination(icon: Icon(Icons.timer_outlined), label: '模試'),
        NavigationDestination(icon: Icon(Icons.insights), label: '成績'),
        NavigationDestination(
          icon: Icon(Icons.library_books_outlined),
          label: '問題セット',
        ),
      ],
    ),
  );
}

class _SetSwitcher extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).value;
    final current = library?.current;
    if (library == null || current == null) return const Text('検定学習帖');
    final title = Text(current.title, overflow: TextOverflow.ellipsis);
    if (library.sets.length == 1) return title;
    return PopupMenuButton<String>(
      tooltip: '検定を切り替える',
      initialValue: current.id,
      position: PopupMenuPosition.under,
      onSelected: (id) => saveWithFeedback(
        ScaffoldMessenger.of(context),
        () => ref.read(libraryProvider.notifier).select(id),
      ),
      itemBuilder: (context) => [
        for (final s in library.sets)
          PopupMenuItem(value: s.id, child: Text(s.title)),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: title),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    );
  }
}

class _NoSets extends StatelessWidget {
  const new({required this.onOpenLibrary});

  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'まだ問題セットがありません。\nファイル（JSONかCSV）を取り込むと始められます。',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onOpenLibrary,
            child: const Text('問題セットを取り込む'),
          ),
        ],
      ),
    ),
  );
}
