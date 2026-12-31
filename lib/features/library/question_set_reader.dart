import 'dart:convert';
import 'dart:typed_data';

import 'package:kentei_study/features/library/csv.dart';
import 'package:kentei_study/features/library/question_set.dart';

/// Everything found wrong in a file, worded for the person who wrote it.
class QuestionSetException implements Exception {
  const new(this.problems);

  final List<String> problems;

  @override
  String toString() => problems.join('\n');
}

const _maxChoices = 10;

/// The ID becomes part of a file name.
final _setIdPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');

String decodeText(Uint8List bytes) {
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    throw const QuestionSetException([
      '文字コードがUTF-8ではありません。Excelでは「CSV UTF-8（コンマ区切り）」で保存してください。',
    ]);
  }
}

QuestionSet readJsonSet(String source) {
  final Object? json;
  try {
    json = jsonDecode(source);
  } on FormatException catch (e) {
    throw QuestionSetException(['JSONとして読めません: ${e.message}']);
  }
  if (json is! Map<String, dynamic> || json['format'] != questionSetFormat) {
    throw const QuestionSetException([
      '問題セットのファイルではありません（"format": "$questionSetFormat" がありません）。',
    ]);
  }
  final version = json['formatVersion'];
  if (version != questionSetFormatVersion) {
    throw QuestionSetException(['対応していない形式の版です: $version']);
  }

  final problems = <String>[];
  final root = _Fields(json, '全体', problems);
  final id = root.text('id', required: true);
  if (id.isNotEmpty && !_setIdPattern.hasMatch(id)) {
    problems.add('全体: id は半角の英小文字・数字・-・_ で64文字までにしてください。');
  }
  final genres = [
    for (final (i, g) in root.objects('genres').indexed)
      _genre(_Fields(g, 'genres の${i + 1}番目', problems)),
  ];
  final questions = [
    for (final (i, q) in root.objects('questions').indexed)
      _question(q, i, problems),
  ].nonNulls.toList();
  return _build(
    id: id,
    title: root.text('title', required: true),
    description: root.text('description'),
    version: root.text('version'),
    exam: _exam(_Fields(root.object('exam'), 'exam', problems)),
    genres: genres,
    questions: questions,
    problems: problems,
  );
}

/// A CSV file has questions only; the exam settings are made in the app.
QuestionSet readCsvSet(
  String source, {
  required String id,
  required String title,
  ExamFormat exam = const ExamFormat(),
}) {
  final List<List<String>> rows;
  try {
    rows = parseCsv(source);
  } on FormatException catch (e) {
    throw QuestionSetException(['CSVとして読めません: ${e.message}']);
  }
  if (rows.isEmpty) throw const QuestionSetException(['中身が空です。']);

  final header = [for (final h in rows.first) h.trim()];
  final missing = [
    for (final name in ['id', 'genre', 'text', 'choice1', 'choice2', 'answers'])
      if (!header.contains(name)) name,
  ];
  if (missing.isNotEmpty) {
    throw QuestionSetException(['1行目に列名がありません: ${missing.join('、')}']);
  }

  final problems = <String>[];
  final questions = <Question?>[];
  for (final (i, row) in rows.skip(1).indexed) {
    String cell(String name) {
      final column = header.indexOf(name);
      return column >= 0 && column < row.length ? row[column].trim() : '';
    }

    final answers = [
      for (final part in cell('answers').split(RegExp('[,、;/ ]+')))
        if (part.isNotEmpty) int.tryParse(part) ?? part,
    ];
    bool? flag(String name) => switch (cell(name).toLowerCase()) {
      '' => null,
      '1' || 'true' || 'yes' => true,
      '0' || 'false' || 'no' => false,
      final other => () {
        problems.add('${i + 2}行目: $name は true か false にしてください（$other）。');
        return null;
      }(),
    };
    // A gap would silently move the numbers that `answers` refers to.
    final last = [
      for (var n = 1; n <= _maxChoices; n++)
        if (cell('choice$n').isNotEmpty) n,
    ].lastOrNull;
    questions.add(
      _question(
        {
          'id': cell('id'),
          'genre': cell('genre'),
          'text': cell('text'),
          'choices': [
            for (var n = 1; n <= (last ?? 0); n++)
              {'text': cell('choice$n'), 'explanation': cell('explanation$n')},
          ],
          'answers': answers,
          'multiple': ?flag('multiple'),
          'explanation': cell('explanation'),
          'source': cell('source'),
          if (cell('image').isNotEmpty) 'image': cell('image'),
          'shuffleChoices': ?flag('shuffleChoices'),
        },
        i,
        problems,
        place: '${i + 2}行目',
      ),
    );
  }
  return _build(
    id: id,
    title: title,
    description: '',
    version: '',
    exam: exam,
    genres: const [],
    questions: questions.nonNulls.toList(),
    problems: problems,
  );
}

QuestionSet _build({
  required String id,
  required String title,
  required String description,
  required String version,
  required ExamFormat exam,
  required List<Genre> genres,
  required List<Question> questions,
  required List<String> problems,
}) {
  final ids = <String>{};
  for (final q in questions) {
    if (!ids.add(q.id)) problems.add('問題 ${q.id}: 同じ id の問題が複数あります。');
  }
  if (questions.isEmpty && problems.isEmpty) problems.add('問題が1つもありません。');
  final genreNames = <String>{};
  for (final g in genres) {
    if (!genreNames.add(g.name)) {
      problems.add('ジャンル「${g.name}」が複数あります。');
    }
  }
  if (problems.isNotEmpty) throw QuestionSetException(problems);

  final used = {for (final q in questions) q.genre};
  return QuestionSet(
    id: id,
    title: title,
    description: description,
    version: version,
    exam: exam,
    genres: [
      for (final g in genres)
        if (used.contains(g.name)) g,
      for (final name in used)
        if (!genreNames.contains(name)) Genre(name: name),
    ],
    questions: questions,
  );
}

