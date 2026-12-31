const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];

String formatDate(DateTime t) =>
    '${t.month}/${t.day}(${_weekdays[t.weekday - 1]})';

String formatDateTime(DateTime t) =>
    '${formatDate(t)} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

/// [ratio] of 1 reads as `100%`. Rounds down, so that `70%` is never shown for
/// a result that fell short of 70.
String formatPercent(double ratio) => '${(ratio * 100 + 1e-6).floor()}%';

/// e.g. `45分`, `1時間5分`; less than a minute reads as `1分未満`.
String formatMinutes(Duration d) {
  if (d <= Duration.zero) return '0分';
  if (d.inMinutes < 1) return '1分未満';
  final minutes = d.inMinutes % 60;
  if (d.inHours < 1) return '$minutes分';
  return minutes == 0 ? '${d.inHours}時間' : '${d.inHours}時間$minutes分';
}

/// e.g. `3:05`.
String formatClock(Duration d) {
  final seconds = d.isNegative ? 0 : d.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// A countdown: shows `0:01` until the last second is really over.
String formatCountdown(Duration d) =>
    formatClock(Duration(seconds: (d.inMilliseconds / 1000).ceil()));
