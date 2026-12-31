import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kentei_study/features/library/csv.dart';
import 'package:kentei_study/features/library/question_set_reader.dart';

void main() {
  Map<String, dynamic> sample() =>
      jsonDecode(File('docs/sample.json').readAsStringSync())
          as Map<String, dynamic>;

  List<String> problemsOf(Object json) {
    try {
      readJsonSet(jsonEncode(json));
    } on QuestionSetException catch (e) {
      return e.problems;
    }
    return const [];
  }

  test('the JSON sample is valid and survives being saved', () {
    final set = readJsonSet(File('docs/sample.json').readAsStringSync());
    expect(set.questions, hasLength(3));
    expect(set.questions[0].multiple, isFalse);
    expect(set.questions[1].multiple, isTrue);
    expect(set.questions[1].answers, {0, 2});
    expect(set.exam.partialCredit, isTrue);

    final saved = jsonEncode(set.toJson());
    expect(jsonEncode(readJsonSet(saved).toJson()), saved);
  });

  test('the CSV sample is valid', () {
    final set = readCsvSet(
      decodeText(File('docs/sample.csv').readAsBytesSync()),
      id: 'csv-1',
      title: '地理',
    );
    expect(set.questions, hasLength(2));
    expect(set.questions[1].answers, {0, 2});
    expect(set.questions[1].multiple, isTrue);
    expect(set.questions[0].choices[1].explanation, contains('3193'));
  });

  test('every problem is reported with its place', () {
    final json = sample();
    final questions = (json['questions'] as List).cast<Map<String, dynamic>>();
    questions[0]['answers'] = [5];
    questions[1]['id'] = 'calc-1';
    questions[2].remove('genre');
    json['id'] = '../x';
    final problems = problemsOf(json).join('\n');
    expect(problems, contains('問題 calc-1: answers'));
    expect(problems, contains('問題 code-1: genre がありません'));
    expect(problems, contains('id は半角'));
  });

  test('duplicate question ids are refused', () {
    final json = sample();
    final questions = (json['questions'] as List).cast<Map<String, dynamic>>();
    questions[1]['id'] = 'calc-1';
    expect(problemsOf(json), ['問題 calc-1: 同じ id の問題が複数あります。']);
  });

  test('malformed values are problems, not crashes', () {
    for (final change in <void Function(Map<String, dynamic>)>[
      (j) => j['questions'] = 'x',
      (j) => j['questions'] = [1],
      (j) => j['exam'] = <Object>[],
      (j) => j['genres'] = [<String, Object>{}],
      (j) => j['formatVersion'] = 2,
      (j) => j['title'] = 3,
      (j) => j['questions'] = <Object>[],
      (j) => ((j['questions'] as List).first as Map)['choices'] = [1, null],
      (j) => ((j['questions'] as List).first as Map)['answers'] = ['1'],
      (j) => ((j['questions'] as List).first as Map)['image'] = '***',
    ]) {
      final json = sample();
      change(json);
      expect(problemsOf(json), isNotEmpty);
    }
    expect(() => readJsonSet('{'), throwsA(isA<QuestionSetException>()));
    expect(() => readJsonSet('[]'), throwsA(isA<QuestionSetException>()));
  });

  test('a gap between CSV choices is refused', () {
    expect(
      () => readCsvSet(
        'id,genre,text,choice1,choice2,choice3,answers\n1,g,t,a,,c,3',
        id: 'x',
        title: 'x',
      ),
      throwsA(isA<QuestionSetException>()),
    );
  });

  test('CSV cells can hold commas, quotes and line breaks', () {
    expect(parseCsv('a,"b, ""c""\r\nd"\r\n\r\ne,f'), [
      ['a', 'b, "c"\r\nd'],
      ['e', 'f'],
    ]);
    expect(() => parseCsv('"a'), throwsFormatException);
  });

  test('a byte order mark is dropped and Shift_JIS refused', () {
    expect(decodeText(Uint8List.fromList([0xEF, 0xBB, 0xBF, 0x61])), 'a');
    expect(
      () => decodeText(Uint8List.fromList([0x93, 0xFA])),
      throwsA(isA<QuestionSetException>()),
    );
  });

  /// Checks the private question sets, if there are any on this machine.
  test('question sets in question_sets/ are valid', () {
    final folder = Directory('question_sets');
    if (!folder.existsSync()) return;
    for (final file in folder.listSync().whereType<File>()) {
      if (file.path.endsWith('.json')) {
        readJsonSet(file.readAsStringSync());
      }
    }
  });
}
