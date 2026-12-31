import 'package:kentei_study/core/format.dart';
import 'package:material_ui/material_ui.dart';

/// A labelled horizontal bar for a share, with an optional line to reach.
class RatioBar extends StatelessWidget {
  const new({
    required this.label,
    required this.ratio,
    required this.note,
    this.mark,
    super.key,
  });

  final String label;

  /// From 0 to 1; null if there is nothing to show yet.
  final double? ratio;
  final String note;
  final double? mark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text(label)),
              Text(
                ratio == null ? '—' : formatPercent(ratio!),
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
          CustomPaint(
            size: const Size.fromHeight(14),
            painter: _BarPainter(
              ratio: ratio ?? 0,
              mark: mark,
              track: theme.colorScheme.surfaceContainerHighest,
              fill: theme.colorScheme.primary,
              ink: theme.colorScheme.onSurface,
            ),
          ),
          Text(note, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const new({
    required this.ratio,
    required this.mark,
    required this.track,
    required this.fill,
    required this.ink,
  });

  final double ratio;
  final double? mark;
  final Color track;
  final Color fill;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    const height = 8.0;
    final top = (size.height - height) / 2;
    void bar(double width, Color color) => canvas.drawRRect(
      RRect.fromLTRBR(0, top, width, top + height, const Radius.circular(4)),
      Paint()..color = color,
    );
    bar(size.width, track);
    if (ratio > 0) bar(size.width * ratio, fill);
    if (mark case final mark?) {
      final x = size.width * mark;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = ink
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      ratio != old.ratio ||
      mark != old.mark ||
      track != old.track ||
      fill != old.fill ||
      ink != old.ink;
}
