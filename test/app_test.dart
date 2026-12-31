import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kentei_study/app.dart';
import 'package:kentei_study/features/library/question_set.dart';
import 'package:kentei_study/features/library/set_file_picker.dart';
import 'package:kentei_study/features/library/set_options.dart';
import 'package:kentei_study/features/stats/trend_chart.dart';
import 'package:kentei_study/features/study/history.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  late DateTime now;
  late MemoryStore store;
  PickedFile? picked;

  setUp(() {
    now = DateTime(2026, 12, 31, 9);
    store = MemoryStore();
    picked = null;
  });

  PickedFile file(String name, String text) =>
      (name: name, bytes: Uint8List.fromList(utf8.encode(text)));

  void install(QuestionSet set) =>
      store.documents['set_${set.id}.json'] = jsonEncode(set.toJson());

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        retry: (_, _) => null,
        overrides: testOverrides(
          clock: () => now,
          store: store,
          pick: () async => picked,
        ),
        child: const KenteiStudyApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  History history([String id = 'test']) =>
      History.decode(store.documents['history_$id.jsonl'] ?? '');

  final twoQuestions = questionSet([question('1'), question('2')]);

  testWidgets('importing a file makes its set the current one', (tester) async {
    await pumpApp(tester);
    await tapText(tester, '問題セットを取り込む');
    picked = file('x.json', jsonEncode(twoQuestions.toJson()));
    await tapText(tester, 'ファイルから取り込む');
    expect(find.text('テスト検定'), findsOneWidget);
    expect(store.documents.keys, contains('set_test.json'));

    await tapText(tester, '練習');
    expect(find.text('全2問中 0問'), findsOneWidget);
  });

  testWidgets('a broken file is refused with the reasons', (tester) async {
    await pumpApp(tester);
    await tapText(tester, '問題セット');
    picked = file('x.csv', 'id,genre\n1,a');
    await tapText(tester, 'ファイルから取り込む');
    expect(find.text('取り込めませんでした'), findsOneWidget);
    expect(find.textContaining('choice1'), findsOneWidget);
    expect(store.documents, isEmpty);
  });

  testWidgets('a CSV file can update an existing set', (tester) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '問題セット');
    picked = file(
      'x.csv',
      'id,genre,text,choice1,choice2,answers\n1,A,新しい文,a,b,1',
    );
    await tapText(tester, 'ファイルから取り込む');
    await tapText(tester, '新しいセット');
    await tapText(tester, '「テスト検定」を更新');
    await tapText(tester, '取り込む');
    expect(find.textContaining('追加 0問、削除 1問'), findsOneWidget);
    await tapText(tester, '更新する');
    expect(store.documents['set_test.json'], contains('新しい文'));
    expect(store.documents.keys.where((k) => k.startsWith('set_')).length, 1);
  });

  testWidgets('practice explains, records and repeats mistakes', (
    tester,
  ) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '全問から');
    await tapText(tester, '誤り1');
    await tapText(tester, '回答する');
    expect(find.text('不正解です'), findsOneWidget);
    expect(find.text('正しい理由'), findsOneWidget);
    await tapText(tester, '次へ');
    await tapText(tester, '正しい');
    await tapText(tester, '自信なし');
    await tapText(tester, '回答する');
    expect(find.text('正解です'), findsOneWidget);
    await tapText(tester, '結果を見る');
    expect(find.text('50%'), findsOneWidget);
    expect(history().attempts.map((a) => a.unsure), [false, true]);

    await tapText(tester, '間違えた1問をもう一度');
    expect(find.text('1 / 1問'), findsOneWidget);
  });

  testWidgets('an answer that could not be saved is not shown as given', (
    tester,
  ) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '全問から');
    await tapText(tester, '正しい');
    store.failWrites = true;
    await tapText(tester, '回答する');
    expect(find.text('保存できませんでした'), findsOneWidget);
    expect(find.text('回答する'), findsOneWidget);
    store.failWrites = false;
    await tapText(tester, '回答する');
    expect(find.text('正解です'), findsOneWidget);
  });

  testWidgets('checkboxes are used for several answers', (tester) async {
    install(
      questionSet([
        question('1', answers: {0, 1}),
      ]),
    );
    await pumpApp(tester);
    await tapText(tester, '全問から');
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    await tapText(tester, '正しい');
    await tapText(tester, '誤り1');
    await tapText(tester, '回答する');
    expect(find.text('正解です'), findsOneWidget);
  });

  testWidgets('an exam can be left, resumed after a restart and graded', (
    tester,
  ) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '模試');
    await tapText(tester, '模試を始める');
    expect(find.text('残り 20:00'), findsOneWidget);
    now = now.add(const Duration(minutes: 3));
    await tapText(tester, '正しい');
    await tester.tap(find.byTooltip('中断する'));
    await tester.pumpAndSettle();
    expect(find.textContaining('残り 17:00'), findsOneWidget);

    now = now.add(const Duration(hours: 5));
    await pumpApp(tester);
    await tapText(tester, '模試');
    expect(find.text('残り 17:00'), findsOneWidget);
    await tapText(tester, '続きから再開');
    await tester.tap(find.byTooltip('次の問題'));
    await tester.pumpAndSettle();
    await tapText(tester, '自信なし・見直す');
    await tapText(tester, '終了');
    expect(find.textContaining('未解答が1問'), findsOneWidget);
    await tapText(tester, '終了して採点');
    expect(find.text('50%'), findsWidgets);
    expect(history().exams.single.elapsed, const Duration(minutes: 3));
    expect(store.documents.keys, isNot(contains('exam_test.json')));

    await tapText(tester, '自信なし 1');
    await tester.scrollUntilVisible(
      find.text('A・未回答・自信なし'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('A・未回答・自信なし'));
    await tester.pumpAndSettle();
    expect(find.text('2問目の振り返り'), findsOneWidget);
    expect(find.text('正しい理由'), findsOneWidget);
  });

  testWidgets('running out of time grades the exam, even under a dialog', (
    tester,
  ) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '模試');
    await tapText(tester, '模試を始める');
    now = now.add(const Duration(minutes: 10));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('残り10分です'), findsOneWidget);
    await tapText(tester, '終了');
    expect(find.text('終了して採点'), findsOneWidget);
    now = now.add(const Duration(minutes: 10));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('模試の結果'), findsOneWidget);
    expect(find.textContaining('時間切れ'), findsOneWidget);
    expect(find.text('終了して採点'), findsNothing);
    expect(history().exams.single.timedOut, isTrue);
  });

  testWidgets('the clock stands still while the app is hidden', (tester) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '模試');
    await tapText(tester, '模試を始める');
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    now = now.add(const Duration(hours: 1));
    [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();
    expect(find.text('残り 20:00'), findsOneWidget);
  });

  testWidgets('an exam already recorded is not offered again', (tester) async {
    install(twoQuestions);
    await pumpApp(tester);
    await tapText(tester, '模試');
    await tapText(tester, '模試を始める');
    final paused = store.documents['exam_test.json']!;
    await tapText(tester, '終了');
    await tapText(tester, '終了して採点');
    store.documents['exam_test.json'] = paused;
    await pumpApp(tester);
    await tapText(tester, '模試');
    expect(find.text('中断中の模試'), findsNothing);
    expect(find.textContaining('2問中 0問正解'), findsOneWidget);
  });

  testWidgets('the exam date sets a daily goal', (tester) async {
    install(twoQuestions);
    store.documents['settings.json'] = jsonEncode({
      'options': {'test': SetOptions(examDate: DateTime(2027, 1, 2)).toJson()},
    });
    await pumpApp(tester);
    expect(find.text('試験まであと2日'), findsOneWidget);
    expect(find.text('今日の目標 0 / 2問'), findsOneWidget);
  });

  testWidgets('sets can be switched, and settings change the exam', (
    tester,
  ) async {
    install(twoQuestions);
    install(questionSet([question('9')], id: 'other', title: '別の検定'));
    await pumpApp(tester);
    await tester.tap(find.byTooltip('検定を切り替える'));
    await tester.pumpAndSettle();
    await tapText(tester, '別の検定');
    expect(find.text('全1問中 0問'), findsOneWidget);

    await tapText(tester, '模試');
    await tapText(tester, '設定');
    await tester.enterText(find.widgetWithText(TextFormField, '制限時間（分）'), '7');
    await tapText(tester, '保存');
    expect(find.text('1問・7分'), findsOneWidget);
  });

  testWidgets('statistics fit a small screen with large text', (tester) async {
    install(twoQuestions);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    store.documents['history_test.jsonl'] = encodeAttempt(
      Attempt(questionId: '1', at: now, selected: const {0}, correct: true),
    );
    await pumpApp(tester);
    await tapText(tester, '成績');
    expect(find.textContaining('合格ライン以上'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('模試を受けると、ここに推移が表示されます。'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
  });

  testWidgets('the trend chart has room and shows the tapped point', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TrendChart(
            values: [0.25, null, 0.75],
            labels: ['a', 'b', 'c'],
            mark: 0.7,
          ),
        ),
      ),
    );
    final plot = find.descendant(
      of: find.byType(TrendChart),
      matching: find.byType(CustomPaint),
    );
    expect(tester.getSize(plot).height, chartHeight);
    expect(find.textContaining('75%'), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(plot) + const Offset(45, 80));
    await tester.pump();
    expect(find.textContaining('25%'), findsOneWidget);
  });

  testWidgets('unreadable data is reported, not overwritten', (tester) async {
    store.documents['settings.json'] = '{';
    await pumpApp(tester);
    expect(find.textContaining('読み込めませんでした'), findsOneWidget);
    expect(store.documents['settings.json'], '{');
  });
}
