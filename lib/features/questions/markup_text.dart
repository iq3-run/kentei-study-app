import 'package:material_ui/material_ui.dart';

const _codeFont = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Menlo', 'Courier'],
);

/// Plain text, except that `inline code` and ``` fenced blocks ``` are set in
/// a fixed-width font.
class MarkupText extends StatelessWidget {
  const new(this.text, {this.style, super.key});

  final String text;
  final TextStyle? style;

  static final _fence = RegExp(r'```\w*\n?(.*?)\n?```', dotAll: true);
  static final _inline = RegExp('`([^`]+)`');

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    void addText(String part) {
      final trimmed = part.trim();
      if (trimmed.isNotEmpty) blocks.add(_paragraph(context, trimmed));
    }

    var end = 0;
    for (final m in _fence.allMatches(text)) {
      addText(text.substring(end, m.start));
      blocks.add(_CodeBlock(m[1]!));
      end = m.end;
    }
    addText(text.substring(end));
    if (blocks.length == 1) return blocks.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: blocks,
    );
  }

  Widget _paragraph(BuildContext context, String part) {
    final code = _codeFont.copyWith(
      // Translucent, because it also appears on colored cards.
      backgroundColor: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: 0.08),
    );
    final spans = <TextSpan>[];
    var end = 0;
    for (final m in _inline.allMatches(part)) {
      spans
        ..add(TextSpan(text: part.substring(end, m.start)))
        ..add(TextSpan(text: m[1], style: code));
      end = m.end;
    }
    spans.add(TextSpan(text: part.substring(end)));
    return Text.rich(TextSpan(children: spans), style: style);
  }
}

class _CodeBlock extends StatelessWidget {
  const new(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        child: Text(code, style: theme.textTheme.bodyMedium!.merge(_codeFont)),
      ),
    );
  }
}
