import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kentei_study/core/document_store.dart';
import 'package:kentei_study/core/format.dart';

void main() {
  test('documents are written, extended and deleted', () async {
    final folder = Directory.systemTemp.createTempSync('kentei');
    addTearDown(() => folder.deleteSync(recursive: true));
    final store = FileDocumentStore(folder);

    expect(await store.read('a'), isNull);
    await store.write('a', '1');
    await store.write('a', '2');
    expect(await store.read('a'), '2');
    await store.append('b', 'x');
    await store.append('b', 'y');
    expect((await store.read('b'))!.split('\n')..remove(''), contains('y'));
    expect(await store.names(), unorderedEquals(['a', 'b']));
    await store.delete('a');
    await store.delete('a');
    expect(await store.names(), ['b']);
  });

  test('percentages never round up to the passing line', () {
    expect(formatPercent(0.6999), '69%');
    expect(formatPercent(0.7), '70%');
    expect(formatPercent(0.29), '29%');
    expect(formatPercent(1), '100%');
  });
}
