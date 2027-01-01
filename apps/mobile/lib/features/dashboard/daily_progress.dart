import 'package:bloompath/core/utils/progress.dart';
import 'package:flutter/material.dart';

class DailyProgress extends StatelessWidget {
  const DailyProgress({
    super.key,
    required this.total,
    required this.done,
    required this.skipped,
    required this.minutes,
  });
  final int total, done, skipped, minutes;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final handled = done + skipped;
    final remaining = total - handled;
    final ratio = total == 0 ? 0.0 : handled / total;
    final percent = progressPercent(ratio);
    final large = MediaQuery.textScalerOf(context).scale(16) > 19;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450);

    return Semantics(
      liveRegion: true,
      label:
          "Today's progress, $percent, $done completed, $skipped skipped, $remaining remaining",
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            colors: dark
                ? const [Color(0xff112e38), Color(0xff22535a)]
                : const [Color(0xff0a4438), Color(0xff167564)],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: CustomPaint(
            painter: GardenPainter(dark),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 42),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DAILY PROGRESS',
                          style: TextStyle(
                            color: Color(0xffcbebd8),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.45,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          '$done/$total done',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: large ? 23 : 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (skipped > 0) '$skipped skipped',
                            if (remaining > 0)
                              minutes > 0
                                  ? '$minutes min left'
                                  : '$remaining left'
                            else if (total > 0)
                              'All settled'
                            else
                              'Rest day',
                          ].join(' · '),
                          style: const TextStyle(
                            color: Color(0xffdef5e8),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox.square(
                    dimension: large ? 88 : 98,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: ratio),
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            builder: (_, value, _) => CircularProgressIndicator(
                              value: value,
                              strokeCap: StrokeCap.round,
                              color: const Color(0xffd4f69d),
                              backgroundColor: Colors.white.withValues(
                                alpha: .18,
                              ),
                              strokeWidth: 8,
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              remaining == 0 && total > 0
                                  ? Icons.check_rounded
                                  : Icons.spa_outlined,
                              color: const Color(0xffd4f69d),
                              size: 19,
                            ),
                            Text(
                              percent,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: large ? 17 : 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.8,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// The foreground grows from the lower edge, leaving the text area clear at any scale.
class GardenPainter extends CustomPainter {
  const GardenPainter(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas.translate(0, size.height);
    canvas.scale(size.width / 350, 1);
    void hill(Color color, double start, double peak, double end) {
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(0, start)
        ..cubicTo(65, start - 28, 125, 8, 205, peak)
        ..quadraticBezierTo(285, peak - 35, 350, end)
        ..lineTo(350, 0)
        ..close();
      canvas.drawPath(path, paint..color = color);
    }

    hill(
      dark ? const Color(0xff28625f) : const Color(0xff27846a),
      -31,
      -22,
      -46,
    );
    hill(
      dark ? const Color(0xff194c49) : const Color(0xff105e51),
      -16,
      -14,
      -21,
    );
    hill(dark ? const Color(0xff0c3438) : const Color(0xff083d35), -7, 10, -29);

    void sprig(double x, double y, double angle, double scale, Color color) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.scale(scale);
      paint.color = color;
      canvas.drawLine(
        Offset.zero,
        const Offset(0, -49),
        paint..strokeWidth = 1.2,
      );
      for (int i = 0; i < 5; i++) {
        canvas.save();
        canvas.translate(0, -7 - i * 9);
        canvas.rotate(
          i == 4
              ? 0
              : i.isEven
              ? -.89
              : .89,
        );
        canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(-10, -10, 0, -20)
            ..quadraticBezierTo(9, -10, 0, 0),
          paint,
        );
        canvas.restore();
      }
      canvas.restore();
    }

    sprig(350, 4, -.23, 1.28, const Color(0xff459678));
    sprig(339, 4, -.92, 1, const Color(0xff8ec68a));
    sprig(152, 8, .6, .76, const Color(0xff449b7b));
    sprig(164, 8, 1.06, .72, const Color(0xff90c79b));
    sprig(1, 5, .65, .64, const Color(0xff6ab988));
    paint.color = const Color(0xffe9f9bf);
    for (final dot in const [
      Offset(191, -89),
      Offset(214, -109),
      Offset(198, -54),
      Offset(317, -135),
      Offset(333, -95),
      Offset(119, -21),
      Offset(287, -21),
    ]) {
      canvas.drawCircle(dot, 1.3, paint);
    }
    for (final star in const [
      Offset(204, -70),
      Offset(331, -119),
      Offset(230, -26),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(star.dx, star.dy - 6)
          ..relativeQuadraticBezierTo(0, 6, 5, 6)
          ..relativeQuadraticBezierTo(-5, 0, -5, 6)
          ..relativeQuadraticBezierTo(0, -6, -5, -6)
          ..relativeQuadraticBezierTo(5, 0, 5, -6),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(GardenPainter oldDelegate) => dark != oldDelegate.dark;
}