Genre _genre(_Fields f) => Genre(
  name: f.text('name', required: true),
  examCount: f.integer('examCount', min: 0),
);

ExamFormat _exam(_Fields f) {
  const defaults = ExamFormat();
  final scoring = f.text('scoring');
  if (!const {'', 'exact', 'partial'}.contains(scoring)) {
    f.problem('scoring は exact か partial にしてください。');
  }
  return ExamFormat(
    timeLimitMinutes:
        f.integer('timeLimitMinutes', min: 1, max: 600) ??
        defaults.timeLimitMinutes,
    questionCount: f.integer('questionCount', min: 1) ?? defaults.questionCount,
    passingPercent:
        f.integer('passingPercent', min: 1, max: 100) ??
        defaults.passingPercent,
    passingIsEstimate: f.flag('passingIsEstimate') ?? false,
    partialCredit: scoring == 'partial',
  );
}

Question? _question(
  Map<String, dynamic> json,
  int index,
  List<String> problems, {
  String? place,
}) {
  final before = problems.length;
  final rawId = json['id'];
  final f = _Fields(
    json,
    rawId is String && rawId.isNotEmpty
        ? '${place == null ? '' : '$place '}問題 $rawId'
        : place ?? '${index + 1}番目の問題',
    problems,
  );
  final id = f.text('id', required: true);
  final genre = f.text('genre', required: true);
  final text = f.text('text', required: true);

  final choices = <Choice>[];
  for (final (i, c) in f.list('choices').indexed) {
    final choice = switch (c) {
      final String text => Choice(text: text.trim()),
      {'text': final String text} => Choice(
        text: text.trim(),
        explanation: switch (c['explanation']) {
          final String e => e.trim(),
          _ => '',
        },
      ),
      _ => const Choice(text: ''),
    };
    if (choice.text.isEmpty) f.problem('選択肢${i + 1}が空です。');
    choices.add(choice);
  }
  if (choices.length < 2 || choices.length > _maxChoices) {
    f.problem('選択肢は2〜$_maxChoices個にしてください。');
  } else if ({for (final c in choices) c.text}.length < choices.length) {
    f.problem('同じ文の選択肢があります。');
  }

  final answers = <int>{};
  for (final a in f.list('answers')) {
    if (a is! int || a < 1 || a > choices.length) {
      f.problem('answers は選択肢の番号（1から）で書いてください（$a）。');
    } else {
      answers.add(a - 1);
    }
  }
  if (answers.isEmpty && problems.length == before) f.problem('正解がありません。');
  final multiple = f.flag('multiple') ?? answers.length > 1;
  if (!multiple && answers.length > 1) {
    f.problem('正解が複数あるのに multiple が false です。');
  }

  final question = Question(
    id: id,
    genre: genre,
    text: text,
    choices: choices,
    answers: answers,
    multiple: multiple,
    explanation: f.text('explanation'),
    source: f.text('source'),
    image: f.image('image'),
    shuffleChoices: f.flag('shuffleChoices') ?? true,
  );
  return problems.length == before ? question : null;
}

/// Typed access to a JSON object that records problems instead of throwing.
class _Fields {
  new(this._json, this._place, this._problems);

  final Map<String, dynamic> _json;
  final String _place;
  final List<String> _problems;

  void problem(String message) => _problems.add('$_place: $message');

  String text(String key, {bool required = false}) {
    final value = _json[key];
    if (value is String && (value.trim().isNotEmpty || !required)) {
      return value.trim();
    }
    if (value != null && value is! String) {
      problem('$key は文字列にしてください。');
    } else if (required) {
      problem('$key がありません。');
    }
    return '';
  }

  int? integer(String key, {required int min, int max = 9999}) {
    final value = _json[key];
    if (value == null) return null;
    if (value is int && value >= min && value <= max) return value;
    problem('$key は$min〜$maxの整数にしてください。');
    return null;
  }

  bool? flag(String key) {
    final value = _json[key];
    if (value is bool?) return value;
    problem('$key は true か false にしてください。');
    return null;
  }

  List<Object?> list(String key) {
    final value = _json[key];
    if (value is List) return value;
    problem('$key の一覧がありません。');
    return const [];
  }

  /// A missing list is fine here; the caller checks what must not be empty.
  List<Map<String, dynamic>> objects(String key) {
    final value = _json[key];
    if (value == null) return const [];
    if (value is List && value.every((e) => e is Map<String, dynamic>)) {
      return value.cast();
    }
    problem('$key はオブジェクトの一覧にしてください。');
    return const [];
  }

  Map<String, dynamic> object(String key) {
    final value = _json[key];
    if (value is Map<String, dynamic>) return value;
    if (value != null) problem('$key はオブジェクトにしてください。');
    return const {};
  }

  /// Base64, with or without the `data:image/png;base64,` prefix.
  Uint8List? image(String key) {
    final value = text(key);
    if (value.isEmpty) return null;
    try {
      return base64Decode(
        base64.normalize(value.substring(value.indexOf(',') + 1)),
      );
    } on FormatException {
      problem('$key はBase64の画像にしてください。');
      return null;
    }
  }
}
