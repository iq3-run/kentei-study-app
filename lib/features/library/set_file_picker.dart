import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef PickedFile = ({String name, Uint8List bytes});

/// Lets the user choose a file; null if they cancel. Overridable in tests.
final setFilePickerProvider = Provider<Future<PickedFile?> Function()>(
  (ref) => () async {
    // Any type: Android grays out .json and .csv files whose type it was not
    // told, which is common for downloads.
    final file = await FilePicker.pickFile();
    return file == null
        ? null
        : (name: file.name, bytes: await file.readAsBytes());
  },
);
