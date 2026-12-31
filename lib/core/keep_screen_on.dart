import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while [active]: a question can take longer to think
/// about than the screen stays lit.
class KeepScreenOn extends StatefulWidget {
  const new({required this.child, this.active = true, super.key});

  final bool active;
  final Widget child;

  @override
  State<KeepScreenOn> createState() => _KeepScreenOnState();
}

class _KeepScreenOnState extends State<KeepScreenOn> {
  /// Screens overlap, so the last one to finish turns it off.
  static int _holders = 0;
  bool _holding = false;

  void _hold({required bool hold}) {
    if (hold == _holding) return;
    _holding = hold;
    _holders += hold ? 1 : -1;
    unawaited(_apply(enable: _holders > 0));
  }

  static Future<void> _apply({required bool enable}) async {
    try {
      await WakelockPlus.toggle(enable: enable);
    } on Object catch (e) {
      debugPrint('Wakelock failed: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _hold(hold: widget.active);
  }

  @override
  void didUpdateWidget(KeepScreenOn oldWidget) {
    super.didUpdateWidget(oldWidget);
    _hold(hold: widget.active);
  }

  @override
  void dispose() {
    _hold(hold: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
