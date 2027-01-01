import 'package:flutter/material.dart';
import 'package:moviedex/widgets/motion.dart';

/// Overview text collapsed to [collapsedLines] lines with an animated
/// "Show more / Show less" toggle (only when the text actually overflows).
class DescriptionText extends StatefulWidget {
  final String text;
  final int collapsedLines;
  const DescriptionText({
    super.key,
    required this.text,
    this.collapsedLines = 3,
  });

  @override
  State<DescriptionText> createState() => _DescriptionTextState();
}

class _DescriptionTextState extends State<DescriptionText> {
  bool isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 16, color: const Color(0xFFE2DBDF), height: 1.45);
    if (widget.text.trim().isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: widget.collapsedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = tp.didExceedMaxLines;
        tp.dispose();

        if (!overflows) return Text(widget.text, style: style);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSize(
              duration: Motion.of(context, Motion.medium),
              curve: Motion.emphasized,
              alignment: Alignment.topCenter,
              child: Text(
                widget.text,
                style: style,
                maxLines: isExpanded ? null : widget.collapsedLines,
                overflow:
                    isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () => setState(() => isExpanded = !isExpanded),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 0),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                isExpanded ? 'Show less' : 'Show more',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
