import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kentei_study/app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(
    // A failed load is shown to the user; retrying behind their back would
    // only hide unreadable data.
    ProviderScope(retry: (_, _) => null, child: const KenteiStudyApp()),
  );
}
