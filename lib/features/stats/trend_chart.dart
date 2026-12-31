import 'package:flutter/foundation.dart';
import 'package:kentei_study/core/format.dart';
import 'package:material_ui/material_ui.dart';

const chartHeight = 160.0;

/// A share over time. Tapping or dragging selects a point, whose value is
/// spelled out above the plot; the newest one is selected at first.
class TrendChart extends StatefulWidget {
  const new({
    required this.values,
    required this.labels,
    required this.mark,
    super.key,
  });

  /// From 0 to 1, oldest first; null leaves a gap.
  final List<double?> values;

  /// What each value belongs to, e.g. a date.
  final List<String> labels;

  /// The line to reach.
  final double mark;

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  int? _selected;

  @override
  void didUpdateWidget(TrendChart old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.values, widget.values)) _selected = null;
  }

  void _select(double x, double width) {
    int? nearest;
    for (final (i, v) in widget.values.indexed) {
      if (v == null) continue;
      double distance(int i) =>
          (_TrendPainter.xOf(i, widget.values.length, width) - x).abs();
      if (nearest == null || distance(i) < distance(nearest)) nearest = i;
    }
    setState(() => _selected = nearest);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final values = widget.values;
    final selected = _selected ?? values.lastIndexWhere((v) => v != null);
    String describe(int i) =>
        '${widget.labels[i]}　${formatPercent(values[i]!)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(describe(selected), style: theme.textTheme.titleSmall),
        LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            onTapDown: (d) => _select(d.localPosition.dx, constraints.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _select(d.localPosition.dx, constraints.maxWidth),
            child: Semantics(
              label: [
                for (final (i, v) in values.indexed)
                  if (v != null) describe(i),
              ].join('、'),
              child: CustomPaint(
                size: Size(constraints.maxWidth, chartHeight),
                painter: _TrendPainter(
                  values: values,
                  mark: widget.mark,
                  selected: selected,
                  scheme: theme.colorScheme,
                  labelStyle: theme.textTheme.labelSmall!.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.labels.first, style: theme.textTheme.bodySmall),
            if (values.length > 1)
              Text(widget.labels.last, style: theme.textTheme.bodySmall),
          ],
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  const new({
    required this.values,
    required this.mark,
    required this.selected,
    required this.scheme,
    required this.labelStyle,
  });

  final List<double?> values;
  final double mark;
  final int selected;
  final ColorScheme scheme;
  final TextStyle labelStyle;

  /// Room for the axis labels.
  static const _left = 40.0;
  static const _right = 12.0;
  static const _vertical = 8.0;

  static double xOf(int index, int count, double width) {
    final plot = width - _left - _right;
    return _left + (count == 1 ? plot / 2 : plot * index / (count - 1));
  }

  @override
  void paint(Canvas canvas, Size size) {
    double yOf(double v) => _vertical + (size.height - 2 * _vertical) * (1 - v);
    final end = size.width - _right;

    final grid = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    for (final v in [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(_left, yOf(v)), Offset(end, yOf(v)), grid);
      final label = TextPainter(
        text: TextSpan(text: formatPercent(v), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      label
        ..paint(
          canvas,
          Offset(_left - 6 - label.width, yOf(v) - label.height / 2),
        )
        ..dispose();
    }

    final goal = Paint()
      ..color = scheme.onSurfaceVariant
      ..strokeWidth = 1.5;
    for (var x = _left; x < end; x += 8) {
      canvas.drawLine(Offset(x, yOf(mark)), Offset(x + 4, yOf(mark)), goal);
    }

    final points = [
      for (final (i, v) in values.indexed)
        if (v != null) (i, Offset(xOf(i, values.length, size.width), yOf(v))),
    ];
    final line = Paint()
      ..color = scheme.primary
      ..strokeWidth = 2;
    for (var i = 1; i < points.length; i++) {
      canvas.drawLine(points[i - 1].$2, points[i].$2, line);
    }
    for (final (i, p) in points) {
      canvas
        ..drawCircle(p, i == selected ? 8 : 6, Paint()..color = scheme.surface)
        ..drawCircle(p, i == selected ? 6 : 4, Paint()..color = scheme.primary);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      !listEquals(values, old.values) ||
      mark != old.mark ||
      selected != old.selected ||
      scheme != old.scheme;
}
