import 'package:flutter/material.dart';

/// The MovieDex mark: an M whose centre is a play triangle. Same geometry as
/// assets/brand/mark.svg, which the launcher icons are made from.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, required this.size});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
            size: Size.square(size), painter: const _BrandMarkPainter()),
      );
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final pillars = Path()
      ..addRRect(RRect.fromLTRBR(1.5, 11.5, 26.5, 88.5, _r))
      ..addRRect(RRect.fromLTRBR(73.5, 11.5, 98.5, 88.5, _r));
    canvas.drawPath(pillars, Paint()..color = const Color(0xFFF5F3F0));
    final play = Path()
      ..moveTo(34, 14)
      ..lineTo(66, 14)
      ..lineTo(50, 52)
      ..close();
    final coral = Paint()..color = const Color(0xFFFF6A4D);
    canvas.drawPath(play, coral);
    canvas.drawPath(
      play,
      coral
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static const _r = Radius.circular(2.5);

  @override
  bool shouldRepaint(_BrandMarkPainter old) => false;
}

/// Mark and name side by side, for page tops.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(size: 24),
        SizedBox(width: 10),
        Flexible(
          child: Text(
            'MovieDex',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    );
  }
}
