import 'package:flutter/material.dart';

class ProgressSprig extends StatelessWidget {
  const ProgressSprig({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onPrimaryContainer;
    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(50, 64),
        painter: _SprigPainter(color),
      ),
    );
  }
}

class _SprigPainter extends CustomPainter {
  const _SprigPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 50, size.height / 64);
    final stem = Path()
      ..moveTo(16, 59)
      ..cubicTo(30, 46, 25, 25, 36, 9);
    canvas.drawPath(
      stem,
      Paint()
        ..color = color.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    final leaves = Path()
      ..moveTo(27, 46)
      ..quadraticBezierTo(10, 45, 8, 32)
      ..quadraticBezierTo(23, 32, 27, 46)
      ..moveTo(29, 38)
      ..quadraticBezierTo(33, 23, 48, 23)
      ..quadraticBezierTo(43, 37, 29, 38)
      ..moveTo(30, 28)
      ..quadraticBezierTo(15, 22, 19, 10)
      ..quadraticBezierTo(32, 14, 30, 28)
      ..moveTo(34, 15)
      ..quadraticBezierTo(33, 5, 45, 2)
      ..quadraticBezierTo(44, 13, 34, 15);
    canvas.drawPath(leaves, Paint()..color = color.withValues(alpha: 0.32));
  }

  @override
  bool shouldRepaint(_SprigPainter oldDelegate) => oldDelegate.color != color;
}
